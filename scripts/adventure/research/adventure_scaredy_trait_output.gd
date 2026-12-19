## 单个受益者的词条输出；所有共生来源合成后只向原生组件登记一个身份。
extends RefCounted
class_name AdventureScaredyTraitOutput

const Routes = preload("res://scripts/battle/plant_projectile_routes.gd")
const Deferred = preload("res://scripts/battle/phase_deferred_call.gd")

## 植物使用弱引用，退出清理可继续持有本输出而不延长植物生命周期。
var _plant_ref: WeakRef
## 所属战场在换轮后仍使用同一实体；每颗攻击再冻结当时轮次。
var _game: MainGameManager
## 对睡眠、攻速、免恐惧和卡费统一使用本目标控制器的来源身份。
var _source_id: int = 0
## 当前已经去重的规则，供发射时捕获伤害上下文。
var _rules: Dictionary = {}
## 卡牌链接负责真实UID匹配、延后生效及费用和冷却的离场回收。
var _card_discount: AdventureMushroomCardDiscount

## 绑定受益 [param plant]、所属 [param game] 与唯一输出 [param source_id]。
func configure(plant: Plant000Base, game: MainGameManager, source_id: int) -> void:
	_plant_ref = weakref(plant)
	_game = game
	_source_id = source_id
	_card_discount = AdventureMushroomCardDiscount.new()
	_card_discount.configure(plant, source_id)

## 将合成后的 [param rules] 输出一次；[param native_rules] 中的卡牌数值已应用在冻结配方中。
func apply(rules: Dictionary, native_rules: Dictionary) -> void:
	_rules = rules.duplicate(true)
	var plant: Plant000Base = _plant_ref.get_ref() as Plant000Base # 已释放植物仅需撤回卡片贡献。
	if not is_instance_valid(plant):
		_card_discount.clear()
		return
	if is_instance_valid(plant.sleep_component):
		plant.sleep_component.set_awake_source(_source_id, _rules.has("scaredy_day_awake"))
	var scaredy: ScaredyComponent = plant.get_node_or_null(^"ScaredyComponent") as ScaredyComponent # 其他蘑菇没有原生恐惧。
	if scaredy != null:
		scaredy.set_fearless_source(_source_id, _rules.has("scaredy_close_damage"))
	var attack_bonus: float = _attack_bonus(plant) # 固定攻速与当前目标自身群落加算，不加速成长或产光。
	plant.apply_character_skill_attack_bonus(_source_id, attack_bonus)
	var attack: AttackComponentBulletBase = plant.get_node_or_null(^"AttackComponent") as AttackComponentBulletBase
	if attack != null:
		_refresh_scatter(attack)
	_refresh_custom_scatter(plant)
	var provider: Callable = capture_attack_context # 相同目标只有本输出提供去重后的攻击规则。
	var fission: Dictionary = _rules.get("scaredy_attack_rate", {}) # 菌核裂变提供独立的带防具目标增伤。
	if _rules.has("scaredy_close_damage") or _rules.has("scaredy_armor_damage") or _rules.has("scaredy_solar") \
			or fission.has("armored_target_multiplier"):
		plant.battle_attack_context_provider = provider
	elif plant.battle_attack_context_provider == provider:
		plant.battle_attack_context_provider = Callable()
	var decay: Dictionary = _rules.get("scaredy_cost", {}) # 腐能利用的阳光减免。
	var day: Dictionary = _rules.get("scaredy_day_awake", {}) # 白昼耐性的冷却减免。
	_card_discount.set_modifiers(0 if native_rules.has("scaredy_cost") else int(decay.get("discount", 0)),
		0.0 if native_rules.has("scaredy_day_awake") else float(day.get("cooldown_reduction", 0.0)))

## 撤销本输出，保留其他睡眠来源、角色速度以及卡片冻结数值。
func clear() -> void:
	apply({}, {})
	_card_discount.clear()

## 发射时保存当前合成规则；已发弹体不依赖母株继续存活。
func capture_attack_context() -> PlantAttackContext:
	var plant: Plant000Base = _plant_ref.get_ref() as Plant000Base # 无效化或真正离场不能产生新攻击修饰。
	if not MushroomPlantQuery.is_active(plant, _game):
		return null
	var armor: Dictionary = _rules.get("scaredy_armor_damage", {}) # 防具倍率只交给原生防具分层结算。
	var fission: Dictionary = _rules.get("scaredy_attack_rate", {}) # 命中时按目标是否仍有防具判定菌核裂变。
	return PlantAttackContext.capture(plant, _rules.has("scaredy_close_damage"),
		float(armor.get("multiplier", 1.0)), _rules.has("scaredy_solar"),
		float(fission.get("armored_target_multiplier", 1.0)))

