## 家园编辑会话。预览只读，落点确认后才经主档事务变更房间。
extends Node3D
class_name HomeDecorEditor

## 关闭抽屉由家园宿主恢复普通镜头。
signal close_requested
## 承托组在预览和提交使用相同变换。
const GroupMove = preload("res://scripts/home/editing/home_decor_group.gd")
## 独立的落点投影和初始搜索。
const Targeting = preload("res://scripts/home/editing/home_decor_targeting.gd")
## 播放同一投影与边界校验的中文反馈。
const REASONS := {
	&"outside": "超出可布置区域",
	&"passage": "门口或楼梯需留空",
	&"support": "需要放在空余台面内",
	&"wall": "这一段墙面没有足够的安装空间",
	&"opening": "需避开门窗",
	&"ceiling": "阁楼吊装需靠近屋脊",
	&"window": "此款安装在客厅左侧的独立窗位",
	&"stairs": "此款安装在客厅原楼梯位置",
	&"overlap": "与其他家具重叠",
	&"headroom": "此处屋顶净高不足",
	&"crop_space": "植物成熟后会与家具或屋顶重叠",
}

## 场景、摄影机、抽屉和编辑器共享真实房间。
var _world: HomeStarterWorld
var _rig: HomeCamera
var _drawer: HomeEditorDrawer
var _repository: HomeRepository
## 页面上不接受世界投放的其他控件。
var _hud: Array[Control] = []
## 旁侧面板只拦截各自的触控区域。
var extra_hud: Callable
## 编辑中唯一的预览节点与可复用饰面。
var _preview: HomeDecorPreview
var _palette := HomeFinishPalette.new()
## 最后提交的快照、按房间预索引的占位与会话撤销历史。
var _saved: Dictionary = {}
var _occupied: Dictionary = {}
## 当前面板正在编辑的房间。
var _room: StringName = HomeStarterLayout.LIVING_ID
## 当前已选中的可编辑家具。
var _selected: HomeInteractable
## 搬动预览所持的家具资产和原件 ID，后者为空时放置新家具。
var _asset: StringName
var _moving := ""
## 拖动起始点击与家具落脚点的差，避免按住高处时位置突然偏移。
var _offset := Vector2.ZERO
## 最后一次候选房间、局部格点、90° 步数与拒绝原因。
var _target: StringName
## 台灯预览所在的承载家具，空值表示地坪。
var _support := ""
## 当前选中的承托层板索引，地面为零。
var _surface := 0
## 当前搬动的是带承托物的家具时，保持整个组的独立地面/挂装关系。
var _carrying_group := false
var _point := Vector2.ZERO
var _turns := 0
var _issue: StringName = &"outside"
## 抽屉是否正在接收编辑请求。
var active := false
## 遮盖房间交接时暂停目录、放置确认与撤销。
var room_switching := false

## [param switching] 在两间房之间暂隐预览，落地后重绘目标房间的落点。
func set_room_switching(switching: bool) -> void:
	room_switching = switching
	if switching:
		_preview.clear()
	elif carrying():
		_offer(_target, _point, true, _support, _surface)
	elif is_instance_valid(_selected) and _world.room_in_view(_selected.room_id):
		select_object(_selected)

## [param world]、[param rig]、[param drawer] 是实际场景。[param repository] 可能因预览档缺失。
## [param hud] 为覆盖场景的独立控件，过界拖放会回滚。
func configure(world: HomeStarterWorld, rig: HomeCamera, drawer: HomeEditorDrawer,
		repository: HomeRepository, hud: Array[Control]) -> void:
	_world = world
	_rig = rig
	_drawer = drawer
	_repository = repository
	_hud = hud
	_preview = HomeDecorPreview.new()
	_preview.name = &"PlacementPreview"
	add_child(_preview)
	_drawer.closed.connect(func(): close_requested.emit())
	_drawer.inset_changed.connect(_rig.set_drawer_width)
	_drawer.item_chosen.connect(_choose_item)
	_drawer.finish_chosen.connect(_choose_finish)
	_drawer.action_chosen.connect(_on_action)
	if _repository != null:
		_saved = _repository.view()
		_repository.watch(_refresh_checkpoint)
	_sync_scene({})

