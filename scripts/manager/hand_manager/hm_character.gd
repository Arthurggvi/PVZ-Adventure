## 手持出战卡的预览、格子判定和创建；僵王在植物格子内预览并确认固定位置召唤。
extends Node
class_name HM_Character

## 共享静态视觉快照入口，不复制角色行为。
const VisualSnapshot = preload("res://scripts/adventure/plant_art/visual_snapshot.gd")

## 所属手持管理器。
@onready var hand_manager: HandManager = %HandManager
## 鼠标角色预览与格子虚影的临时挂载节点。
@onready var temporary_character: Node2D = %TemporaryCharacter
## 当前手持的卡片实例，退出状态时清除。
var curr_card: Card = null
## 跟随鼠标的静态角色预览。
var characte_static: Node2D
## 当前格子的半透明静态角色虚影。
var characte_static_shadow: Node2D
## 植物格子判定条件，仅植物卡加载。
var plant_condition: ResourcePlantCondition
## 普通僵尸允许出现的行地形，仅僵尸卡读取。
var zombie_row_type: CharacterRegistry.ZombieRowType = CharacterRegistry.ZombieRowType.Land
## 当前格子是否已通过出战卡放置判定。
var is_shadow_in_cell: bool = false
## 是否启用同列多行的柱子模式。
var is_mode_column: bool = false
## 柱子模式按行保存的额外虚影。
var characte_static_shadow_colum: Array[Node2D] = []
## 当前紫卡的预置植物，退出手持时恢复明暗效果。
var curr_all_preplant_purple: Array[Plant000Base] = []

## 当前一次点击共享的放置上下文，整列复制也使用同一份去重记录。
var _placement_use_context: PlantPlacementUseContext = null
## 本次所有成功创建结果中的最大额外冷却，不按目标数累计。
var _placement_cooldown_extension: float = 0.0

## 从所属关卡读取柱子模式。
func init_hm_character() -> void:
	is_mode_column = hand_manager.game_para.is_mode_column

## 当前预览存在时更新为鼠标的全局位置。
func character_process() -> void:
	if is_instance_valid(characte_static):
		characte_static.global_position = BattleEnvironmentLens.mouse_position(temporary_character)
	if is_instance_valid(hand_manager.curr_plant_cell) and is_instance_valid(characte_static_shadow):
		mouse_enter(hand_manager.curr_plant_cell)

## 开始手持 [param card]，建立独立预览并读取本类型条件。
## 返回是否成功初始化；无效引用和缺少静态预览的卡片不进入手持，不创建战斗角色。
func click_card(card: Card) -> bool:
	if not AllCards.is_battle_card(card.card_reference):
		return false
	if curr_card != null:
		_clear_curr_data()
	# 目录复制静态节点，卡片模板不参与战斗场景生命周期。
	var static_preview: Node2D = AllCards.create_static_preview(card.card_reference, card.promotion_tier())
	if static_preview == null:
		return false
	if static_preview.get_child_count() == 0:
		static_preview.free()
		return false
	curr_card = card
	characte_static = static_preview
	characte_static.get_child(0).scale = Vector2.ONE
	characte_static.z_index = 1
	temporary_character.add_child(characte_static)
	match curr_card.card_reference.card_type:
		ResourceCardReference.CardType.Plant:
			plant_condition = Global.character_registry.get_plant_info(curr_card.card_reference.content_id, CharacterRegistry.PlantInfoAttribute.PlantConditionResource)
			if curr_card.plant_spawn_profile != null:
				plant_condition = curr_card.plant_spawn_profile.placement_condition(plant_condition)
			if plant_condition.is_purple_card:
				start_preplant_purple_light(plant_condition, curr_card.card_reference.content_id)
		ResourceCardReference.CardType.Zombie:
			zombie_row_type = Global.character_registry.get_zombie_info(curr_card.card_reference.content_id, CharacterRegistry.ZombieInfoAttribute.ZombieRowType)
	characte_static_shadow = _create_placement_shadow()
	temporary_character.add_child(characte_static_shadow)
	if is_mode_column and curr_card.card_reference.card_type != ResourceCardReference.CardType.ZombieBoss:
		click_card_column()
	EventBus.push_event("hm_character_hand_card", [curr_card])
	return true

