extends Plant000Base
class_name Plant023TorchWood

## 只在正式战场登记；弹体命中时才检查原版火炬优先判定。
const BATTLE_GROUP: StringName = &"native_torchwood"
const Transfer = preload("res://scripts/bullet/torchwood_projectile_transfer.gd")
## 乱流的经过增强保持独立，不借用原版弹种转换。
var payload_modifier: Callable
const Infusion = preload("res://scripts/adventure/research/torchwood_infusion.gd")
const Loki = preload("res://scripts/adventure/research/torchwood_loki_payload.gd")
## 战场、卡面和图鉴使用同一套火焰配色。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_torchwood_promotion_art.gd")
## 入树前冻结单株所有选中分支。
var _promotion_rules: Dictionary = {}
## 同株同阶段共享不可变强化快照，避免每颗弹复制技能书。
var _cached_infusion: RefCounted
## 仅正式实体登记本棋盘几何；承托重挂时重新登记同一身份。
var _torchwood_geometry: RefCounted
## 原始火焰碰撞器无需逐弹查找节点。
@onready var flame_shape: CollisionShape2D = $Area2DUpBullet/CollisionShape2D

## 原始占格在入树前已经准备，展示株没有棋盘。
func _enter_tree() -> void:
	if character_init_type != E_CharacterInitType.IsNorm or not is_instance_valid(plant_cell) or plant_cell.board == null:
		return
	_torchwood_geometry = plant_cell.board.ensure_torchwood_geometry()
	_torchwood_geometry.register(self, get_node(^"Area2DUpBullet/CollisionShape2D"))
	set_notify_transform(true)

## 实际脱树与换格重挂对称撤销；不保留旧场景的碰撞器。
func _exit_tree() -> void:
	if _torchwood_geometry != null:
		_torchwood_geometry.unregister(get_instance_id())
		_torchwood_geometry = null
	set_notify_transform(false)

## 同一步内的实际位置变化必须使已采样几何失效。
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and _torchwood_geometry != null:
		_torchwood_geometry.invalidate()

func configure_promotion(event: Dictionary) -> void:
	_promotion_rules[str(event.kind)] = event.duplicate(true)

## 在原生角色初始化前按冻结的转数设置火焰，过火修饰仍读取所选技能分支。
func _ready() -> void:
	if plant_spawn_profile != null:
		PromotionArt.apply_to_body($Body/BodyCorrect, plant_spawn_profile.promotion_tier())
	super()

## 物理投射物与有效火炬的共同资格；普通点火、转职与弹种转换分别去重。
func accepts_projectile(bullet: Bullet000NormBase) -> bool:
	if not is_instance_valid(bullet) or not bullet.is_physical_projectile() or not can_torch_act() \
			or bullet.bullet_camp != CharacterRegistry.CharacterType.Plant or not bullet._native_contact_open() or not bullet.is_attack_active():
		return false
	# 原版按行绑定的豌豆转换保留同行合同；跨行追踪、抛射等按真实轨迹。
	if not payload_modifier.is_valid() and not bullet.can_receive_native_torchwood():
		return false
	return not (_native_conversion(bullet) and bullet.is_activate_lane and bullet.lane != lane)

## 实际经过火焰的任意友方原生弹，首个有转职的火炬消费唯一机会。
func try_infuse(bullet: Bullet000NormBase) -> bool:
	if not bullet.can_receive_native_torchwood() or _promotion_rules.is_empty() or bullet.torchwood_infusion != null or bullet.bullet_camp != CharacterRegistry.CharacterType.Plant \
		or bullet.is_queued_for_deletion() or not bullet.is_attack_active() or is_death or is_sleeping or is_hypno or is_queued_for_deletion():
		return false
	var infusion: RefCounted = capture_infusion()
	if infusion == null:
		return false
	infusion.grant(bullet)
	if infusion.randomize_payload:
		return Loki.morph(bullet)
	return false

## 所有有效火炬参与实体弹接触，转职组用于跳过已完成基础点火的弹体。
func ready_norm() -> void:
	super()
	add_to_group(BATTLE_GROUP)
	if not _promotion_rules.is_empty():
		add_to_group(&"promoted_torchwood")

## 仅有效植物提供快照；快照不依赖之后的母株存活。
func can_torch_act() -> bool:
	if is_death or is_sleeping or is_hypno or is_queued_for_deletion() or not is_inside_tree() \
			or is_being_relocated or is_activity_blocked() or is_cold_frozen() or not phase_allows_hit():
		return false
	var game: MainGameManager = Global.main_game # 真实占格、战局及有效行必须同时成立。
	return is_instance_valid(game) and game.is_inside_tree() and game.get_tree().current_scene == game \
		and game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME and not game._round_end_claimed \
		and game.is_ancestor_of(self) and is_instance_valid(plant_cell) and not plant_cell.is_queued_for_deletion() \
		and plant_cell.process_mode != Node.PROCESS_MODE_DISABLED and plant_cell.is_visible_in_tree() \
		and game.board != null and plant_cell.board == game.board and game.board.cell_by_id(plant_cell.cell_id) == plant_cell \
		and plant_cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Norm) == self \
		and is_instance_valid(game.zombie_manager) and game.zombie_manager.is_lane_open(plant_cell.combat_lane)

