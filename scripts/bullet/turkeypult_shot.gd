## 火鸡投手的一次离手快照。友军、死亡范围与持续跳伤只持有原战局和数值，不回查母株。
extends RepeaterShotContext

## 阵亡时的正方形边长，单位为格。
const AREA_CELLS := 3.0
## 死亡爆炸和霜雾共享原生受击状态掩码。
const AREA_STATES := 31
## 只有选中轰炸鸡才延迟加载原生爆炸的音效和动画。
const BLAST_PROFILE := "res://resources/combat/jackbox_explosion_profile.tres"

## 额外投出的两枚仍属于本轮攻击。
var army := false
## 地狱鸡的两种装备耐久，未选时不消耗随机数。
var cone_hp := 0
## 铁桶的独立一类防具耐久。
var bucket_hp := 0
## 战神鸡与古巨鸡乘算，仅作用于落地后的啄食。
var peck_multiplier := 1.0
## 古巨鸡的整体缩放，连同真实受击和啄食范围一起生效。
var size_multiplier := 1.0
## 古巨鸡只增加本体生命。
var health_multiplier := 1.0
## 鸡哥出生时的减伤比例。
var protection := 0.0
## 衰减到零的战斗秒数。
var protection_seconds := 0.0
## 每次啄食刷新到的灼烧秒数。
var burn_seconds := 0.0
## 阵亡时的固定爆炸伤害。
var blast_damage := 0
## 阵亡时向每个敌人登记的冻结值。
var freeze_points := 0.0
## 肯的鸡对真实击杀者施加的眩晕秒数。
var stun_seconds := 0.0

## 从 [param choices] 提取标量。分支先后顺序不影响两个啄食倍率的乘积。
func _init(choices: Dictionary) -> void:
	for event: Dictionary in choices.values(): # 每种事件在投手上只保留一份。
		match event.kind:
			"turkeypult_hell":
				cone_hp = event.cone
				bucket_hp = event.bucket
			"turkeypult_army":
				army = true
			"turkeypult_warrior":
				peck_multiplier *= event.damage
			"turkeypult_bomber":
				blast_damage = event.damage
			"turkeypult_star":
				protection = event.reduction
				protection_seconds = event.seconds
				burn_seconds = event.burn
			"turkeypult_frost":
				freeze_points = event.points
			"turkeypult_giant":
				size_multiplier = event.scale
				health_multiplier = event.health
				peck_multiplier *= event.damage
			"turkeypult_kentucky":
				stun_seconds = event.stun

## [param enemy] 是实际被啄的敌人。持续伤害使用离手归属，火鸡阵亡不撤销已施加的灼烧。
func burn(enemy: Character000Base) -> void:
	if burn_seconds > 0.0 and is_active() and (enemy is Zombie000Base or enemy is ZB000Base):
		AdventurePlantNegativeEffects.apply(enemy, AdventurePlantNegativeEffects.Kind.BURN,
			source_id, burn_seconds, 0.0, {"on_kill": _credit_kill.bind(self)})

## [param victim] 是持续效果产生的实际死者。[param shot] 保留来源直至最后一跳。
static func _credit_kill(victim: Character000Base, shot: RepeaterShotContext) -> void:
	shot.on_kill(victim)

## 在死亡信号内冻结 [param point]、[param row] 和致死事务 [param scope] 的攻击者身份。
## 让原伤害先完成，避免啃食回调中途重入控制、范围爆炸和角色注销。
func fall(point: Vector2, row: int, scope: CombatHitScope) -> void:
	if not is_active():
		return
	var killer_id := scope.attacker_id if scope != null else 0 # 环境死亡绝不沿用上次受击者。
	_resolve_fall.call_deferred(point, row, killer_id)

## [param point] 和 [param row] 为死亡时的真实位置与逻辑行。[param killer_id] 不限距离，但必须仍在原战场。
func _resolve_fall(point: Vector2, row: int, killer_id: int) -> void:
	if not is_active() or not BattlePhasePolicy.execution_open(game):
		return
	if stun_seconds > 0.0 and is_instance_id_valid(killer_id):
		var killer := instance_from_id(killer_id) as Character000Base # 攻击者消失或倒戈时不转移惩罚。
		if is_instance_valid(killer) and (killer is Zombie000Base or killer is ZB000Base) and not killer.is_hypno and game.is_ancestor_of(killer):
			AdventurePlantNegativeEffects.apply(killer, AdventurePlantNegativeEffects.Kind.STUN, source_id, stun_seconds)
			AdventurePlantNegativeEffects.apply(killer, AdventurePlantNegativeEffects.Kind.RESENTMENT,
				source_id, 0.0, 0.0, {"on_kill": _credit_kill.bind(self)})
	if (blast_damage <= 0 and freeze_points <= 0.0) or not is_active():
		return
	var areas := RepeaterFieldQueries.area(self, point, row, AREA_CELLS) # 两种阵亡效果共用一次真实碰撞查询。
	if blast_damage > 0:
		var blast := CombatHitScope.new() # 每只独立爆炸，统一处理范围减伤和代伤。
		blast.attacker_id = source_id
		CombatExplosion.resolve_plant_blast(areas, row, 1, AREA_STATES, blast_damage, true,
			attack_context, -1, false, Callable(), true, null, Vector2.ZERO, blast)
		if not is_same_battle():
			return
		var template := load(BLAST_PROFILE) as CombatExplosionProfile # 同轮三处爆心只改变本次表现尺寸，保留三格判定。
		var visual := template.duplicate(false) as CombatExplosionProfile # 原生模板仍供其他爆炸独立使用。
		visual.visuals_scale = clampf(pitch_at(point, row).x / 135.0, 0.45, 1.0)
		CombatExplosion.emit_visuals(game.bombs, visual, point)
	if freeze_points > 0.0 and is_active():
		for enemy: Character000Base in CombatExplosion.plant_blast_targets(areas, row, 1, AREA_STATES): # 排除已被爆炸击杀者。
			if not is_active():
				return
			if enemy is Zombie000Base:
				AdventurePlantNegativeEffects.apply(enemy, AdventurePlantNegativeEffects.Kind.FREEZE_CHARGE, source_id, freeze_points)
		SnowPeaSplashVisual.spawn(self, point, row, AREA_CELLS)
		SoundManager.play_character_SFX(&"Frozen", game.bombs, point, 2)
