## 豌豆转职的单株攻击控制器；原生模拟时钟调度连发，阶段交接不重新绑定活株。
extends Node
class_name AdventurePeaPromotionRuntime

## 几何连发的有限安全预算；单次原生释放最多追加至三十二发。
const MAX_CHAIN_SHOTS: int = 32
## 追加发射的固定游戏秒间隔，独立于原生攻速。
const FOLLOWUP_DELAY: float = 0.12
## 实际拥有此控制器的转职豌豆。
var _plant: Plant001PeaShooterSingle
## 原生攻击组件，随同一株植物进入后续战斗阶段。
var _attack: AttackComponentBulletBase
## 冻结配方中的合法事件，只安装非持续协同类词条。
var _rules: Dictionary = {}
## 普通豌豆的注册基础伤害。
var _base_pea_damage: int = 0
## 自上一次丢失攻击资格后已实际发出的热血计数。
var _heat: int = 0


## [param plant] 为离树真实物种；[param events] 为统一目录已校验的事件集合。
static func install(plant: Plant001PeaShooterSingle, events: Array[Dictionary]) -> void:
	var rules: Dictionary = {} # 合法非协同事件由本株攻击组件消费。
	for event: Dictionary in events:
		var kind: String = str(event.get("kind", ""))
		if kind.begins_with("pea_") and kind != "pea_synergy":
			rules[kind] = event.duplicate(true)
	if rules.is_empty():
		return
	var runtime := AdventurePeaPromotionRuntime.new() # 只有具有攻击转职的实际植物创建控制器。
	runtime._plant = plant
	runtime._rules = rules
	plant.add_child(runtime)


func _ready() -> void:
	if not is_instance_valid(_plant):
		return
	if _plant.is_node_ready():
		_bind()
	else:
		_plant.ready.connect(_bind, CONNECT_ONE_SHOT)


## 父节点及原生释放时钟就绪后安装一次，不覆盖其他组件的合法接管者。
func _bind() -> void:
	_attack = _plant.attack_component
	_base_pea_damage = Global.bullet_registry.base_attack_value_for_type(BulletRegistry.BulletType.Bullet001Pea)
	if not is_instance_valid(_attack) or _attack.shoot_override.is_valid() or _base_pea_damage < 0:
		push_error("豌豆转职需要有效的原生释放入口与子弹资源")
		return
	_attack.signal_change_is_attack.connect(_on_attack_status)
	_plant.signal_cold_frozen_changed.connect(_on_frozen_changed)
	if is_instance_valid(_plant.plant_cell) and is_instance_valid(_plant.plant_cell.board):
		_plant.plant_cell.board.plant_activity_changed.connect(_on_activity_changed)
	_attack.install_shoot_override(_shoot, AttackComponentBulletBase.PayloadTargetRequirement.UNBOUND)


## 取消尚未离手的追加发射；已经入树的弹体保留各自冻结的命中规则。
func _cancel_followups() -> void:
	_heat = 0
	if is_instance_valid(_attack):
		_attack.cancel_simulation_followups()


## [param active] 为原生索敌和行动资格；下一次真实攻击重新累计热血。
func _on_attack_status(active: bool) -> void:
	if not active:
		_cancel_followups()


## 冻结前已排队的追射不能在解除冻结后突然补发。
func _on_frozen_changed() -> void:
	if _plant.is_cold_frozen():
		_cancel_followups()


## [param plant] 的实际活动封锁切换；仅处理本株真实身份。
func _on_activity_changed(plant: Plant000Base) -> void:
	if plant == _plant and plant.is_activity_blocked():
		_cancel_followups()


## 本次原生释放捕获当前战局；后续弹共享战局而非共享已过期的伤害倍率。
func _shoot() -> void:
	var chain: RepeaterShotContext = RepeaterShotContext.from_plant(_plant) # 冻结棋盘、轮次和阶段身份。
	if chain != null:
		_shoot_next(chain, 0)


## [param shot] 的来源仍有实际行动资格且归属 [param attack]；已离手的弹无需此检查。
static func _can_emit(shot: RepeaterShotContext, attack: AttackComponentBulletBase) -> bool:
	var plant: Plant000Base = shot.source_plant() if shot != null else null # 不延长已退场来源的生命。
	return is_instance_valid(plant) and is_instance_valid(attack) and attack.owner == plant \
		and attack.is_enabling and attack.is_attack_res and not plant.is_cold_frozen() \
		and not plant.is_activity_blocked() and plant.phase_allows_attack()


