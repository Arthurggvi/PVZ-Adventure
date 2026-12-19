## 原生火炬换形事务：仅弹种变化，已经发射的战斗来源和转职状态不得重算。
extends RefCounted

## [param source] 已通过火炬资格检查的真实弹体；[param column] 本次过火格。
## 返回待入树的弹体。冰豆只解除冷属性，普通豆使用统一的过火增量。
static func _build_replacement(source: Bullet000NormBase, column: int) -> Bullet000NormBase:
	var ignites: bool = source.bullet_type == BulletRegistry.BulletType.Bullet001Pea
	var kind: BulletRegistry.BulletType = BulletRegistry.BulletType.Bullet006PeaFire if ignites else BulletRegistry.BulletType.Bullet001Pea
	var next: Bullet000NormBase = Global.bullet_registry.get_bullet_scenes(kind).instantiate() as Bullet000NormBase
	next.init_bullet(source.get_bullet_paras())
	# init_bullet 已经冻结来源倍率。用实际原弹攻值覆盖，不能再乘一次星级。
	next.attack_value = source.attack_value
	if ignites and not source.torchwood_base_boosted:
		# 独立换形调用也必须兑现一次基础点火；正式过火已兑现则不再增伤。
		next.attack_value = roundi(float(source.attack_value) * Bullet000Base.combined_torchwood_factor(true, source.torchwood_infusion) / source.torchwood_factor())
	inherit_payload(source, next)
	next.torchwood_base_boosted = source.torchwood_base_boosted or ignites
	next.morph_source_multiplier = source.morph_source_multiplier
	next.payload_damage_multiplier = source.payload_damage_multiplier * (next.torchwood_factor() / source.torchwood_factor())
	next.speed = source.speed
	next.scale = source.scale
	next.z_index = source.z_index
	next.max_distance = source.max_distance
	next.range_viewport_inset = source.range_viewport_inset
	next.bullet_mode = source.bullet_mode
	next.bullet_camp = source.bullet_camp
	# 原版点火仅换素材和元素，保留原始轨迹、剩余接触次数和背击设置。
	inherit_native_contact(source, next, true)
	next.last_torchwood_column = column
	next.umbrella_homing = source.umbrella_homing
	next.allow_rear_armor_bypass = source.allow_rear_armor_bypass
	next.use_native_payload_status = source.use_native_payload_status
	next.merge_pea_splats = source.merge_pea_splats
	if ignites:
		(next as Bullet006PeaFire).torchwood_generated_splash = true
		var splash: SpatterComponent = next.get_node("SpatterComponent") as SpatterComponent
		# 原版溅射基数与已加成的火豆伤害一致。
		splash.sum_attack_value = next.attack_value
		splash.range_attack_value = Vector2i(1, maxi(1, next.attack_value / 3))
	return next

## [param source] 和 [param next] 属于同一逻辑弹。新弹体的数值初始化由工厂负责。
## 不复制旧运动器、原弹绑定回调或弹种私有状态；冻结外部词条及实际命中账本只迁移一次。
static func inherit_payload(source: Bullet000Base, next: Bullet000Base) -> void:
	next.torchwood_infusion = source.torchwood_infusion
	next.torchwood_base_boosted = source.torchwood_base_boosted
	next.torchwood_external_boosted = source.torchwood_external_boosted
	next.torchwood_charge_ledger = source.torchwood_charge_ledger
	next.umbrella_reflected = source.umbrella_reflected
	next.attack_context = source.attack_context
	next.attack_source = source.attack_source
	next.attack_validity = source.attack_validity
	next.hit_scope = source.hit_scope
	if source is Bullet000NormBase and next is Bullet000NormBase:
		next._plant_hit_scope = source._plant_hit_scope
		next.set_combat_side(source.combat_side())
	next.armor_damage_multiplier = source.armor_damage_multiplier
	next.payload_impact_effect = source.payload_impact_effect if _portable(source.payload_impact_effect, source) else Callable()
	next._impact_effect = source._impact_effect if _portable(source._impact_effect, source) else Callable()
	copy_external_connections(source, next)

## [param preserve_native_budget] 为真时原版换形完整迁移命中额度；洛基仅继承明确贯穿词条。
## 新弹种原生穿透能力不被旧弹的原版单次接触上限覆盖。
static func inherit_native_contact(source: Bullet000NormBase, next: Bullet000NormBase, preserve_native_budget: bool) -> void:
	next.last_torchwood_column = source.last_torchwood_column
	next.external_torchwood_only = source.external_torchwood_only
	next.finisher_highlight = source.finisher_highlight
	if preserve_native_budget or not source.promotion_hit_factors.is_empty():
		next.max_attack_num = source.max_attack_num
		next.curr_attack_num = source.curr_attack_num
		next.promotion_hit_factors = source.promotion_hit_factors.duplicate()
		next.unique_target_hits = source.unique_target_hits
	next._promotion_hit_ids = source._promotion_hit_ids.duplicate()
	next._hit_boss_ids = source._hit_boss_ids.duplicate()

## 绑定旧实体本身的回调不是可迁移载荷；外部静态回调可继续消费新弹。
static func _portable(callback: Callable, source: Bullet000Base) -> bool:
	return callback.is_valid() and callback.get_object() != source and not callback.get_bound_arguments().has(source)

## 保留可迁移的发射方外部订阅，原生火炬与洛基共用。
static func copy_external_connections(source: Bullet000Base, next: Bullet000Base) -> void:
	_copy_connections(source.impact_resolved, next.impact_resolved, source)
	_copy_connections(source.combat_hit_resolved, next.combat_hit_resolved, source)
	_copy_connections(source.projectile_exited, next.projectile_exited, source)

## 外部订阅沿用；绑定旧弹自身的实现属于原弹生命周期，不迁移。
static func _copy_connections(old_signal: Signal, new_signal: Signal, source: Bullet000Base) -> void:
	if not old_signal.has_connections():
		return
	for connection: Dictionary in old_signal.get_connections():
		var callback: Callable = connection.callable
		if _portable(callback, source) and not new_signal.is_connected(callback):
			new_signal.connect(callback, int(connection.flags))

## 碰撞信号内不能直接修改物理树。同步锁定旧弹，延迟发布新弹。
static func replace(source: Bullet000NormBase, column: int) -> void:
	if source.is_queued_for_deletion():
		return
	var next: Bullet000NormBase = _build_replacement(source, column)
	var resume: Callable = _resume_flight.bind(source.start_world_position, source.start_pos,
		(source as BulletLinear000Base).capture_y_transition()) # 只冻结坐标，不绑住将退出树的旧弹。
	ProjectileRuntime.replace_deferred(source.get_parent(), source, next, next.is_attack_active, resume)

## 入树逻辑设置初始射程之后，为 [param next] 恢复原弹的 [param start_world]、[param start_local] 和 [param entry_y]。
static func _resume_flight(next: Bullet000NormBase, start_world: Vector2, start_local: Vector2, entry_y: Vector3) -> void:
	next.start_world_position = start_world
	next.start_pos = start_local
	(next as BulletLinear000Base).restore_y_transition(entry_y)
