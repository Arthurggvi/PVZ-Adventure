## 真实死亡与治疗词条。复生、扣血、占格和实体创建均复用原生入口。
extends RefCounted
class_name RiftAffixLife

## 当前战场门面；其 Node 生命周期拥有本对象。
var _p: RiftAffixProgram
## 每张卡每场仅可触发一次涅槃。
var _revived: Dictionary[String,bool] = {}
## 当前是否处于共生派生治疗，阻止治疗互相递归。
var _healing: bool = false

## [param program] 本场门面。
func _init(program: RiftAffixProgram) -> void:
	_p = program

## [param plant] 真正提交的基座；[param uid] 稳定卡身份。
func bind_plant(plant: Plant000Base, uid: String) -> void:
	# 真实实体只绑定一次，战中继承后的有效规则由事件发生时读取。
	plant.hp_component.before_death.connect(_on_death.bind(plant, uid), CONNECT_ONE_SHOT)
	plant.hp_component.combat_healed.connect(_on_heal.bind(uid))

## [param enemy] 已过原生等阶预检的树外敌人。只有构筑含食腐时才监听。
func observe_enemy(enemy: Zombie000Base) -> void:
	if not _p.flags.has("scavenger"):
		return
	var hp: HpComponent = enemy.get_node_or_null("HpComponent") as HpComponent
	if hp != null:
		hp.before_death.connect(_enemy_death.bind(enemy),CONNECT_ONE_SHOT)

## [param _cause] 原生死亡归因；[param plant] 真实死者；[param uid] 卡实例。
func _on_death(_cause: CombatHitScope.DeathCause, plant: Plant000Base, uid: String) -> void:
	if not is_instance_valid(_p) or not RiftShotEmitter.is_battle_active(_p.game) or not is_instance_valid(plant) or not plant.death_recording_enabled or not is_instance_valid(plant.plant_cell):
		return
	var base: Dictionary = _p.base_snapshot(uid) # 死亡瞬间冻结实际装备。
	var values: Dictionary = RiftAffixCatalog.effect_map(base.affixes)
	# 真实死亡与可重放的载荷分离，招魂只复制后者。
	var replay_count: int = 1
	for other: String in _p.neighbors(plant):
		replay_count += int(RiftAffixCatalog.sum_effect(_p.records(other), "death_repeat"))
	emit_death_payload(plant, uid, replay_count)
	if values.has("revive") and not _revived.has(uid) and not bool(base.get("ash",false)):
		_revived[uid]=true
		# before_death 先于原生死亡档案记录，下一安全步取得同一配方的实际尸体令牌。
		_p.submit({"affix_event":"revive_capture","uid":uid,"cell":plant.plant_cell.cell_id,"profile":plant.plant_spawn_profile,"ratio":float(values.revive)})

## [param plant] 活体或刚死亡的真实基座，[param uid] 卡身份，[param count] 明确授权的亡语次数。
## 只重放乱流可执行亡语；不发布死亡、不复生、不再次触发招魂及暗星。
func emit_death_payload(plant: Plant000Base, uid: String, count: int = 1) -> void:
	if not is_instance_valid(_p) or not RiftShotEmitter.is_battle_active(_p.game) or not is_instance_valid(plant) or not is_instance_valid(plant.plant_cell) or count<=0:
		return
	var base: Dictionary = _p.base_snapshot(uid) # 实际源卡在此刻的词条与装备。
	var values: Dictionary = RiftAffixCatalog.effect_map(base.affixes)
	var point: Vector2 = plant.hurt_box_component.global_position
	var pitch: float = _p.game.board.local_pitch(plant.plant_cell).x
	_p.add_sun(int(values.get("death_sun",0))*count)
	var equipped: Array[Dictionary] = _p.loadouts.equipped(uid)
	var attack: AttackComponentBulletBase = plant.get_node_or_null("AttackComponent") as AttackComponentBulletBase
	for index: int in count: # 每份明确的载荷都经原派生队列兑现。
		if values.has("mag_death"):
			preload("res://scripts/rift/battle/rift_magazine_burst.gd").death(_p,plant,uid,equipped,float(values.mag_death))
		if values.has("death_freeze"):
			_p.submit({"affix_event":"death_freeze","point":point,"radius":pitch*2.0,"seconds":float(values.death_freeze)})
		if attack != null and plant.is_can_death_language:
			_death_shots(plant,attack,base,equipped,point,pitch)

