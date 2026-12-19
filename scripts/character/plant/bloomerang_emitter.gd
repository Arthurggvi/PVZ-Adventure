## 回旋镖发射的资格、索敌和实例化入口；不管理冷却或创建派生攻击。
extends RefCounted
class_name BloomerangEmitter

## 独立音色函数可在母株离场后继续为已结算命中播放声音。
const Audio = preload("res://scripts/character/plant/bloomerang_audio.gd")

## [param plant] 必须仍属于 [param game] 的 [param round_index] 轮有效地格。
## [param owner_speed] 为角色动作倍率；所有自然发射、连发和补投共用此门禁。
static func can_emit(plant: Plant000Base, game: MainGameManager,
		round_index: int, owner_speed: float) -> bool:
	if not is_instance_valid(plant) or not is_instance_valid(game) \
			or plant.is_death or plant.is_queued_for_deletion() or not plant.is_inside_tree() \
			or game.is_queued_for_deletion() or not game.is_inside_tree() or game != Global.main_game \
			or game.get_tree().current_scene != game or not game.is_ancestor_of(plant) \
			or game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME \
			or game.curr_game_round != round_index or game.get_tree().paused \
			or TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.GameOver, false) \
			or TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.AdventureContinue, false) \
			or not plant.can_process() or plant.is_sleeping or not is_finite(owner_speed) or owner_speed <= 0.0 \
			or plant.character_init_type != Character000Base.E_CharacterInitType.IsNorm \
			or plant.is_activity_blocked():
		return false
	var cell: PlantCell = plant.plant_cell # 格子登记覆盖普通植物及合法伴生身份。
	var detect: DetectComponent = plant.get_node_or_null("DetectComponent") as DetectComponent # 原株唯一索敌组件。
	return game.board != null and is_instance_valid(cell) and not cell.is_queued_for_deletion() \
		and cell.board == game.board and cell.living_plants().has(plant) \
		and is_instance_valid(detect) and detect.is_enabling \
		and is_instance_valid(game.bullets) and not game.bullets.is_queued_for_deletion()

## [param plant] 的战斗视口左右边界，换算为世界坐标以适配镜头和平移平台。
static func battle_edges(plant: Plant000Base) -> Vector2:
	var transform: Transform2D = plant.get_canvas_transform().affine_inverse() # 屏幕到当前战场的变换。
	var viewport: Rect2 = plant.get_viewport_rect() # 当前视口的屏幕坐标范围。
	var left: float = (transform * viewport.position).x # 镜头可能带缩放，不能直接使用屏幕像素。
	var right: float = (transform * viewport.end).x # 包含宽屏战场的真实右端。
	return Vector2(minf(left, right), maxf(left, right))

## 起手只查询实际可达的原生去程路径；扫荡才允许从后方起手。
## 检测与实际飞行共用同一坡面折线及形状扫掠，不再移动 Area2D。
static func has_target(plant: Plant000Base, detect: DetectComponent,
		sweep: bool, edges: Vector2, muzzle: Vector2) -> bool:
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not plant.phase_allows_aim():
		return false
	var slope: MainGameSlope = game.main_game_slope
	var query := BloomerangFlightQuery.new()
	var height: float = muzzle.y - BloomerangFlightQuery.height_at(slope, muzzle.x)
	for direction: int in ([1, -1] if sweep else [1]):
		var endpoint_x: float = edges.y if direction > 0 else edges.x
		var endpoint := Vector2(endpoint_x, height + BloomerangFlightQuery.height_at(slope, endpoint_x))
		var points: Array[Vector2] = BloomerangFlightQuery.path_points(muzzle, endpoint, slope, height)
		for target: Character000Base in game.plant_target_query.lane_targets(game, plant.lane,
				muzzle.x, direction, detect.can_attack_zombie_status, absf(endpoint_x-muzzle.x)):
			if query.area_intersects_path(target.hurt_box_component.hurt_box_real, points):
				return true
	return false

## 从 [param plant] 的 [param launch] 创建未入树的新弹；[param detect] 提供原生状态过滤。
## [param shot] 必须是独立快照；[param sound_tier] 冻结命中音色，母株消失不会丢失声音。
## 调用者先登记回收身份及信号，再将返回的新弹加入 shot.game.bullets。
static func create(plant: Plant000Base, launch: Marker2D, detect: DetectComponent,
		shot: BloomerangShotContext, sound_tier: int) -> Bullet017Boomerang:
	if not is_instance_valid(plant) or not is_instance_valid(launch) or not is_instance_valid(detect):
		return null
	return create_at(plant, launch, shot, launch.global_position, plant.lane,
		detect.can_attack_zombie_status, detect.can_attack_plant_status, sound_tier)

## 以世界坐标 [param origin] 和 [param bullet_lane] 创建未入树的新弹，供离手及命中派生共用。
## [param plant]、[param launch] 可为空；母株死亡不阻断已经离手的合法暴雨，但此入口不决定派生规则。
## [param shot] 提供战场及伤害快照；[param zombie_states]、[param plant_states] 为原弹攻击资格。
## [param sound_tier] 冻结声音档，返回弹的音效、初始化和配置只在此处连接一次。
static func create_at(plant: Plant000Base, launch: Marker2D, shot: BloomerangShotContext,
		origin: Vector2, bullet_lane: int, zombie_states: int, plant_states: int,
		sound_tier: int) -> Bullet017Boomerang:
	if shot == null or not shot.is_active() or not is_instance_valid(shot.game.bullets) \
			or shot.game.bullets.is_queued_for_deletion():
		return null
	var bullet: Bullet017Boomerang = Global.bullet_registry.get_bullet_scenes(
		BulletRegistry.BulletType.Bullet017Boomerang).instantiate() as Bullet017Boomerang # 新弹有独立飞行及命中账本。
	bullet.init_bullet({
		Bullet000NormBase.E_InitParasAttr.BulletLane: bullet_lane,
		Bullet000NormBase.E_InitParasAttr.Position: shot.game.bullets.to_local(origin),
		Bullet000NormBase.E_InitParasAttr.Direction: Vector2(shot.launch_direction, 0.0),
		Bullet000NormBase.E_InitParasAttr.CanAttackZombieState: zombie_states,
		Bullet000NormBase.E_InitParasAttr.CanAttackPlantState: plant_states,
		Bullet000NormBase.E_InitParasAttr.DamageMultiplier: shot.damage_multiplier * shot.base_multiplier,
		Bullet000NormBase.E_InitParasAttr.AttackContext: shot.attack_context,
	})
	bullet.impact_sound_tier = sound_tier
	bullet.projectile_factory = create_at
	bullet.configure_flight(shot, plant, launch)
	bullet.impact_resolved.connect(Audio.play_impact.bind(sound_tier).unbind(2))
	return bullet