## 当前能否为有效的主档编辑。
func available() -> bool:
	return not _saved.is_empty() and _repository != null and _repository.is_current()

## 打开抽屉并选择 [param room] 的饰面。
func begin(room: StringName) -> bool:
	if not available():
		return false
	active = true
	_drawer.set_open(true)
	set_room(room)
	_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor.begin", "点选放置 · 拖动换位"))
	_drawer.allow_undo(_repository != null and _repository.can_undo_decoration(_saved))
	return true

## 收起抽屉，临时拖动自动原位复原。
func end() -> void:
	if not active:
		return
	active = false
	_cancel()
	_drawer.set_open(false)

## 将 [param room] 设为饰面与默认放置房间。物件可沿同一楼层跨房间拖动。
func set_room(room: StringName) -> void:
	if _world.room(room) == null:
		return
	var changed := room != _room # 只有显式改变楼层或房间时重设手上物件预览。
	_room = room
	_update_room()
	if carrying() and (changed or not _world.room_in_view(_target)):
		_offset = Vector2.ZERO
		_start_near_room_center()
	elif not carrying() and is_instance_valid(_selected) and not _world.room_in_view(_selected.room_id):
		_selected = null
		_preview.clear()
		_update_actions()

## 是否正等待放置或搬动。
func carrying() -> bool:
	return active and not _asset.is_empty()

## 返回可能在过渡中原位复现的搬动物件，仅限当前可见房间。
func carried_source() -> HomeInteractable:
	if not _moving.is_empty() and is_instance_valid(_selected) and _world.room_in_view(_selected.room_id):
		return _selected
	return null

## [param screen] 是否在编辑抽屉或其他实际控件上。
func blocks(screen: Vector2) -> bool:
	if PVZCheat.covers_point(screen) or (active and _drawer.covers(screen)) or (extra_hud.is_valid() and extra_hud.call(screen) == true):
		return true
	for control: Control in _hud: # 只拦截可见且会消费手势的界面。
		if control.is_visible_in_tree() and control.get_global_rect().has_point(screen):
			return true
	return false

## 点选 [param object] 时使用编辑操作栏，空位置会取消选中。
func select_object(object: HomeInteractable) -> void:
	if not active or carrying():
		return
	_selected = object if _world.furnishings.contains(object) else null
	if is_instance_valid(_selected):
		var asset := _selected.definition.asset_id # 目录提供挂装提示的真实宽高。
		_preview.indicate(_selected.global_position, HomeDecorCatalog.size_of(asset),
				float(_selected.placement_turns) * PI * .5, true, true, HomeDecorLayout.Mount.kind(asset),
				float(HomeDecorCatalog.ASSETS[asset].height), _selected.global_basis)
	else:
		_preview.clear()
	_update_actions()

## 从 [param screen] 开始拖动已有 [param object]。点在物体上方时保留手指偏移。
func begin_drag(object: HomeInteractable, screen: Vector2) -> bool:
	if not active or carrying() or not _world.furnishings.contains(object) or _fixed_installation(object.definition.asset_id):
		return false
	_selected = object
	_begin_move()
	var mount := HomeDecorLayout.Mount.kind(_asset) # 同一种安装面贯穿抓取与移动。
	if mount in [&"wall", &"ceiling"]:
		var point := Targeting.project_room(screen, _rig.camera, _world, object.room_id, _asset, _turns)
		if point.is_finite():
			_offset = object.grid_point - point
		return true
	var hit: Variant = _surface_point(screen, object.global_position.y) # 原承托面用于保留抓取偏移。
	if hit is Vector3:
		var displacement: Vector3 = object.position - (hit - _room_origin(object.room_id))
		_offset = Vector2(displacement.x, displacement.z)
	return true