## 创建单个独立落点虚影。普通角色只复制画片；条件专属绘制器由原条件工厂创建。
## 主虚影和整列虚影共用入口，不复制运行中的脚本或节点引用。
func _create_placement_shadow() -> Node2D:
	var shadow: Node2D = VisualSnapshot.capture(characte_static.get_child(0) as Node2D) # 冻结角色外观与层级。
	shadow.modulate.a = 0.0
	if plant_condition == null:
		return shadow
	var special: Node2D = plant_condition.create_placement_preview(curr_card.promotion_tier()) # 独立初始化专用视觉。
	if special == null:
		return shadow
	var variants := Node2D.new() # 普通与伴生落点共用透明度，按实际格子切换。
	variants.name = &"PlacementVariants"
	variants.set_meta(&"placement_variants", true)
	variants.modulate.a = 0.0
	shadow.modulate.a = 1.0
	variants.add_child(shadow)
	variants.add_child(special)
	special.position.y = 6.0
	special.hide()
	return variants


## 让 [param curr_plant_condition] 为 [param plant_type] 找到的预置植物开始明暗提示。
func start_preplant_purple_light(curr_plant_condition: ResourcePlantCondition, plant_type: CharacterRegistry.PlantType) -> void:
	curr_all_preplant_purple = curr_plant_condition.get_all_preplant_purple(Global.main_game.plant_cell_manager.all_plant_cells, plant_type)
	# 本次紫卡可以升级的预置植物。
	for preplant_purple: Plant000Base in curr_all_preplant_purple:
		preplant_purple.preplant_purple_body_light_and_dark()

## 恢复仍然存在的紫卡预置植物明暗状态。
func end_preplant_purple_light() -> void:
	# 预置植物可能在手持期间死亡，需要先检查引用。
	for preplant_purple: Plant000Base in curr_all_preplant_purple:
		if is_instance_valid(preplant_purple):
			preplant_purple.preplant_purple_body_light_and_dark_end()
	curr_all_preplant_purple.clear()

## 释放本次预览、恢复紫卡提示并发出原有手持清除事件。
func _clear_curr_data() -> void:
	if plant_condition != null and plant_condition.is_purple_card:
		end_preplant_purple_light()
	is_shadow_in_cell = false
	if is_instance_valid(curr_card):
		EventBus.push_event("hm_character_clear_card", [curr_card])
	curr_card = null
	if is_instance_valid(characte_static):
		characte_static.queue_free()
	if is_instance_valid(characte_static_shadow):
		characte_static_shadow.queue_free()
	characte_static = null
	characte_static_shadow = null
	plant_condition = null
	zombie_row_type = CharacterRegistry.ZombieRowType.Land
	_clear_curr_data_column()

## 进入 [param plant_cell] 时更新虚影与放置条件，柱子模式同时检查其余行。
func mouse_enter(plant_cell: PlantCell) -> void:
	if curr_card == null:
		return
	is_shadow_in_cell = _update_cell_shadow(plant_cell, characte_static_shadow)
	if is_mode_column:
		_mouse_exit_column()
		if is_shadow_in_cell:
			_mouse_enter_column(plant_cell)

## 更新 [param plant_cell] 上的 [param curr_characte_static_shadow] 并返回能否放置。
## 僵王只检查召唤资格，在当前格子的普通植物位置显示虚影，不读取格子占用或行地形。
func _update_cell_shadow(plant_cell: PlantCell, curr_characte_static_shadow: Node2D) -> bool:
	curr_characte_static_shadow.modulate.a = 0
	if not AllCards.is_battle_card(curr_card.card_reference):
		return false
	var anchor: Vector2 # 当前物理帧的实际放置锚点，单位为棋盘世界像素。
	match curr_card.card_reference.card_type:
		ResourceCardReference.CardType.Plant:
			if not plant_condition.judge_is_can_plant(plant_cell, curr_card.card_reference.content_id) \
					and _reinforce_placement(plant_cell, false) == null:
				return false
			anchor = plant_cell.get_new_plant_static_shadow_global_position(plant_condition.placement_slot(plant_cell))
			if curr_characte_static_shadow.has_meta(&"placement_variants"):
				var attached:bool=plant_condition.uses_companion_slot(plant_cell)
				(curr_characte_static_shadow.get_child(0) as Node2D).visible=not attached
				(curr_characte_static_shadow.get_child(1) as Node2D).visible=attached
		ResourceCardReference.CardType.Zombie:
			if not hand_manager.main_game.zombie_manager.can_place_zombie_at_cell(
				curr_card.card_reference.content_id, plant_cell):
				return false
			anchor = get_zombie_static_shadow_global_position(plant_cell)
		ResourceCardReference.CardType.ZombieBoss:
			# 召唤资格由所属关卡判断，虚影位置使用当前植物格子的已有锚点。
			var manager: ZombieManager = hand_manager.main_game.zombie_manager
			if not is_instance_valid(plant_cell) or plant_cell.is_queued_for_deletion() \
				or not hand_manager.main_game.is_ancestor_of(plant_cell) or not is_instance_valid(manager) \
				or not curr_card.is_can_click or not manager.can_summon_boss(curr_card.card_reference.content_id):
				return false
			anchor = plant_cell.get_new_plant_static_shadow_global_position(CharacterRegistry.PlacePlantInCell.Norm)
		_:
			return false
	# 使用两层各自的画布变换；缩放、镜头横移或甲板升降时仍与实际种下的位置重合。
	curr_characte_static_shadow.position = temporary_character.get_global_transform_with_canvas().affine_inverse() \
		* (plant_cell.get_canvas_transform() * anchor)
	curr_characte_static_shadow.modulate.a = 0.5
	return true