## 在受益 [param plant] 自己的位置计算群落，不使用共生来源已经算好的射速。
func _attack_bonus(plant: Plant000Base) -> float:
	var fixed: Dictionary = _rules.get("scaredy_attack_rate", {}) # 固定攻速不修改角色整体速度。
	var decay: Dictionary = _rules.get("scaredy_cost", {}) # 腐能利用与菌核裂变是不同阶的攻速来源。
	var colony: Dictionary = _rules.get("scaredy_colony", {}) # 同一种蘑菇仅计一次，中心格计入。
	var bonus: float = float(fixed.get("bonus", 0.0)) # 不同词条按攻击基础速度加算。
	if decay.has("attack_rate_bonus") and not (plant is Plant011FumeShroom and plant.plant_spawn_profile != null \
			and plant.plant_spawn_profile.snapshot().get("promotion_1") == "promotion_fume_decay_energy"):
		bonus += float(decay["attack_rate_bonus"])
	if not colony.is_empty():
		bonus += maxf(0.0, float(colony.get("per_species", 0.0))) * MushroomPlantQuery.species_count(plant, _game)
	return bonus

## 自有武器时钟和原生组件分别发出一轮攻击；派生弹不再次发送通知。
func _refresh_custom_scatter(plant: Plant000Base) -> void:
	var callback: Callable = _fire_custom_scatter
	var route: Callable = _custom_route
	var equipped: bool = _rules.get("scaredy_close_damage", {}).has("count_max")
	if equipped:
		if not plant.battle_projectile_volley_released.is_connected(callback):
			plant.battle_projectile_volley_released.connect(callback)
		plant.battle_extra_projectile_route = route
	else:
		if plant.battle_projectile_volley_released.is_connected(callback):
			plant.battle_projectile_volley_released.disconnect(callback)
		if plant.battle_extra_projectile_route == route:
			plant.battle_extra_projectile_route = Callable()

## 独立时钟与原生检测扩展复用同一真实扇形查询。
func _custom_route(origin: Vector2, forward: Vector2, states: int) -> Dictionary:
	var rule: Dictionary = _rules.get("scaredy_close_damage", {})
	if not rule.has("count_max"):
		return {}
	return Routes.fan(_game, origin, forward, states, deg_to_rad(float(rule["spread_degrees"]))*0.5,
		int(BulletRegistry.BulletType.Bullet005PuffLongTime))

## [param shot] 是已提交的实际离手快照。额外孢子只在普通攻击轮释放，
## 不能被飞刀、分裂、命中等事件再次激活，也不增加特殊攻击计数。
func _fire_custom_scatter(shot: RepeaterShotContext, origin: Vector2, forward: Vector2) -> void:
	var plant: Plant000Base = _plant_ref.get_ref() as Plant000Base
	var rule: Dictionary = _rules.get("scaredy_close_damage", {})
	if not rule.has("count_max") or shot == null or not shot.is_active() or shot.attack_context == null \
			or not MushroomPlantQuery.is_active(plant, _game) or plant.is_cold_frozen():
		return
	var count: int = randi_range(int(rule["count_min"]), int(rule["count_max"]))
	var half_angle: float = deg_to_rad(float(rule["spread_degrees"]))*0.5
	var directions: Array[Vector2] = []
	var states: int = Zombie000Base.E_BeAttackStatusZombie.IsNorm
	var route: Dictionary = _custom_route(origin, forward, states) if BattlePhasePolicy.execution_open(_game) else {}
	for index: int in count:
		var heading: Vector2 = forward.rotated(randf_range(-half_angle, half_angle))
		if index == 0 and route.has("direction"):
			heading = route["direction"]
		directions.append(heading)
	if not BattlePhasePolicy.execution_open(_game):
		if is_instance_valid(plant.battle_phase_policy):
			plant.battle_phase_policy.store_committed_attack(Deferred.capture(
				AdventureScaredyTraitOutput._launch_custom_scatter.bind(shot,origin,directions),count))
		return
	_launch_custom_scatter(shot,origin,directions)

## 静态发射任务可在母株或共生来源退场后兑现已提交的快照。
static func _launch_custom_scatter(shot: RepeaterShotContext, origin: Vector2, directions: Array[Vector2]) -> void:
	if not shot.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return
	var layer: Node2D = shot.game.bullets
	if not is_instance_valid(layer) or layer.is_queued_for_deletion():
		return
	var scene: PackedScene = Global.bullet_registry.get_bullet_scenes(BulletRegistry.BulletType.Bullet005PuffLongTime)
	var start: Vector2 = layer.to_local(origin)
	for heading: Vector2 in directions:
		var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = {
			Bullet000NormBase.E_InitParasAttr.IsActivateLane: false,
			Bullet000NormBase.E_InitParasAttr.BulletLane: shot.lane,
			Bullet000NormBase.E_InitParasAttr.Position: start,
			Bullet000NormBase.E_InitParasAttr.Direction: (layer.to_local(origin+heading)-start).normalized(),
			Bullet000NormBase.E_InitParasAttr.CanAttackZombieState: Zombie000Base.E_BeAttackStatusZombie.IsNorm,
			Bullet000NormBase.E_InitParasAttr.DamageMultiplier: shot.damage_multiplier,
			Bullet000NormBase.E_InitParasAttr.AttackContext: shot.attack_context,
			Bullet000NormBase.E_InitParasAttr.AttackSource: shot,
		}
		var bullet: Bullet000NormBase = scene.instantiate() as Bullet000NormBase
		bullet.init_bullet(params)
		ProjectileRuntime.attach(layer,bullet)