## [param screen] 只更新投影，不执行写盘或碰撞同步。
func point_at(screen: Vector2) -> void:
	if room_switching or not carrying() or blocks(screen):
		return
	if HomeDecorLayout.Mount.kind(_asset) == &"wall":
		_point_along_wall(screen)
		return
	if _fixed_installation(_asset):
		return
	if HomeDecorLayout.Surfaces.accepts(_asset) and not _carrying_group:
		var tabletop := Targeting.tabletop_at(screen, _rig.camera, _world, _rig.upstairs,
				_occupied, _asset, _turns, _moving, _offset) # 同一投影的最近兼容承托面。
		if not tabletop.is_empty():
			_offer(tabletop.room, tabletop.point, false, tabletop.id, tabletop.surface)
			return
	var target := Targeting.installation_at(screen, _rig.camera, _world, _rig.upstairs, _asset, _turns, _offset)
	if target.is_empty():
		_offer(&"", Vector2.ZERO)
	else:
		_offer(target.room, target.point)

## 把 [param screen] 投向当前目标房间的墙面，换房后不再引用原摆件房间。
func _point_along_wall(screen: Vector2) -> void:
	var room := Targeting.wall_room(_world, _target, _room) # 保留显式房间切换后的目标。
	if room.is_empty():
		_offer(&"", Vector2.ZERO)
		return
	var point := Targeting.project_room(screen, _rig.camera, _world, room, _asset, _turns)
	if point.is_finite():
		_offer(room, point + _offset)
	else:
		_offer(&"", Vector2.ZERO)

## 在 [param screen] 松开后确认当前地坪坐标或恢复原件。
func drop_at(screen: Vector2) -> void:
	if not carrying():
		return
	if blocks(screen) or not get_viewport().get_visible_rect().has_point(screen):
		_invalid_drop(Global.localization.revision_text("ui.home.home_decor_editor.drop_at", "落点在编辑区域之外"))
		return
	point_at(screen)
	_place()

## 窗口离焦、取消触摸或捏合时恢复原件。[param keep_new] 允许缩放后继续放置新物件。
func interrupt(keep_new := false) -> void:
	if carrying() and (not keep_new or not _moving.is_empty()):
		_cancel()

## 编辑中的 Escape 先取消手上物件，再关闭抽屉。
func escape() -> void:
	if carrying():
		_cancel()
	else:
		close_requested.emit()

## [param action] 为键盘或操作栏动作。
func activate(action: StringName) -> void:
	_on_action(action)

## 从家园库存选取还有可摆放数量的 [param asset]。
func _choose_item(asset: StringName) -> void:
	if room_switching or not active or not available() or not HomeDecorCatalog.is_catalog_item(asset):
		return
	if HomeDecorCatalog.additions(_saved.furniture) >= HomeDecorCatalog.MAX_ADDITIONS or _saved.next_uid >= PlantCardInstance.MAX_JSON_INTEGER:
		_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._choose_item", "已满，请先收起一件"), true)
		return
	var id := String(asset) # 家园库存使用稳定字符串身份。
	var placed := HomeDecorCatalog.placed_counts(_saved.furniture) # 已摆件占用总持有量。
	if int(_saved.owned.get(id, 0)) <= int(placed.get(id, 0)):
		_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._choose_item", "库存不足"), true)
		return
	if HomeDecorLayout.Mount.kind(asset) == &"stairs" and "attic" not in _saved.unlocked:
		_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._choose_item", "解锁阁楼后可替换楼梯"), true)
		return
	var model := _world.furnishings.definition(asset) # 有可用库存时才载入场景模型。
	if model == null:
		return
	_cancel()
	_asset = asset
	_preview.carry(model)
	_drawer.set_active_asset(asset)
	_start_near_room_center()
	var mount := HomeDecorLayout.Mount.kind(asset) # 指针与摆件沿同一安装面预览。
	if mount == &"wall":
		_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._choose_item", "沿墙拖动 · 旋转换墙"))
	elif mount == &"ceiling":
		_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._choose_item", "选择吊装位置"))
	elif mount == &"window":
		_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._choose_item", "安装到客厅左窗"))
	elif mount == &"stairs":
		_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._choose_item", "替换阁楼楼梯"))
	else:
		_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._choose_item", "可放地面或台面") if HomeDecorLayout.Surfaces.accepts(asset) else Global.localization.revision_text("ui.home.home_decor_editor._choose_item", "点选位置"))

