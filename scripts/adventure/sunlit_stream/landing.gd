## 跟随种植格移动的水线。整张棋盘一个批次，判定取自原生预览条件，点击仍由手持管理器实时重验。
extends MultiMeshInstance2D

## 已布置的实体网格，每列向下游移动而不改变身份。
var cells: Array[PlantCell]
## 原生手持和落点。
var hand: HandManager
## 材质只写入局部时间，实例数据对应不同格子。
var ink := ShaderMaterial.new()
## 前次看到的手持卡片。
var previous: Card
## 低频提示的再次评估时间，秒。
var refresh := .0
## 当前卡片的种植提示，与实体索引顺序一致。
var available := PackedByteArray()

## 用 [param grid] 作为实际种植序列，并从 [param manager] 读取手上的牌和工具。
func install(grid: Array[PlantCell], manager: HandManager) -> void:
	cells = grid
	hand = manager
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_custom_data = true
	multimesh.instance_count = cells.size()
	multimesh.visible_instance_count = 0
	multimesh.mesh = QuadMesh.new()
	ink.shader = preload("res://shaders/adventure/sunlit_stream/landing.gdshader")
	material = ink
	available.resize(cells.size())
	hide()

## 下一次显示水线时重算当前牌的候选位置，不参与真实扣费。
func invalidate() -> void:
	refresh = .0

## 按 [param amount] 的亮度为手上的 [param card] 点亮袋口。只有本关卡面写此参数，卡牌消费或换手时原实例可能已经退场。
func _glow(card: Card, amount: float) -> void:
	if not is_instance_valid(card) or not card.has_meta(&"stream_border"):
		return
	var paper := card.card_bg.material as ShaderMaterial # 卡片独享的冰玉卡面。
	if is_instance_valid(paper):
		paper.set_shader_parameter(&"selection",amount)

## 在 [param time] 秒的画面中定位提示。卡片、承托、占用与边界变化都会更新，悬停格总是使用原生虚影的实时判定。
func advance(time: float) -> void:
	if hand.curr_hm_status==HandManager.E_HandManagerStatus.Null:
		if visible:
			_glow(previous,.0)
			previous = null
			refresh = .0
			hide()
		return
	show()
	ink.set_shader_parameter(&"second",time)
	var held := hand.hm_character # 原生命中预览。
	var card := held.curr_card if hand.curr_hm_status==HandManager.E_HandManagerStatus.Character else null # 道具没有种植卡。
	var planting := is_instance_valid(card) and is_instance_valid(held.plant_condition) and card.card_reference.card_type==ResourceCardReference.CardType.Plant # 只读取植物的种植条件。
	var recalc := previous!=card or time>=refresh # 整体水线以低频更新，独立于真实瞄准频率。
	if card!=previous:
		_glow(previous,.0)
	if is_instance_valid(card):
		_glow(card,.82+.18*sin(time*4.13))
	if recalc:
		refresh = time+.184
		previous = card
	var cursor := 0 # 本帧进入可见操作区的格数。
	for i: int in cells.size(): # 同一实例可越过画面两端，边界始终按本帧判断。
		var cell := cells[i] # 活动格子。
		if not cell.is_terrain_planting_allowed():
			continue
		var hover := cell==hand.curr_plant_cell # 实时悬停状态。
		var pad := is_instance_valid(cell.get_support_plant()) # 已有睡莲则略微放大外圈。
		if recalc:
			if planting:
				available[i] = int(held.plant_condition.judge_is_can_plant(cell,card.card_reference.content_id))
			else:
				available[i] = int(pad)
		var allowed := held.is_shadow_in_cell if hover and planting else available[i]>0 # 玩家正在操作的格子用最终实际预览。
		var center := to_local(cell.get_slot_anchor_global_position(CharacterRegistry.PlacePlantInCell.Down)-Vector2(.0,16. if pad else 7.)) # 与叶面和角色共享脚点。
		multimesh.set_instance_transform_2d(cursor,Transform2D(.0,Vector2(99.,69.) if pad else Vector2(94.,55.),.0,center))
		multimesh.set_instance_custom_data(cursor,Color(float(allowed),float(hover),float(pad),i*.178))
		cursor += 1
	multimesh.visible_instance_count = cursor