## 返回普通僵尸在 [param plant_cell] 对应行的预览全局位置，包含屋顶坡面修正。
func get_zombie_static_shadow_global_position(plant_cell: PlantCell) -> Vector2:
	var global_pos: Vector2 = plant_cell.get_spawn_global_position() # 即时地块坐标。
	var slope: MainGameSlope = Global.main_game.main_game_slope # 多段斜面和旧屋顶都将基线还原为表现脚点。
	if is_instance_valid(slope) and (plant_cell.board.definition == null or slope.sample_walking_height):
		global_pos.y += slope.get_all_slope_y(global_pos.x)
	return global_pos


## 移出 [param _plant_cell] 时隐藏当前及柱子模式虚影。
func mouse_exit(_plant_cell: PlantCell) -> void:
	is_shadow_in_cell = false
	if is_instance_valid(characte_static_shadow):
		characte_static_shadow.modulate.a = 0
	if is_mode_column:
		_mouse_exit_column()

## 在 [param plant_cell] 重验卡片和落点。成功创建后仅发送一次使用结算并返回 true。
## 返回 false 时由手持管理器保留仍有效的卡片，方便直接改点其他格子。
## 僵王再次检查召唤资格且不执行柱子复制，失败不扣费用或进入冷却。
func click_cell(plant_cell: PlantCell) -> bool:
	if not is_instance_valid(curr_card) or curr_card.is_queued_for_deletion() \
		or not AllCards.is_battle_card(curr_card.card_reference):
		return false
	# 先保留卡槽的显式禁用状态，再重算费用、冷却及本类型的出战条件。
	if not curr_card.is_can_click:
		SoundManager.play_other_SFX("buzzer")
		return false
	curr_card.judge_card_ready()
	if not curr_card.is_can_click:
		SoundManager.play_other_SFX("buzzer")
		return false
	# 点击时复核当前格子，避免地块移动或占用变化后仍依赖上一帧的虚影。
	mouse_enter(plant_cell)
	if not is_shadow_in_cell:
		SoundManager.play_other_SFX("buzzer")
		return false
	var used_card: Card = curr_card # 本次同步事务的实际来源，不从后来手持状态重新读取。
	if not used_card.begin_placement():
		SoundManager.play_other_SFX("buzzer")
		return false
	_placement_use_context = PlantPlacementUseContext.new()
	_placement_use_context.bind_source_card(used_card)
	_placement_cooldown_extension = 0.0
	if not _create_character_at_cell(plant_cell):
		used_card.cancel_placement()
		_placement_use_context = null
		SoundManager.play_other_SFX("buzzer")
		return false
	if is_mode_column and curr_card.card_reference.card_type != ResourceCardReference.CardType.ZombieBoss:
		_click_cell_column(plant_cell)
	# 模式专属附加种植只响应本次玩家主操作，内部复制不重复通知或结算。
	if used_card.card_reference.card_type == ResourceCardReference.CardType.Plant \
			and used_card.plant_spawn_profile != null:
		used_card.plant_spawn_profile.player_placement_committed(plant_cell)
	used_card.complete_placement(_placement_cooldown_extension)
	_placement_use_context = null
	_placement_cooldown_extension = 0.0
	return true