## 开始移动选择的原件，但保留它在场景和存档中的原始变换。
func _begin_move() -> void:
	_asset = _selected.definition.asset_id
	_moving = String(_selected.object_id)
	_offset = Vector2.ZERO
	_turns = _selected.placement_turns
	var plot: Dictionary = _saved.get("plots", {}).get(_moving, {}) # 移动预览保留同一盆的作物阶段。
	_preview.carry(_selected.definition, plot)
	_carrying_group = false
	for record: Dictionary in _saved.furniture:
		if record.support != _moving:
			continue
		_carrying_group = true
		var child := _world.furnishings.placed_piece(record.id) # 真实承托物可能是已经播种的花盆。
		if is_instance_valid(child):
			var relative := _selected.global_transform.affine_inverse() * child.global_transform # 承托组跟随父件旋转。
			_preview.carry_dependent(record.id, child.definition, relative, _saved.get("plots", {}).get(record.id, {}))
	_world.furnishings.set_carried(_moving, true)
	_offer(_selected.room_id, _selected.grid_point, true, _selected.support_id, _selected.support_surface)

## 查找当前房间背景中距离中心最近的合法初始预览点。
func _start_near_room_center() -> void:
	var mount := HomeDecorLayout.Mount.kind(_asset) # 窗户与楼梯安装在唯一的真实结构槽中。
	if mount == &"window" or mount == &"stairs":
		_turns = 1 if mount == &"window" else 0
		_offer(_room, HomeDecorLayout.Mount.WINDOW_GRID if mount == &"window" else HomeDecorLayout.Mount.STAIR_GRID, true)
		return
	var opened := HomeDecorLayout.active_rooms(_saved) # 当前真实建筑及施工范围。
	var best := Targeting.near_center(_room, _asset, _turns, _occupied, _moving, opened)
	if best.is_finite():
		_offer(_room, best, true)
		return
	if not _carrying_group and HomeDecorLayout.Surfaces.accepts(_asset):
		var tabletop := Targeting.initial_surface(_room, _asset, _turns, _occupied, _moving, opened)
		if not tabletop.is_empty():
			_offer(_room, tabletop.point, true, tabletop.id, tabletop.surface)
			return
	_offer(_room, Vector2.ZERO, true) # 无合法位置也保留可操作的红色预览。

## 记录候选 [param room] 和 [param point]。[param force] 重绘，[param support] 指向承载的摆件。
func _offer(room: StringName, point: Vector2, force := false, support: String = "", surface := 0) -> void:
	var snapped := HomeStarterLayout.snap(point, not support.is_empty()) # 台面 1cm，其他安装面 5cm。
	if not room.is_empty() and HomeDecorLayout.Mount.kind(_asset) == &"wall":
		snapped = HomeDecorLayout.Mount.grid_wall_point(room, point, _asset, _turns)
	if not force and _target == room and _point.is_equal_approx(snapped) and _support == support and _surface == surface:
		return
	_target = room
	_point = snapped
	_support = support
	_surface = surface
	_issue = HomeDecorLayout.issue(room, snapped, _asset, _turns, _occupied, _moving, support, surface, HomeDecorLayout.active_rooms(_saved))
	if _carrying_group and not room.is_empty():
		var record := _candidate_record(_moving) # 与提交共享的承托根记录。
		var group := GroupMove.project(_saved, record) # 预览子物件必须使用最终整数格点。
		_preview.pose_dependents(group, _moving)
		if _issue.is_empty():
			_issue = GroupMove.issue(_saved, record, _occupied, group)
	if room.is_empty() or room_switching:
		_preview.clear()
	else:
		var pose := HomeDecorLayout.Mount.local_point(room, snapped, _asset, _turns) # 预览与落盘实例使用同一安装矩阵。
		if not support.is_empty():
			pose.y = _support_height(room, support, surface)
		_preview.indicate(_room_origin(room) + pose,
				HomeDecorCatalog.size_of(_asset), float(_turns) * PI * .5, _issue.is_empty(), false,
				HomeDecorLayout.Mount.kind(_asset), float(HomeDecorCatalog.ASSETS[_asset].height),
				HomeDecorLayout.Mount.local_basis(room, snapped, _asset, _turns))
	_update_actions()

