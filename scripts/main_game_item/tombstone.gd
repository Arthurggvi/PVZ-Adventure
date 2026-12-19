extends Node2D
class_name  TombStone

@onready var tombstone: Sprite2D = $TombstoneMask/tombstone
@onready var gpu_particles_2d: GPUParticles2D = $GPUParticles2D
@onready var mound: Sprite2D = $MoundMask/mound
@onready var tombstone_mask: Panel = $TombstoneMask

## 巨人从任意墓碑复生时的最大初始生命比例；按本次等阶结算后的血量计算。
const GARGANTUAR_REVIVAL_HP_RATIO: float = 1.0 / 6.0

@export var zombie_candidate_list :Array[CharacterRegistry.ZombieType]

var plant_cell:PlantCell
var new_zombie:Zombie000Base
var row_col:Vector2i

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	_init_tombstone()

## 初始化赋值
func init_tombstone(curr_plant_cell:PlantCell):
	self.plant_cell = curr_plant_cell
	self.row_col = plant_cell.row_col

## 随机生成一种墓碑（一共5种）
func _init_random_frame():
	var random_frame = randi_range(0,4)
	tombstone.frame = random_frame
	mound.frame = random_frame
	SoundManager.play_other_SFX("gravestone_rumble")

## 初始化墓碑
func _init_tombstone():
	_init_random_frame()
	gpu_particles_2d.emitting = true
	var mound_ori_position = mound.position
	var tombstone_ori_offset: Vector2 = tombstone.offset
	mound.position = Vector2(39, 84)
	tombstone.offset.y += 83.0
	await get_tree().create_timer(0.5).timeout
	var tween := create_tween()
	tween.tween_property(mound, "position", mound_ori_position, 0.1)
	tween.tween_property(tombstone, "offset", tombstone_ori_offset, 0.5)


## 唯一吞噬者拥有目标，防止重复遮罩位移或消费。
var _grave_buster_owner: WeakRef
var _grave_buster_visual_active: bool = false
var _grave_clip_base_position: Vector2
var _grave_clip_base_size: Vector2

## 预览和提交共用可用性。
func can_be_eaten_by_grave_buster() -> bool:
	return not is_queued_for_deletion() and is_instance_valid(plant_cell) \
		and plant_cell.tombstone == self \
		and (_grave_buster_owner == null or _grave_buster_owner.get_ref() == null)

func claim_grave_buster(eater: Node) -> bool:
	if not is_instance_valid(eater) or not can_be_eaten_by_grave_buster():
		return false
	_grave_buster_owner = weakref(eater)
	return true

func owns_grave_buster(eater: Node) -> bool:
	return _grave_buster_owner != null and _grave_buster_owner.get_ref() == eater

## 保持碑身世界坐标不变，仅改变遮罩，重复调用无效。
func set_grave_buster_visual(eater: Node) -> void:
	if not owns_grave_buster(eater) or _grave_buster_visual_active or is_queued_for_deletion():
		return
	_grave_buster_visual_active = true
	_grave_clip_base_position = tombstone_mask.position
	_grave_clip_base_size = tombstone_mask.size

## The original mask defines the stable bounds; current clipping must not feed back into the jaw path.
func grave_buster_art_bounds() -> Rect2:
	var rect: Rect2 = tombstone.global_transform * tombstone.get_rect()
	var mask_position: Vector2 = _grave_clip_base_position if _grave_buster_visual_active else tombstone_mask.position
	var mask_size: Vector2 = _grave_clip_base_size if _grave_buster_visual_active else tombstone_mask.size
	var original: Rect2 = global_transform * Rect2(mask_position, mask_size)
	return rect.intersection(original)

## Clip the stone above the actual animated jaw, leaving the stone's world transform and bottom fixed.
func update_grave_buster_clip(eater: Node, jaw_world_y: float) -> void:
	if not owns_grave_buster(eater) or not _grave_buster_visual_active:
		return
	var local_y: float = to_local(Vector2(global_position.x, jaw_world_y)).y
	var top: float = clampf(local_y, _grave_clip_base_position.y, _grave_clip_base_position.y + _grave_clip_base_size.y - 0.5)
	var world_sprite: Transform2D = tombstone.global_transform
	tombstone_mask.position = Vector2(_grave_clip_base_position.x, top)
	tombstone_mask.size = Vector2(_grave_clip_base_size.x, _grave_clip_base_size.y - (top - _grave_clip_base_position.y))
	tombstone.global_transform = world_sprite

func release_grave_buster(eater: Node) -> void:
	if not owns_grave_buster(eater):
		return
	_grave_buster_owner = null
	if _grave_buster_visual_active and not is_queued_for_deletion():
		var world_sprite: Transform2D = tombstone.global_transform
		tombstone_mask.position = _grave_clip_base_position
		tombstone_mask.size = _grave_clip_base_size
		tombstone.global_transform = world_sprite
	_grave_buster_visual_active = false