## 在 [param plant_cell] 创建植物或普通僵尸，僵王使用所属关卡的固定位置；返回创建成功与否。
## 本函数不进行卡槽结算，僵王必须返回新实例才算成功。
func _create_character_at_cell(plant_cell: PlantCell) -> bool:
	match curr_card.card_reference.card_type:
		ResourceCardReference.CardType.Plant:
			if _reinforce_placement(plant_cell, true) != null:
				return true # 原株已经提交增益，后续走普通用卡结算。
			var created: Plant000Base = plant_cell.create_plant( # 必须读取实际提交的效果结果，不能按书目预估冷却。
				curr_card.card_reference.content_id, curr_card.card_reference.is_imitater,
				true, false, false, curr_card.plant_spawn_profile,
				PlantCell.PlacementOrigin.Player, _placement_use_context
			)
			if not is_instance_valid(created):
				return false
			_placement_cooldown_extension = maxf(_placement_cooldown_extension, created.placement_cooldown_extension())
			return true
		ResourceCardReference.CardType.Zombie:
			if not hand_manager.main_game.zombie_manager.can_place_zombie_at_cell(
				curr_card.card_reference.content_id, plant_cell):
				return false
			# 普通僵尸仍按行初始化，保留关卡模式与特殊僵尸回调。
			var zombie_init_para: Dictionary = {
				Zombie000Base.E_ZInitAttr.CharacterInitType: Character000Base.E_CharacterInitType.IsNorm,
				Zombie000Base.E_ZInitAttr.Lane: plant_cell.combat_lane,
			}
			return Global.main_game.zombie_manager.create_norm_zombie(
				curr_card.card_reference.content_id,
				Global.main_game.zombie_manager.all_zombie_rows[plant_cell.combat_lane],
				zombie_init_para,
				plant_cell.get_spawn_global_position(),
				GlobalUtils.get_special_zombie_callable(curr_card.card_reference.content_id, plant_cell)
			) != null
		ResourceCardReference.CardType.ZombieBoss:
			return hand_manager.main_game.zombie_manager.try_create_boss_from_card(curr_card.card_reference.content_id) != null
	return false

## 预检或提交 [param cell] 的叠种。[param commit] 为真时由当前冻结卡同步执行。
func _reinforce_placement(cell: PlantCell, commit: bool) -> Plant000Base:
	var profile: PlantSpawnProfile = curr_card.plant_spawn_profile # 原版模式与模仿者仍走普通放置。
	if profile == null or curr_card.card_reference.is_imitater:
		return null
	return profile.reinforce_placement(cell, plant_condition, commit)

## 退出手持角色状态并清理所有预览。
func exit_status() -> void:
	_clear_curr_data()

## 柱子模式为植物格子行或普通僵尸行生成额外预览，不支持僵王。
func click_card_column() -> void:
	# 本类型用于柱子模式的行数。
	var row_count: int = 0
	match curr_card.card_reference.card_type:
		ResourceCardReference.CardType.Plant:
			row_count = Global.main_game.plant_cell_manager.row_col.x
		ResourceCardReference.CardType.Zombie:
			row_count = Global.main_game.zombie_manager.all_zombie_rows.size()
	# 虚影数组索引与行号一致，当前行由主虚影展示。
	for lane: int in range(row_count):
		# 同列虚影独立创建；专用落点绘制器不会因静态复制丢失脚本。
		var column_shadow: Node2D = _create_placement_shadow()
		temporary_character.add_child(column_shadow)
		characte_static_shadow_colum.append(column_shadow)

## 检查 [param plant_cell] 同列的其余行，仅为可放置格子显示额外虚影。
func _mouse_enter_column(plant_cell: PlantCell) -> void:
	for lane: int in characte_static_shadow_colum.size(): # 虚影索引仍对应固定攻击行。
		if lane == plant_cell.row_col.x:
			continue
		var cell: PlantCell = hand_manager.main_game.board.cell_at(Vector2i(lane, plant_cell.row_col.y)) # 缺格不生成虚影。
		if cell != null:
			_update_cell_shadow(cell, characte_static_shadow_colum[lane])


## 隐藏柱子模式所有额外虚影。
func _mouse_exit_column() -> void:
	# 额外预览可能因状态退出释放。
	for shadow: Node2D in characte_static_shadow_colum:
		if is_instance_valid(shadow):
			shadow.modulate.a = 0

## 在 [param plant_cell] 同列的其他可放置行创建角色，不重复发出成功结算信号。
func _click_cell_column(plant_cell: PlantCell) -> void:
	for lane: int in characte_static_shadow_colum.size(): # 正式创建再次查询当前目标。
		var cell: PlantCell = hand_manager.main_game.board.cell_at(Vector2i(lane, plant_cell.row_col.y)) # 稀疏逻辑地址。
		if cell != null and characte_static_shadow_colum[lane].modulate.a != 0:
			_create_character_at_cell(cell)


## 释放本次手持产生的柱子模式预览，退出后清空引用列表。
func _clear_curr_data_column() -> void:
	# 额外虚影均由本手持状态拥有。
	for shadow: Node2D in characte_static_shadow_colum:
		if is_instance_valid(shadow):
			shadow.queue_free()
	characte_static_shadow_colum.clear()