## [param screen] 向 [param height] 标高投影，无法命中水平面时返回 null。
func _surface_point(screen: Vector2, height: float) -> Variant:
	return Plane(Vector3.UP, height).intersects_ray(_rig.camera.project_ray_origin(screen), _rig.camera.project_ray_normal(screen))

## 返回 [param room] 内 [param support] 的台面标高，空身份回落为房间地坪。
func _support_height(room: StringName, support: String, surface: int) -> float:
	var piece: Dictionary = _occupied.get(room, {}).get(support, {}) # 当前房间内的承托件。
	return float(HomeDecorLayout.Surfaces.resolve(piece, surface).get("height", 0.0))

## [param id] 的稳定完成面中心。
func _room_origin(id: StringName) -> Vector3:
	return Targeting.room_origin(_world, id)

## 当前合法落点只写入一次装饰事务。
func _place() -> void:
	if not carrying():
		return
	if not _issue.is_empty() or (_target == &"attic") != _rig.upstairs or not _world.room_in_view(_target):
		_invalid_drop(HomeDisplayText.caption("placement.%s" % _issue, REASONS.get(_issue, "请选择有效落点")))
		return
	var proposed := _saved.duplicate(true) # 预览候选从最后确认的状态派生。
	var id := _moving if not _moving.is_empty() else "piece_%d" % proposed.next_uid # 搬动件保留身份。
	var record := _candidate_record(id) # 预览和提交使用同一份候选记录。
	var index := _record_index(proposed.furniture, id) # 移动时同时提交被承载的台灯。
	if index >= 0:
		GroupMove.relocate(proposed.furniture, proposed.furniture[index], record)
		proposed.furniture[index] = record
	else:
		proposed.furniture.append(record)
		proposed.next_uid += 1
	var data: Dictionary = HomeDecorCatalog.ASSETS[_asset] # 落位确认沿用预览的模型尺寸。
	var asset := _asset # 清除手上预览后仍需使用已落位物件的反馈配置。
	var mount := HomeDecorLayout.Mount.kind(_asset) # 墙挂和吊装使用实物安装面的提示。
	var pose := HomeDecorLayout.Mount.local_point(_target, _point, _asset, _turns) # 已验证的房间局部锚。
	if not _support.is_empty():
		pose.y = _support_height(_target, _support, _surface)
	var anchor := _room_origin(_target) + pose # 提示从实际摆件的位置发出。
	var yaw := float(_turns) * PI * .5
	if not _commit(proposed):
		_invalid_drop(Global.localization.revision_text("ui.home.home_decor_editor._place", "放置未保存，请重试"))
		return
	_cancel()
	var placed := _world.furnishings.placed_piece(id) # 写盘成功后才在实体上触发材质反馈。
	if placed != null:
		placed.play_motion(true)
	_preview.landed(anchor, data.size, yaw, mount, float(data.height), asset,
			HomeDecorLayout.Mount.local_basis(StringName(record.room), Vector2(record.grid_x, record.grid_z) * HomeStarterLayout.placement_grid(not String(record.support).is_empty()), asset, int(record.turns)))
	_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._place", "已保存位置"))