func consume_by_grave_buster(eater: Node) -> bool:
	if not owns_grave_buster(eater) or is_queued_for_deletion() \
			or not is_instance_valid(plant_cell) or plant_cell.tombstone != self:
		return false
	_grave_buster_owner = null
	tombstone_death()
	return true


## Unified grave-cell spawn. Neither the tombstone nor the normal flag-wave
## rules schedule revivals: callers opt in explicitly (e.g. White Duke).
## Only this endpoint assigns grave coordinates and plays the original emerge animation.
## [param allows_loot_drops] 调用者可收紧资格，不能覆盖墓碑自身禁止掉落的来源政策。
## [param wave_index] 为自然波零起始编号；脚本复生与旧小游戏默认无波次归属。
func spawn_from_grave(zombie_type: CharacterRegistry.ZombieType,
		modifier: ZombieSpawnModifier = null, health_ratio: float = 1.0,
		on_created: Callable = Callable(), natural: bool = true,
		anim_multiply: float = 1.0, allows_loot_drops: bool = true, wave_index: int = -1) -> Zombie000Base:
	if not is_inside_tree() or is_queued_for_deletion() or is_instance_valid(new_zombie) \
			or not is_instance_valid(plant_cell) or health_ratio <= 0.0:
		return null
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(self) \
			or not game.zombie_manager.is_game_running():
		return null
	var manager: ZombieManager = game.zombie_manager
	var lane: int = row_col.x
	if not manager.can_spawn_zombie_in_lane(zombie_type, lane):
		return null
	var zombie_init_para: Dictionary = {
		Zombie000Base.E_ZInitAttr.CharacterInitType: Character000Base.E_CharacterInitType.IsNorm,
		Zombie000Base.E_ZInitAttr.Lane: lane,
		Zombie000Base.E_ZInitAttr.CurrWave: wave_index if natural else -1,
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: natural,
		Zombie000Base.E_ZInitAttr.AllowsLootDrops: allows_loot_drops and get_tombstone_kind() != TombStoneManager.WHITE_DUKE_GRAVE_KIND,
	}
	var row: ZombieRow = manager.all_zombie_rows[lane]
	var position_at_grave: Vector2 = plant_cell.get_spawn_global_position() # 当前地块脚点。
	var zombie: Zombie000Base = manager.create_norm_zombie(zombie_type, row,
		zombie_init_para, position_at_grave, Callable(), modifier)
	if not is_instance_valid(zombie):
		return null
	new_zombie = zombie
	# 白爵士的主动复生、墓碑自主复生与普通墓碑出土共用此入口；不提高更低的显式生命比例。
	var initial_ratio: float = minf(health_ratio, GARGANTUAR_REVIVAL_HP_RATIO) \
		if zombie_type == CharacterRegistry.ZombieType.Z024Gargantuar else health_ratio
	if initial_ratio < 1.0:
		var hp: HpComponentZombie = zombie.hp_component as HpComponentZombie # 等阶已安装，保留原最大生命与装备上限。
		hp.curr_hp = maxi(1, ceili(hp.max_hp * initial_ratio))
		if hp.max_hp_armor1 > 0:
			hp.curr_hp_armor1 = maxi(1, ceili(hp.max_hp_armor1 * initial_ratio))
		if hp.max_hp_armor2 > 0:
			hp.curr_hp_armor2 = maxi(1, ceili(hp.max_hp_armor2 * initial_ratio))
	zombie.tree_exiting.connect(_forget_emerging.bind(weakref(zombie)), CONNECT_ONE_SHOT)
	if on_created.is_valid():
		on_created.call(zombie)
	# 白爵士在场时，所有墓碑出土都继承复生外观，包括旗帜波触发的出土。
	for boss: ZB000Base in manager.get_living_bosses():
		if boss is ZB003WhiteDuke:
			zombie.body.start_white_flame_revival()
			break
	_emerge_zombie(zombie, anim_multiply)
	return zombie

## Compatibility with flag waves / old grave event consumers; same emergence path.
func create_new_zombie(zombie_type: CharacterRegistry.ZombieType,
		anim_multiply: float = 1.0) -> void:
	spawn_from_grave(zombie_type, null, 1.0, Callable(), true, anim_multiply)

func _emerge_zombie(zombie: Zombie000Base, anim_multiply: float) -> void:
	await zombie.zombie_up_from_tombstone(maxf(0.01, anim_multiply))
	_forget_emerging(weakref(zombie))

func _forget_emerging(reference: WeakRef) -> void:
	if new_zombie == reference.get_ref():
		new_zombie = null

## 墓碑存档协议。派生类覆盖种类、血量和恢复，旧墓碑保持无血量语义。
func get_tombstone_kind() -> StringName:
	return &"legacy"

func get_current_hp() -> int:
	return 0

func restore_hp(_hp: int) -> void:
	pass

## 墓碑死亡
func tombstone_death():
	if is_queued_for_deletion() or not is_instance_valid(plant_cell) or plant_cell.tombstone != self:
		return
	plant_cell.tombstone_death_update_plant_cell_data()
	queue_free()
