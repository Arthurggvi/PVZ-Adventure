## 将冻结的乱流弹药投影到原生弹体，不实现第二套移动、碰撞、伤害或特效。
extends RefCounted
class_name RiftShotEmitter

## 来源类别决定首弹资格与派生深度；不以是否仍持有母株推断来源。
enum Source { ROOT, DEATH, SPLIT, PROPAGATION, AFFIX }

## 归航折返点与视口边缘的逻辑像素间距，为弹身留出可见空间。
const RETURN_VIEWPORT_INSET: float = 24.0
const Blast = preload("res://scripts/rift/battle/rift_ammo_blast.gd")

## [param parameters] 原生发射参数，[param ammo] 当前弹药快照，[param pitch] 格宽；
## [param base] 基座几何，[param first_factor] 首发倍率，[param source] 来源类别；[param plant] 为可选真实治疗归属。
static func capture(parameters: Dictionary, ammo: Dictionary, pitch: float, base: Dictionary, first_factor: float = 1.0, source: Source = Source.ROOT, plant: Plant000Base = null) -> Dictionary:
	var regular: float = float(parameters.get(Bullet000NormBase.E_InitParasAttr.DamageMultiplier, 1.0)) * RiftAffixCatalog.multiply_effect(ammo.affixes, "damage_multiplier") * float(base.get("damage_factor",1.0)) # 固有基座倍率与词条分别合成。
	var lobbed: bool = source == Source.ROOT and base.get("trajectory") == "lob" # 径向亡语与分裂不是原生瞄准抛射。
	var ammo_mode: int = int(ammo.get("damage_mode", BulletRegistry.AttackMode.Norm)) # 弹药仅明示特殊例外。
	var base_mode: int = int(base.get("armor_mode",BulletRegistry.AttackMode.Real if lobbed else BulletRegistry.AttackMode.Norm))
	var damage_mode: int = ammo_mode if ammo.has("damage_mode") else base_mode # 原生素材默认防具模式不决定效果。
	var range_cells: float = RiftShotGeometry.range_cells(float(base.get("range_cells",0.0)),float(ammo.get("range_cells",0.0))) # 零表示保留弹体原生飞行距离。
	if source == Source.ROOT and range_cells > 0.0:
		range_cells += float(base.get("range_bonus_cells",0.0)) # 短程主弹与前向检测应用同一基座加成。
	return {"parameters": parameters.duplicate(), "bullet": int(ammo.bullet), "regular_factor": regular,
		"damage": int(ammo.damage), "effects": ammo.get("effects", []).duplicate(true), "skin": str(ammo.get("skin", "")), "speed": float(ammo.get("speed", 0.0)),
		"pitch": pitch, "lob_speed": float(base.get("lob_speed", 600.0)), "statuses": int(parameters.get(Bullet000NormBase.E_InitParasAttr.CanAttackZombieState, 1)), "source_plant": weakref(plant) if is_instance_valid(plant) else null,
		"base_uid": str(base.get("uid","")), "ammo_uid":str(ammo.get("uid","")), "classic_impact":RiftClassicAffixRules.impact(RiftAffixCatalog.effect_map(base.get("affixes",[])+ammo.affixes)),
		"factor": regular * first_factor, "pierce": bool(base.get("pierce", false)) or bool(ammo.get("pierce", false)),
		"lobbed": lobbed, "explicit_armor_mode": ammo.has("damage_mode"), "ammo_damage_mode": ammo_mode, "base_armor_mode":base_mode, "range_px": pitch * range_cells, "damage_mode": damage_mode,
		"base_range_cells":float(base.get("range_cells",0.0)), "ammo_range_cells":float(ammo.get("range_cells",0.0)), "base_range_bonus_cells":float(base.get("range_bonus_cells",0.0)),
		"freeze": RiftAffixCatalog.sum_effect(ammo.affixes, "freeze_charge"),
		"split_count": int(ammo.get("split_count", 0)), "split_range_px": pitch * float(ammo.get("split_range_cells", 0.0)),
		"split_factor": float(ammo.get("split_factor", 0.4)), "scale": 1.0, "minimum_scale":float(ammo.get("minimum_scale",0.0)), "excluded": [], "source": source}