## 将当前预览转成 [param id] 的持久记录，不写盘。
func _candidate_record(id: String) -> Dictionary:
	var grid := Vector2i((_point / HomeStarterLayout.placement_grid(not _support.is_empty())).round()) # 对应安装面的持久格点。
	return {"id": id, "asset": String(_asset), "room": String(_target),
			"grid_x": grid.x, "grid_z": grid.y, "turns": _turns, "support": _support, "surface": _surface}

## [param message] 为被拒绝的原因。新件保持可重试，原有物件自动复原。
func _invalid_drop(message: String) -> void:
	if not _moving.is_empty():
		_cancel()
		message += Global.localization.revision_text("ui.home.home_decor_editor._invalid_drop", " · 已恢复原位")
	_drawer.feedback(message, true)

## 结束手上操作；取消时恢复真实物体，避免预览影响存档状态。
func _cancel() -> void:
	if not _moving.is_empty():
		_world.furnishings.set_carried(_moving, false)
	_selected = null
	_asset = &""
	_moving = ""
	_target = &""
	_support = ""
	_surface = 0
	_carrying_group = false
	_offset = Vector2.ZERO
	_turns = 0
	_issue = &"outside"
	_preview.clear()
	_preview.release_ghost()
	_drawer.set_active_asset(&"")
	_update_actions()

## 应用 [param category] 的 [param style] 到当前房间。
func _choose_finish(category: String, style: String) -> void:
	if room_switching or not active:
		return
	if not HomeDecorCatalog.owns_finish(_saved.get("finish_owned", {}), category, style):
		_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._choose_finish", "在家居百货购买后可用"), true)
		return
	_cancel()
	var proposed := _saved.duplicate(true) # 每间房各自存储，换回原色即移除覆盖。
	var room := String(_room) # 和存档中房间键保持同一类型。
	var old: Dictionary = proposed.finishes.get(room, {}) # 另一类饰面沿用房间原有选择。
	if style == HomeDecorCatalog.DEFAULT_FINISH:
		old.erase(category)
	else:
		old[category] = style
	if old.is_empty():
		proposed.finishes.erase(room)
	else:
		proposed.finishes[room] = old
	if _commit(proposed):
		_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._choose_finish", "已应用到") + HomeDisplayText.room_name(_room))
	else:
		_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._choose_finish", "饰面未保存，请重试"), true)

## 执行 [param action] 并同步控制区。
func _on_action(action: StringName) -> void:
	if room_switching or not active:
		return
	match action:
		&"move":
			if is_instance_valid(_selected) and not carrying() and not _fixed_installation(_selected.definition.asset_id):
				_begin_move()
		&"rotate":
			if not carrying() and is_instance_valid(_selected):
				if _fixed_installation(_selected.definition.asset_id):
					return
				_begin_move()
			if carrying():
				if _fixed_installation(_asset):
					_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._on_action", "沿用房间的固定安装方向"))
					return
				_turns = posmod(_turns + 1, 4)
				var room := _room if _target.is_empty() else _target # 离开可见墙面时沿用当前编辑房间。
				if HomeDecorLayout.Mount.kind(_asset) == &"wall":
					_offset = Vector2.ZERO
					room = _room if room.is_empty() else room
				_offer(room, _point, true, _support, _surface)
		&"place":
			_place()
		&"cancel":
			_cancel()
			_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._on_action", "点选放置 · 拖动换位"))
		&"store":
			_store_item()
		&"undo":
			_undo_last()