func capture_infusion() -> RefCounted:
	if _promotion_rules.is_empty() or payload_modifier.is_valid() or not can_torch_act():
		return null
	if _cached_infusion == null or not _cached_infusion.shot.is_active() or _cached_infusion.shot.lane != lane:
		_cached_infusion = Infusion.capture(self, _promotion_rules)
	return _cached_infusion

## 同一行、同一格仅转化一次；专属弹体按其显式 is_can_up 资格处理。
func can_convert(bullet: Bullet000NormBase) -> bool:
	return not payload_modifier.is_valid() and can_torch_act() \
		and is_instance_valid(plant_cell) and is_instance_valid(bullet) \
		and not bullet.is_queued_for_deletion() and bullet.is_attack_active() \
		and bullet is BulletLinear000Base and bullet.flight_binding == null \
		and bullet.bullet_camp == CharacterRegistry.CharacterType.Plant \
		and bullet.is_can_up and (not bullet.is_activate_lane or bullet.lane == lane) \
		and bullet.last_torchwood_column != plant_cell.row_col.y \
		and bullet.bullet_type in [BulletRegistry.BulletType.Bullet001Pea, BulletRegistry.BulletType.Bullet002PeaSnow]

## 经典卡火炬：直线向前豌豆在接近树桩的前40像素暂缓僵尸碰撞。
## 使用真实火焰碰撞框；不能让邻行、已过火或特殊弹体挡掉命中。
func should_delay_collision(bullet: Bullet000NormBase) -> bool:
	if bullet.lane != lane or not can_convert(bullet) or bullet.direction.x <= 0.0 or absf(bullet.direction.y) > 0.01:
		return false
	if not is_instance_valid(flame_shape) or flame_shape.shape == null:
		return false
	var zone: Rect2 = flame_shape.global_transform * flame_shape.shape.get_rect()
	var shot: CollisionShape2D = bullet.torchwood_contact_shape
	if shot == null or shot.shape == null:
		return false
	var rect: Rect2 = shot.global_transform * shot.shape.get_rect()
	var ahead: Rect2 = Rect2(rect.position + Vector2(40.0, 0.0), rect.size)
	return rect.intersects(zone) or ahead.intersection(zone).size.x > 10.0 and ahead.intersects(zone)

## 原版变形资格只对应可转换的普通豌豆/冰豆，其他实体弹共享基础点火。
func _native_conversion(bullet: Bullet000NormBase) -> bool:
	return bullet.is_can_up and bullet.flight_binding == null and bullet is BulletLinear000Base \
		and bullet.bullet_type in [BulletRegistry.BulletType.Bullet001Pea, BulletRegistry.BulletType.Bullet002PeaSnow]

## [param bullet] 可在不同火炬完成未消费的基础点火；同株洛基换形不能重新进入自己的接触。
func _base_pending(bullet: Bullet000Base) -> bool:
	return not bullet.torchwood_base_boosted and (bullet.torchwood_infusion == null \
		or not bullet.torchwood_infusion.randomize_payload or bullet.torchwood_infusion.shot.source_id != get_instance_id())

## [param bullet] 仍存在未消费的交互资格时才参与实际扫掠。
func needs_projectile_contact(bullet: Bullet000NormBase) -> bool:
	if not is_instance_valid(bullet):
		return false
	# 已消费资格的弹体在验证战局及火炬状态之前直接返回。
	if payload_modifier.is_valid():
		return bullet.payload_augmentation.is_valid() and accepts_projectile(bullet)
	if bullet.external_torchwood_only or not bullet.can_receive_native_torchwood():
		return false
	var conversion: bool = _native_conversion(bullet) # 原生冰豆与普通豆仍按原版转换。
	var pending: bool = (conversion and bullet.last_torchwood_column != plant_cell.row_col.y if is_instance_valid(plant_cell) else false) \
		or (not conversion and _base_pending(bullet)) or (not _promotion_rules.is_empty() and bullet.torchwood_infusion == null)
	return pending and accepts_projectile(bullet)

## [param bullet] 的实际接触已由原生碰撞或连续弹道确认；返回是否因换形退出旧实体。
func affect_projectile(bullet: Bullet000NormBase) -> bool:
	if not needs_projectile_contact(bullet):
		return false
	if payload_modifier.is_valid():
		payload_modifier.call(bullet)
		return bullet.is_queued_for_deletion()
	# 原版豌豆、冰豆仍使用明确的换形规则；其余真实弹药获得通用点火。
	# 原版冰豆第一次只解冻；其他实体弹基础点火均与转职加算（洛基换形也不例外）。
	if _base_pending(bullet) and (not _native_conversion(bullet) or (bullet.bullet_type == BulletRegistry.BulletType.Bullet001Pea and can_convert(bullet))):
		bullet.apply_torchwood_base()
	if try_infuse(bullet):
		return true
	if can_convert(bullet):
		Transfer.replace(bullet, plant_cell.row_col.y)
	return bullet.is_queued_for_deletion()

## 原生 Area2D 与连续扫掠使用同一个接触事务。
func _on_area_2d_up_bullet_area_entered(area: Area2D) -> void:
	affect_projectile(area.owner as Bullet000NormBase)