## [param game] 当前战场，[param shot] 冻结弹体参数；[param receiver] 接受实际命中回执。
## 返回是否成功发布，首发词条仅在此之后消费。
static func spawn(game: MainGameManager, shot: Dictionary, receiver: Callable, affix_program: RiftAffixProgram = null) -> bool:
	if not is_battle_active(game):
		return false
	var torchable: bool=is_instance_valid(affix_program) and int(shot.source)==Source.ROOT and not bool(shot.lobbed) and not shot.has("track_target") and affix_program.support.has_torch() and not bool(shot.get("torch_applied", false))
	if torchable:
		shot=shot.duplicate(true) # 已离手的增强不得改写后续齐射重放。
	var tracking: WeakRef = shot.get("track_target") as WeakRef # 目标在安全队列等待期间可能自然死亡。
	if tracking != null and not is_instance_valid(tracking.get_ref()):
		return false
	var scene: PackedScene = Global.bullet_registry.get_bullet_scenes(int(shot.bullet) as BulletRegistry.BulletType) # 原生注册表为唯一资源源。
	if scene == null:
		push_error("Rift projectile is not registered: %s" % shot.bullet)
		return false
	var instance: Node = scene.instantiate() # 无效根节点立即回收。
	# 实际使用的兼容原生弹体。
	var bullet: Bullet000NormBase = instance as Bullet000NormBase
	if not (bullet is BulletLinear000Base or bullet is Bullet000ParabolaBase):
		instance.free()
		push_error("Rift requires a supported linear or lob payload: %s" % shot.bullet)
		return false
	bullet.attack_value = int(shot.damage) # 不依赖原生素材原本的伤害值。
	if bool(shot.lobbed):
		bullet.speed = float(shot.lob_speed) # 抛射基座决定弧线的飞行节奏，不继承直射素材速度。
	elif float(shot.speed) > 0.0:
		bullet.speed = float(shot.speed)
	if is_instance_valid(affix_program) and affix_program.trials!=null and not bool(shot.lobbed) and tracking==null:
		bullet.speed*=affix_program.trials.theme_effects.factor("bullet_factor")
	var blast: Dictionary = RiftAmmoRules.find(shot.effects, "blast")
	bullet.max_attack_num = -1 if bool(shot.pierce) and blast.is_empty() else 1
	bullet.unique_target_hits = bool(shot.pierce) and blast.is_empty()
	if float(shot.range_px) > 0.0:
		bullet.max_distance = float(shot.range_px)
	bullet.bullet_mode = int(shot.damage_mode) as BulletRegistry.AttackMode # 直击使用明确模式，而不是弹药场景默认值。
	bullet.allow_rear_armor_bypass = false
	var splash: SpatterComponent = bullet.get_node_or_null("SpatterComponent") as SpatterComponent # 复用原生范围与效果。
	if splash != null:
		splash.damage_mode = bullet.bullet_mode
	bullet.is_can_up = false # 本模式没有原版火炬转换；防止未审核转换吞掉冻结快照。
	bullet.scale = Vector2.ONE * RiftAmmoRules.flight_scale(shot)
	var rules: Dictionary = shot.get("program", {}) # 单发已冻结附魔机制。
	var passives: Dictionary=shot.get("classic_impact",{}) # 派生弹仅保留明确被动命中规则。
	var observe: bool = is_instance_valid(affix_program) and (not rules.is_empty() or not passives.is_empty() or int(shot.get("bounce_left",0)) > 0 or affix_program.flags.has("memory") or affix_program.flags.has("focus"))
	if bullet.max_attack_num != 1 or not shot.excluded.is_empty() or not shot.effects.is_empty() or observe or torchable:
		var cause: CombatHitScope.DeathCause = CombatHitScope.DeathCause.FIRE if not RiftAmmoRules.find(shot.effects, "fire").is_empty() else CombatHitScope.DeathCause.NORMAL # 火焰仍沿用原死因。
		bullet.hit_scope = CombatHitScope.for_cause(cause)
		bullet.hit_scope.execute_fraction=float(passives.get("execution",0.0))
		if not RiftAmmoRules.find(shot.effects, "chain").is_empty():
			bullet.hit_scope.hit_tags |= CombatHitScope.HitTag.ELECTRIC
		if not RiftAmmoRules.find(shot.effects, "splash").is_empty():
			bullet.hit_scope.hit_tags |= CombatHitScope.HitTag.EXPLOSION
		if not blast.is_empty() and int(blast.primary) == 1:
			bullet.hit_scope.hit_tags |= CombatHitScope.HitTag.EXPLOSION | CombatHitScope.HitTag.AREA
		if passives.has("giant") or passives.has("sniper") or passives.has("focus") or int(shot.get("classic_flat",0))>0 or rules.has("follow_push") or rules.has("pull") or rules.has("shatter") or rules.has("backlash"):
			bullet.hit_scope.adjust_damage=RiftClassicImpact.adjust.bind(weakref(bullet),affix_program,shot)
		bullet.hit_scope.capture_reactions = rules.has("follow_push")
		if is_instance_valid(affix_program) and rules.has("infection_count"):
			bullet.hit_scope.before_death = affix_program.hits.capture_kill_status.bind(shot)
		for identity: int in shot.excluded: # 派生弹排除原接触体和实际承伤体。
			bullet.exclude_contact(identity)
			bullet.hit_scope.exclude_identity(identity)
	var parameters: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = {} # 原生投手初始化要求有类型字典。
	parameters.assign(shot.parameters) # 离手快照。
	parameters[Bullet000NormBase.E_InitParasAttr.DamageMultiplier] = float(shot.factor)
	parameters[Bullet000NormBase.E_InitParasAttr.AttackValidity] = battle_active.bind(weakref(game))
	var return_distance: float = float(shot.get("return_distance", 0.0)) # 回旋镖基座已按视口设置自身往返航程。
	if not BulletFlightBinding.install(bullet, game, bool(shot.lobbed), parameters, tracking, float(shot.get("stationary_seconds", 0.0)), return_distance):
		bullet.free()
		push_error("Rift payload has no compatible flight binding: %s" % shot.bullet)
		return false
	bullet.attack_validity = parameters[Bullet000NormBase.E_InitParasAttr.AttackValidity] # 先赋予溅射共享战场门禁。
	RiftAmmoImpact.configure(bullet, shot, receiver, affix_program)
	if not blast.is_empty() and is_instance_valid(affix_program):
		bullet.payload_impact_effect = Blast.impact.bind(shot,game,affix_program.enqueue)
	if torchable:
		bullet.payload_augmentation=RiftTorchPayload.augment.bind(weakref(bullet),shot)
	if not str(shot.skin).is_empty():
		RiftAmmoFlightArt.attach(bullet, str(shot.skin)) # 程序外观不创建额外物理。
		var field: RiftAmmoFieldArt = RiftAmmoFieldArt.for_bullets(game.bullets) # 复用已有画布接收真实命中/落地。
		bullet.impact_resolved.connect(field.projectile_impact.bind(str(shot.skin)))
	if float(shot.freeze) > 0.0 or int(shot.split_count) > 0 or not shot.effects.is_empty() or observe or torchable:
		bullet.combat_hit_resolved.connect(receiver.bind(shot))
	if is_instance_valid(affix_program) and shot.has("home_target"):
		bullet.projectile_exited.connect(affix_program.flight.exited.bind(shot)) # 只响应真实弹道退出。
	if bullet is Bullet008Star:
		bullet.enable_native_exit(preload("res://scripts/adventure/research/starfruit_visual.gd").for_bullets(game.bullets))
	bullet.init_bullet(parameters)
	bullet.external_torchwood_only = true
	bullet.torchwood_external_boosted = bool(shot.get("torch_applied", false))
	ProjectileRuntime.attach(game.bullets, bullet)
	RiftShotGeometry.enter_lane(bullet,float(shot.get("lane_shift",0.0)))
	return true