## 收起选中的摆件与其承载的台灯，返还各自的可摆放数量。
func _store_item() -> void:
	if not is_instance_valid(_selected) or carrying():
		return
	var id := String(_selected.object_id) # 正式摆件身份。
	if _saved.work_orders.has(id):
		_drawer.feedback(HomeDisplayText.caption("workshop.store", "领取成品后可收起"), true)
		return
	if _has_planted_dependent(id):
		_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._store_item", "清空花盆后可收起"), true)
		return
	var proposed := _saved.duplicate(true) # 原有数量仍保存在库存，移除已摆记录即可归还。
	proposed.furniture = proposed.furniture.filter(func(piece: Dictionary) -> bool: return piece.id != id and piece.support != id)
	if not HomeCheckpoint.PlacementMigration.normalize(proposed, HomeCheckpoint.VERSION):
		_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor.store_stairs_blocked", "请先移开楼梯位置的家具"), true)
		return
	var asset := _selected.definition # 保留成交前的模型和变换，场景提交后实体已释放。
	var pose := _selected.global_transform
	if _commit(proposed):
		_cancel()
		if HomeDecorLayout.Mount.kind(asset.asset_id).is_empty():
			_preview.recalled(asset, pose)
		_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._store_item", "已收回家园库存"))
	else:
		_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._store_item", "收起未保存，请重试"), true)

## [param id] 本身或其承托物是否仍绑定一株已播种作物。
func _has_planted_dependent(id: String) -> bool:
	var plots: Dictionary = _saved.get("plots", {}) # 只读正式作物身份。
	return plots.has(id) or _saved.furniture.any(func(piece: Dictionary) -> bool:
			return piece.support == id and plots.has(piece.id))

## 撤销仓库真实成功的上一步，不允许界面恢复任意旧许可。
func _undo_last() -> void:
	if _repository == null or not _repository.can_undo_decoration(_saved):
		return
	_cancel()
	var restored := _repository.undo_decoration(_saved)
	if restored.is_empty():
		_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._undo_last", "撤销未保存，请重试"), true)
		return
	_accept_saved(restored)
	_drawer.feedback(Global.localization.revision_text("ui.home.home_decor_editor._undo_last", "已撤销上一步"))

## [param proposed] 的普通装修提交只能使用当前布局许可。
func _commit(proposed: Dictionary) -> bool:
	var saved := _repository.commit_decoration(_saved, proposed)
	if saved.is_empty():
		return false
	_accept_saved(saved)
	return true

## 仅成功保存后更新真实场景、占位和操作按钮。
func _accept_saved(saved: Dictionary) -> void:
	if saved != _saved:
		var previous := _saved
		_saved = saved
		_sync_scene(previous)
	_update_room()
	_drawer.allow_undo(_repository != null and _repository.can_undo_decoration(_saved))

## 其他入口提交库存后刷新可摆放数量，正在操作的家具保留预览。
func _refresh_checkpoint() -> void:
	var updated := _repository.view() # 只接纳当前绑定的正式档案。
	if updated.is_empty() or updated == _saved:
		return
	var previous := _saved # 领取仅变更库存，其他外部提交则重置旧的编辑会话。
	if updated.furniture != previous.get("furniture", []) or updated.finishes != previous.get("finishes", {}):
		_cancel()
		_repository.clear_decoration_history()
		_drawer.allow_undo(false)
	_saved = updated
	_sync_scene(previous)
	_update_room()
	if carrying():
		_offer(_target, _point, true, _support, _surface) # 工地或库存变动后立即刷新落点。

## [param previous] 供场景和抽屉增量同步家具和饰面。
func _sync_scene(previous: Dictionary) -> void:
	var records: Array = _saved.get("furniture", []) # 仅有玩家已保存的布置才装配实物。
	var owned: Dictionary = _saved.get("owned", {}) # 家园库存与摆放分别通知抽屉。
	var finish_owned: Dictionary = _saved.get("finish_owned", {}) # 所有房间共用的已购买饰面。
	var dark_lamps: Dictionary = _saved.get("dark_lamps", {}) # 开关变化只同步灯光，避免重置临时游玩物理。
	if dark_lamps != previous.get("dark_lamps"):
		_world.furnishings.set_lamp_states(dark_lamps, previous.is_empty())
	if records != previous.get("furniture") or owned != previous.get("owned") or finish_owned != previous.get("finish_owned"):
		_drawer.set_inventory(owned, records, finish_owned)
	if records != previous.get("furniture"):
		_world.furnishings.apply(records)
	if records != previous.get("furniture") or _saved.get("plots", {}) != previous.get("plots", {}):
		_occupied = HomeDecorLayout.occupancy(HomeDecorLayout.pieces(records, false, _saved.get("plots", {})))
	var old: Dictionary = previous.get("finishes", {})
	var applied: Dictionary = _saved.get("finishes", {})
	for id: StringName in HomeStarterLayout.ROOM_NAMES: # 逐房发生变更，复用替换材质。
		var before: Dictionary = old.get(String(id), {})
		var after: Dictionary = applied.get(String(id), {})
		if before != after:
			_apply_room_finish(id, after)