## [param plant] 死者，[param attack] 原发射参数入口，[param base] 基座，[param equipped] 实际装备，[param point] 世界位置，[param pitch] 格距。
func _death_shots(plant: Plant000Base,attack: AttackComponentBulletBase,base: Dictionary,equipped: Array[Dictionary],point: Vector2,pitch: float) -> void:
	var count: int = int(RiftAffixCatalog.sum_effect(base.affixes,"death_spray"))
	for ammo: Dictionary in equipped: # 每种装备弹药保持原亡语12发规则。
		for index: int in count:
			var heading: Vector2 = Vector2.RIGHT.rotated(TAU*float(index)/count)
			var params: Dictionary = attack.get_bullet_paras(point,heading)
			params[Bullet000NormBase.E_InitParasAttr.IsActivateLane]=false
			_p.emit_shot(RiftShotEmitter.capture(params,ammo,pitch,base,1.0,RiftShotEmitter.Source.DEATH,plant))
## [param _cause] 原生死因，[param enemy] 即将死亡的真实普通敌人。
func _enemy_death(_cause: CombatHitScope.DeathCause,enemy: Zombie000Base) -> void:
	if is_instance_valid(_p) and RiftShotEmitter.is_battle_active(_p.game) and is_instance_valid(enemy) and not enemy.is_hypno and not enemy.retiring_from_battle and enemy.hp_component.death_effects_allowed():
		_p.submit({"affix_event":"scavenge","point":enemy.global_position,"health":enemy.hp_component.max_hp})

## [param amount] 实际治疗量，[param uid] 真实被治疗卡。
func _on_heal(amount: int,uid: String) -> void:
	if not _healing and amount>0 and is_instance_valid(_p) and _p.living(uid)!=null and RiftAffixCatalog.sum_effect(_p.records(uid),"symbiosis")>0.0:
		_p.submit({"affix_event":"symbiosis","uid":uid,"amount":amount})

## [param event] 已冻结生命事务，只在原安全物理队列执行。
func resolve(event: Dictionary) -> void:
	match str(event.affix_event):
		"revive_capture":
			var cell: PlantCell=_p.game.board.cell_by_id(StringName(event.cell))
			var record: PlantDeathRecord=PlantRevivalArchive.snapshot_record(cell)
			if record!=null and record.profile==event.profile:
				_p.submit({"affix_event":"revive","uid":event.uid,"cell":event.cell,"record":record,"ratio":event.ratio},3.0)
		"revive":
			var cell: PlantCell=_p.game.board.cell_by_id(StringName(event.cell))
			if _p.living(str(event.uid))==null:
				PlantRevivalArchive.revive(cell,float(event.ratio),event.record,true) # 原生提交时恢复30%当前生命、保留正常最大值。
		"death_freeze":
			for target: Character000Base in _p.targets.nearby(event.point,float(event.radius),31,{}):
				if is_instance_valid(target):
					target.apply_ice_freeze_control(float(event.seconds),0.0)
		"scavenge":
			for uid: String in _p.plants:
				var plant: Plant000Base=_p.living(uid)
				if plant==null:
					continue
				var rate: float=RiftAffixCatalog.sum_effect(_p.records(uid),"scavenger")
				if rate>0.0 and plant.global_position.distance_to(event.point)<=2.0*_p.game.board.local_pitch(plant.plant_cell).x:
					plant.hp_component.heal(mini(roundi(float(event.health)*rate),roundi(plant.hp_component.max_hp*0.2)))
		"symbiosis":
			_share_healing(event)
## [param event] 实际治疗记录，按当前原生邻接选择缺血比例最低者。
func _share_healing(event: Dictionary) -> void:
	var plant: Plant000Base=_p.living(event.uid)
	if plant==null:
		return
	var best: Plant000Base
	for uid: String in _p.neighbors(plant):
		var target: Plant000Base=_p.living(uid)
		if target!=null and (best==null or target.hp_component.living_health_fraction()<best.hp_component.living_health_fraction()):
			best=target
	if best!=null:
		_healing=true
		best.hp_component.heal(int(event.amount))
		_healing=false

## 离场停止本场引用；旧角色回调拒绝失效宿主。
func clear() -> void:
	_revived.clear()
	_p=null