## [param shot] 母弹冻结快照；[param origin] 为子弹容器局部坐标；
## [param contact_id] 接触者与 [param recipient_id] 实际承伤者均不再命中。
static func split(shot: Dictionary, origin: Vector2, contact_id: int, recipient_id: int) -> Array[Dictionary]:
	var children: Array[Dictionary] = [] # 派生只展开一代，不重新计算母株属性。
	# 冻结后的子弹数量。
	var count: int = int(shot.split_count)
	if count <= 0:
		return children
	for index: int in count: # 沿母弹方向向两侧展开三个短程小星。
		# 独立子弹快照，避免改写母弹。
		var child: Dictionary = RiftAffixShot.clean(shot) # 只继承明确固有效果，不递归重启主弹事件。
		# 母弹的发射方向。
		var heading: Vector2 = shot.parameters[Bullet000NormBase.E_InitParasAttr.Direction]
		# 当前子弹相对母弹的展开角。
		var angle: float = lerpf(-PI / 3.0, PI / 3.0, float(index) / maxi(1, count - 1))
		child.parameters[Bullet000NormBase.E_InitParasAttr.Position] = origin
		child.parameters[Bullet000NormBase.E_InitParasAttr.Direction] = heading.rotated(angle)
		child.parameters[Bullet000NormBase.E_InitParasAttr.IsActivateLane] = false
		child.parameters.erase(Bullet000NormBase.E_InitParasAttr.Enemy)
		child.parameters.erase(Bullet000NormBase.E_InitParasAttr.EnemyGloPos)
		child.lobbed = false # 径向小星不继承母弹的抛射绕盾。
		child.damage_mode = int(shot.ammo_damage_mode)
		child.factor = float(shot.regular_factor) * float(shot.split_factor)
		child.regular_factor = child.factor # 第二代分裂按真实母弹倍率继续衰减。
		child.range_px = float(shot.split_range_px)
		var extra: int = int(shot.get("extra_split", 0)) # 套娃仅额外授权一代，不再复制自身。
		child.split_count = count if extra > 0 else 0
		child["extra_split"] = maxi(0, extra - 1)
		child.source = Source.SPLIT
		child.scale = 0.6
		child.excluded = [contact_id, recipient_id]
		children.append(child)
	return children