## 腐食渴望存在期间监听 [param attack] 的每次原生射击；重复刷新只保留一次连接。
func _refresh_scatter(attack: AttackComponentBulletBase) -> void:
	var shot: Callable = _fire_scatter.bind(attack) # 只监听当前受益株的实际发射组件。
	var equipped: bool = _rules.get("scaredy_close_damage", {}).has("count_max") and not attack.markers_2d_bullet.is_empty() # 没有弹口的范围攻击不会发射散射。
	if attack.detect_component.uses_active_scope():
		attack.detect_component.set_active_extension(_source_id, _scatter_target.bind(attack) if equipped else Callable())
	if equipped == attack.signal_shoot_bullet.is_connected(shot):
		return
	if equipped:
		attack.signal_shoot_bullet.connect(shot)
	else:
		attack.signal_shoot_bullet.disconnect(shot)

## 在自身/共生词条的真实附加弹道中查找可达目标。海神脉冲不发射额外子弹。
func _scatter_route(states: int, attack: AttackComponentBulletBase) -> Dictionary:
	if not is_instance_valid(attack) or attack._continuous_attack.is_valid() or attack.markers_2d_bullet.is_empty() \
			or attack.detect_component.ray_area_direction.is_empty() or not is_instance_valid(attack.bullets):
		return {}
	var rule: Dictionary = _rules.get("scaredy_close_damage", {})
	if not rule.has("count_max"):
		return {}
	var marker: Marker2D = attack.markers_2d_bullet[0]
	var nominal: Vector2 = attack.bullets.global_transform.basis_xform(attack.detect_component.ray_area_direction[0]).normalized()
	return Routes.fan(_game, marker.global_position, nominal, states, deg_to_rad(float(rule["spread_degrees"]))*0.5,
		int(BulletRegistry.BulletType.Bullet005PuffLongTime))

func _scatter_target(states: int, attack: AttackComponentBulletBase) -> Character000Base:
	return _scatter_route(states, attack).get("target") as Character000Base

## 从 [param attack] 的原弹口追加一轮胆小菇子弹；随机方向可跨行碰撞，不重新发射或播放音效。
func _fire_scatter(attack: AttackComponentBulletBase) -> void:
	var rule: Dictionary = _rules.get("scaredy_close_damage", {}) # 原生发射开始后也可能同步撤销共生。
	var plant: Plant000Base = _plant_ref.get_ref() as Plant000Base # 已离场来源不能生成新散射。
	if not rule.has("count_max") or not MushroomPlantQuery.is_active(plant, _game) or plant.is_cold_frozen() \
			or not attack.is_enabling or not attack.is_attack_res \
			or not is_instance_valid(attack.bullets) or attack.bullets.is_queued_for_deletion() \
			or attack.markers_2d_bullet.is_empty() or attack.detect_component.ray_area_direction.is_empty():
		return
	var marker: Marker2D = attack.markers_2d_bullet[0] # 使用原生弹口，正中央的原发仍由组件负责。
	if not is_instance_valid(marker):
		return
	var forward: Vector2 = attack.detect_component.ray_area_direction[0].normalized() # 发射方向即扇形中心线。
	var parameters: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = attack.get_bullet_paras(marker.global_position, forward) # 同一轮额外弹共享冻结来源。
	var context: PlantAttackContext = parameters[Bullet000NormBase.E_InitParasAttr.AttackContext] # 腐食渴望的上下文同时提供战场门禁。
	if context == null or not context.is_active():
		return
	parameters[Bullet000NormBase.E_InitParasAttr.IsActivateLane] = false
	var count: int = randi_range(int(rule["count_min"]), int(rule["count_max"])) # 额外弹数包含两端。
	var half_angle: float = deg_to_rad(float(rule["spread_degrees"])) * 0.5 # 总扇角对称分布在原弹道两侧。
	var scene: PackedScene = Global.bullet_registry.get_bullet_scenes(BulletRegistry.BulletType.Bullet005PuffLongTime) # 复用胆小菇原生弹体。
	var route: Dictionary = {} # 原生主弹没有目标时，只安排一颗已有配额的散射弹指向真实可达路径。
	if attack.detect_component.uses_active_scope() and attack.detect_component.active_candidates(true).is_empty():
		route = _scatter_route(attack.can_attack_zombie_status, attack)
	for index: int in range(count): # 每发额外弹独立在扇形内抽取角度及结算命中。
		var bullet: Bullet000NormBase = scene.instantiate() as Bullet000NormBase # 标准孢子弹，不继承受益植株的发射回调。
		var direction: Vector2 = forward.rotated(randf_range(-half_angle, half_angle))
		if index == 0 and route.has("direction"):
			direction = attack.bullets.global_transform.affine_inverse().basis_xform(route.direction).normalized()
		parameters[Bullet000NormBase.E_InitParasAttr.Direction] = direction
		bullet.init_bullet(parameters)
		ProjectileRuntime.attach(attack.bullets, bullet)