## 装配 [param rooms] 后补上已存家具和饰面，覆盖首屏读取失败后重试的房间。
func sync_mounted_rooms(rooms: Array[StringName]) -> void:
	if rooms.is_empty():
		return
	_world.furnishings.apply(_saved.get("furniture", []), rooms)
	if not _moving.is_empty():
		_world.furnishings.set_carried(_moving, true)
	var finishes: Dictionary = _saved.get("finishes", {}) # 每房的墙面和地面覆盖。
	for id: StringName in rooms: # 装配前不存在可接收饰面的场景节点。
		_apply_room_finish(id, finishes.get(String(id), {}))

## 将 [param finishes] 投影到 [param id] 的完成面。
func _apply_room_finish(id: StringName, finishes: Dictionary) -> void:
	_world.set_room_finishes(id, _palette.material("floor", finishes.get("floor", "original")),
			_palette.material("wall", finishes.get("wall", "original")))

## 同步当前房间及饰面选中状态。
func _update_room() -> void:
	_drawer.set_room(HomeDisplayText.room_name(_room), _saved.get("finishes", {}).get(String(_room), {}))

## 同步放置、搬动、旋转和原位恢复的操作状态。
func _update_actions() -> void:
	if carrying():
		_drawer.show_actions(HomeDisplayText.asset_name(_asset), HomeDisplayText.caption("placement.%s" % _issue, REASONS.get(_issue, "可放置")), true, _issue.is_empty(), false)
	elif is_instance_valid(_selected):
		var plot: Dictionary = _saved.get("plots", {}).get(String(_selected.object_id), {}) # 有作物时可搬动，完成采收或回收后可收起。
		var state := Global.localization.revision_text("ui.home.home_decor_editor._update_actions", "已选中") if plot.is_empty() else (Global.localization.revision_text("ui.home.home_decor_editor._update_actions", "回收种子后可收起") if plot.plant == HomePlantingRules.MARIGOLD else Global.localization.revision_text("ui.home.home_decor_editor._update_actions", "采收植物卡后可收起"))
		var fixed := _fixed_installation(_selected.definition.asset_id) # 建筑件只提供原槽位回收。
		var in_use: bool = _saved.work_orders.has(String(_selected.object_id)) # 设备可搬动，领取后才能入库。
		if in_use:
			state = HomeDisplayText.caption("workshop.store", "领取成品后可收起")
		if plot.is_empty() and _has_planted_dependent(String(_selected.object_id)):
			state = Global.localization.revision_text("ui.home.home_decor_editor.support_has_crop", "移开已种植花盆后可收起")
		_drawer.show_actions(HomeDisplayText.asset_name(_selected.definition.asset_id, _selected.display_name), Global.localization.revision_text("ui.home.home_decor_editor._update_actions", "已安装") if fixed else state, false, false, not in_use and not _has_planted_dependent(String(_selected.object_id)), not fixed)
	else:
		_drawer.show_actions("", "", false, false, false)

## [param asset] 是否只能安装在既有结构槽位。
static func _fixed_installation(asset: StringName) -> bool:
	return HomeDecorLayout.Mount.kind(asset) in [&"window", &"stairs"]

## 在 [param records] 找出 [param id] 的当前摆放记录。
func _record_index(records: Array, id: String) -> int:
	for index: int in records.size(): # 按稳定身份更新，避免移动时克隆对象。
		if records[index].id == id:
			return index
	return -1
