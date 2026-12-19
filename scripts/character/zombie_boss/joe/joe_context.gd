## 只读真实棋盘和身体锚点，向四招提供同一份世界坐标上下文；不创建战斗目标。
extends RefCounted

## 原始锚点几何合同，视觉纹理退出不改变现有捕获坐标。
const SpriteSource = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")

## 四路召唤使用的零起始错列，避开前场植物且保留原演出的纵深。
const SUMMON_COLUMNS: Array[int] = [9, 7, 8, 6]
## 电压的固定演出顺序，跨四条桥折返；只接纳这些格子实际存活的植物。
const TARGET_ORDER: Array[Vector2i] = [Vector2i(1, 5), Vector2i(2, 3), Vector2i(3, 1), Vector2i(1, 1), Vector2i(0, 3)]
## 交给全部特效的共享字典，动作内保持对象身份不变。
var data: Dictionary = {}
## Only explicitly configured almanac actors use this isolated numeric stage layout.
var preview_layout: Dictionary = {}
## 表现根的弱引用，不延长战场或角色生命周期。
var _host: WeakRef
## 最多五个目标的弱引用及其身体中心局部偏移。
var _targets: Array[Dictionary] = []

## [param host] 为真实表现根，[param height] 为世界身高；每次动作重新读取合法格子与植物。
func configure(host: Node2D, height: float) -> void:
	clear()
	_host = weakref(host)
	data.merge({"body_height": height, "fx_height": 290.0, "combat_enabled": is_instance_valid(host.get("combat")), "sun_paths": [], "feet": host.global_position, "rows": PackedFloat32Array(), "targets": PackedVector2Array(), "summon_points": PackedVector2Array(), "barrier_x": host.global_position.x, "strain": 0.0, "energy": 0.0}, true)
	_update_bounds(host)
	var game: MainGameManager = Global.main_game # 仅接受拥有本角色的实际战场。
	if not is_instance_valid(game) or not game.is_ancestor_of(host) or game.board == null:
		data.merge(preview_layout, true)
		return
	var board: BoardRuntime = game.board # 权威棋盘提供脚点、列边界及占格。
	var rows: PackedFloat32Array = PackedFloat32Array() # 实际四路桥面，不使用画面等分值。
	var points: PackedVector2Array = PackedVector2Array() # 与光柱和展示巨人共用的合法落点。
	var fronts: PackedVector2Array = PackedVector2Array() # 每行末三列的真实前沿坐标。
	for row: int in range(board.extent.x): # 当前实际存在的道路。
		var cells: Array[PlantCell] = board.row_cells(row) # 已按列排序的稀疏合法格子。
		if cells.is_empty():
			continue
		var wanted: int = mini(SUMMON_COLUMNS[row % SUMMON_COLUMNS.size()], board.extent.y - 1) # 小棋盘约束到最后有效列。
		var landing: PlantCell = cells[0] # 缺格时就近选择同一条桥上的合法格。
		for cell: PlantCell in cells: # 比较逻辑列，实际位置仍由格子给出。
			if absi(cell.row_col.y - wanted) < absi(landing.row_col.y - wanted):
				landing = cell
		var front: PlantCell = board.cell_at(Vector2i(row, maxi(0, board.extent.y - 3))) # 与区域减伤使用同一列边界。
		if front != null: fronts.append(Vector2(front.get_global_rect().position.x, front.get_spawn_global_position().y))
		rows.append(landing.get_spawn_global_position().y)
		points.append(landing.get_spawn_global_position())
	data.barrier_front_points = fronts
	data.rows = rows
	data.summon_points = points
	var boundary: PlantCell = board.cell_at(Vector2i(0, maxi(0, board.extent.y - 3))) # 后三列最左格的真实边缘。
	if boundary != null:
		data.barrier_x = boundary.get_global_rect().position.x
	for address: Vector2i in TARGET_ORDER: # 确定性表现选点，不形成自动攻击决策。
		var cell: PlantCell = board.cell_at(address) # 该序列在稀疏棋盘上可能缺格。
		if cell != null:
			for plant: Plant000Base in cell.living_plants(): # 叠种只选第一个仍有效的可见主体。
				if _add_target(plant):
					break
	for cell: PlantCell in board.cells(): # 缺株时只以现存植物补足，不制造假目标。
		for plant: Plant000Base in cell.living_plants(): # 同一植物由实例身份去重。
			_add_target(plant)
	_update_targets()