## [param owner_ref] 原战场弱引用；离场及结束后的旧弹无效。
static func battle_active(owner_ref: WeakRef) -> bool:
	var game: MainGameManager = owner_ref.get_ref() as MainGameManager if owner_ref != null else null # 不延长战场生命周期。
	return is_battle_active(game)

## [param game] 当前正式战场身份；发射和派生队列共用门禁。
static func is_battle_active(game: MainGameManager) -> bool:
	return is_instance_valid(game) and game.is_inside_tree() and not game.is_queued_for_deletion() and game.get_tree().current_scene == game and game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME

## [param shot] 冻结弹药来源；仅保留状态/派生所需的纯数值，不保存旧目标或发射组件。
static func effect_snapshot(shot: Dictionary) -> Dictionary:
	var result: Dictionary = shot.duplicate(true) # 参数是独立快照，不写回已离手弹体。
	result.parameters.erase(Bullet000NormBase.E_InitParasAttr.Enemy)
	result.parameters.erase(Bullet000NormBase.E_InitParasAttr.EnemyGloPos)
	result.parameters.erase(Bullet000NormBase.E_InitParasAttr.AttackContext)
	return result

## [param shot] 原感染来源；[param spec] 当前传播规则；[param origin] 子弹容器局部起点；
## [param heading] 局部发射方向，[param radius] 最大飞行距离，[param lane] 源死亡行；
## [param excluded] 源尸体身份。传播深度严格递减，保留普通伤害倍率而不继承首发及其他附魔。
static func propagated_spore(shot: Dictionary, spec: Dictionary, origin: Vector2, heading: Vector2, radius: float, lane: int, excluded: int) -> Dictionary:
	var result: Dictionary = RiftAffixShot.clean(shot) # 传播只复制原有寄生状态，不复制附魔指令。
	var effect: Dictionary = spec.duplicate(true) # 不修改母感染状态。
	effect.generations = int(effect.generations) - 1
	result.effects = [effect]
	result.parameters[Bullet000NormBase.E_InitParasAttr.Position] = origin
	result.parameters[Bullet000NormBase.E_InitParasAttr.Direction] = heading
	result.parameters[Bullet000NormBase.E_InitParasAttr.BulletLane] = lane
	result.parameters[Bullet000NormBase.E_InitParasAttr.IsActivateLane] = false
	result.lobbed = false
	result.damage_mode = int(shot.ammo_damage_mode)
	result.factor = float(shot.regular_factor) * float(spec.spread_factor)
	result.regular_factor = result.factor
	result.range_px = radius
	result.scale = 0.8
	result.freeze = 0.0
	result.split_count = 0
	result.source = Source.PROPAGATION
	result.source_plant = null
	result.pierce = false
	result.excluded = [excluded]
	return result