## [param chain] 是本次连发的战局凭据；[param index] 为已经释放的弹数。
## 未离手的追加必须仍符合本株行动门禁和原生模拟时钟资格。
func _shoot_next(chain: RepeaterShotContext, index: int) -> void:
	if not _can_emit(chain, _attack):
		return
	var shot: RepeaterShotContext = RepeaterShotContext.from_plant(_plant) # 每发独立冻结当前增伤。
	if shot == null:
		return
	var fire: bool = _rules.has("pea_fire") and randf() < float(_rules["pea_fire"].get("chance", 0.0)) # 本发独立抽取淬火。
	var damage_factor: float = 1.0 # 保留原有几何连发与热血公式。
	if _rules.has("pea_hot_blood"):
		var heat_rule: Dictionary = _rules["pea_hot_blood"] # 冻结的步长和上限。
		damage_factor += minf(float(heat_rule.get("cap", 0.0)), float(_heat) * float(heat_rule.get("step", 0.0)))
	if fire:
		damage_factor *= float(_rules["pea_fire"].get("damage", 1.0))
	_fire_once(_attack, fire, damage_factor, _rules, shot)
	if not _can_emit(chain, _attack):
		return
	if _rules.has("pea_hot_blood"):
		_heat += 1
	if index + 1 < MAX_CHAIN_SHOTS and _rules.has("pea_multishot") \
			and randf() < float(_rules["pea_multishot"].get("chance", 0.0)):
		_attack.schedule_simulation_followup(FOLLOWUP_DELAY, _shoot_next.bind(chain, index + 1))


## 真正离场时未完成的追射随原株结束；承托重挂不会重装接管回调。
func _exit_tree() -> void:
	_cancel_followups()


## [param attack] 原射击组件；[param fire] 使用现成火豌豆外观。
## [param damage_factor] 本次发射倍率；[param rules] 贯穿与命中事件配置。
func _fire_once(attack: AttackComponentBulletBase, fire: bool,
		damage_factor: float, rules: Dictionary, shot: RepeaterShotContext = null) -> void:
	var bullet_type: BulletRegistry.BulletType = (BulletRegistry.BulletType.Bullet006PeaFire
		if fire else BulletRegistry.BulletType.Bullet001Pea)
	var scene: PackedScene = Global.bullet_registry.get_bullet_scenes(bullet_type)
	if scene == null or not is_instance_valid(attack.bullets):
		return
	attack.signal_shoot_bullet.emit()
	if shot != null and not _can_emit(shot, attack):
		return
	for i: int in range(attack.markers_2d_bullet.size()):
		var bullet: Bullet000NormBase = scene.instantiate() as Bullet000NormBase
		if bullet == null:
			push_error("豌豆转职子弹场景缺少正常命中接口")
			return
		bullet.attack_value = maxi(0, roundi(float(_base_pea_damage) * damage_factor))
		if fire:
			(bullet as Bullet006PeaFire).enable_base_splash = false
		if rules.has("pea_pierce"):
			bullet.promotion_hit_factors = PackedFloat32Array(rules["pea_pierce"].get("hit_factors", []))
			bullet.max_attack_num = bullet.promotion_hit_factors.size()
		if fire or rules.has("pea_splash") or rules.has("pea_shock"):
			# 淬火的随机发射资格在发射时冻结；经过树桩不重新抽取技能。
			var impact_rules: Dictionary = rules.duplicate()
			if not fire:
				impact_rules.erase("pea_fire")
			bullet.payload_impact_effect = AdventurePeaProjectileEffects.impact.bind(impact_rules)
		attack.signal_bullet_instantiated.emit(bullet)
		if shot != null and not _can_emit(shot, attack):
			bullet.free()
			return
		var paras: Dictionary = attack.get_bullet_paras(
			attack.markers_2d_bullet[i].global_position, attack.detect_component.ray_area_direction[i])
		if shot != null:
			paras[Bullet000NormBase.E_InitParasAttr.AttackValidity] = shot.is_active
			if not shot.is_active():
				bullet.free()
				return
		bullet.init_bullet(paras)
		bullet.morph_source_multiplier *= damage_factor # 热血/淬火的真实离手修饰不由弹种模板反推。
		ProjectileRuntime.attach(attack.bullets, bullet)
		attack.play_throw_sfx()