## [param plant] 为实际植物；成功加入新的目标时返回true，最多保留五株。
func _add_target(plant: Plant000Base) -> bool:
	if _targets.size() >= 5 or not is_instance_valid(plant) or plant.is_death or plant.is_show:
		return false
	for record: Dictionary in _targets: # 避免南瓜或多格植物被重复命中。
		if int(record.id) == plant.get_instance_id():
			return false
	var center: Vector2 = _body_center(plant) # 使用原生可见裁片的实际世界中心。
	_targets.append({"ref": weakref(plant), "id": plant.get_instance_id(), "offset": plant.to_local(center), "last": center})
	return true

## 返回 [param plant] 当前可见身体裁片包围盒中心；无图像时使用真实身体根点。
func _body_center(plant: Plant000Base) -> Vector2:
	var bounds: Rect2 = Rect2() # 汇总当前实际显示的原生身体裁片。
	var found: bool = false # 第一片建立有效包围盒。
	if not is_instance_valid(plant.body):
		return plant.global_position
	for child: Node in plant.body.find_children("*", "Sprite2D", true, false): # 不包含检测框或特效目标。
		var sprite: Sprite2D = child as Sprite2D # 当前原画裁片。
		if SpriteSource.source_texture(sprite) == null or not sprite.is_visible_in_tree():
			continue
		var rect: Rect2 = sprite.global_transform * SpriteSource.source_rect(sprite) # 仿射变换后的世界包围盒。
		bounds = bounds.merge(rect) if found else rect
		found = true
	return bounds.get_center() if found else plant.body.global_position

## [param anchors]、[param state] 来自同一帧身体采样；保持手掌、压力和光场严格同拍。
func refresh(anchors: Dictionary, state: Dictionary) -> void:
	for key: String in ["feet", "left_hand", "right_hand", "chest"]: # 不重新推算关节位置。
		if anchors.has(key):
			data[key] = anchors[key]
	var hand: Vector2 = data.get("left_hand", data.get("feet", Vector2.ZERO)) # 星体悬在原生远侧掌外。
	data.star = hand + Vector2(-118.0, -10.0) * float(data.get("fx_height", 290.0)) / 290.0
	data.strain = float(state.get("strain", 0.0))
	data.energy = float(state.get("energy", 0.0))
	_update_targets()
	var host: Node2D = _host.get_ref() as Node2D if _host != null else null # 只借当前仍存活的表现根。
	if is_instance_valid(host) and host.is_inside_tree():
		_update_bounds(host)

## 跟随原目标移动；目标消失后保留最后落点，避免中途跳向另一植株。
func _update_targets() -> void:
	var points: PackedVector2Array = PackedVector2Array() # 当前帧最多五个世界坐标。
	for record: Dictionary in _targets: # 本招固定目标的弱引用记录。
		var plant: Node2D = record.ref.get_ref() as Node2D # 已删除时为null。
		if is_instance_valid(plant) and plant.is_inside_tree():
			record.last = plant.to_global(record.offset)
		points.append(record.last)
	data.targets = preview_layout.get("targets", points) if not bool(data.get("combat_enabled", false)) and not preview_layout.is_empty() else points

## 返回视觉第 [param index] 次命中的同一植物；失效后不在碰撞瞬间偷换目标。
func target_at(index: int) -> Plant000Base:
	if index < 0 or index >= _targets.size(): return null
	var plant: Plant000Base = _targets[index].ref.get_ref() as Plant000Base # 本招固定弱引用目标。
	return plant if is_instance_valid(plant) and plant.is_inside_tree() and not plant.is_death else null

## [param host] 所在视口给出真正可视世界矩形，包含镜头平移与缩放。
func _update_bounds(host: Node2D) -> void:
	var viewport: Viewport = host.get_viewport() # 当前渲染表面，没有新增离屏视口。
	data.bounds = viewport.get_canvas_transform().affine_inverse() * viewport.get_visible_rect()

## 动作离场时解除弱引用及数值容器，不保留上一战斗的节点。
func clear() -> void:
	_host = null
	_targets.clear()
	data.clear()
