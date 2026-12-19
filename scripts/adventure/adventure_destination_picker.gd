## 航海图展示当前场景、可去目的地与航线；确认后仍由宿主导航，地图不读写存档。
extends Control

## [param destination_id] 为稳定地区 ID，宿主仍须验证并调用正式路由。
signal destination_selected(destination_id: String)
## 关闭按钮和取消键共用的窗口退场信号。
signal close_requested
## [param covered] 表示已展开的海图实际盖住背景，可暂停被盖住的绘制。
signal background_coverage_changed(covered: bool)
## 只持有航海图静态布局和路由许可。
const Catalog = preload("res://scripts/adventure/destination_catalog.gd")
## 航海图的原画和固定情报栏。
const Atlas = preload("res://scripts/adventure/ui/adventure_atlas_view.gd")
## 海图的底衬样式。
const Style = preload("res://scripts/adventure/ui/adventure_atlas_style.gd")
## 只在海滨港口使用的同位取景，其他来源继续复用自己的弹层表现。
const HarborReveal = preload("res://scripts/adventure/ui/adventure_harbor_reveal.gd")
## 镜头在整段开合的这个位置接到原生海图，余下行程用来落下地标和情报。
const HARBOR_CHART_SETTLE := 0.78

## 后台准备后传入的展示目录。
var layout: Dictionary = {}
## 来源场景映射出的实际目的地；独立打开时默认为港口。
var current_destination_id := "town"
## 从玩法返回时优先选中的目的地。
var preferred_destination_id := ""
## 导航控制器从实际港口打开时提供的背景宿主。
var harbor_source: Control
## 本窗口的全幅底衬，实景接管时保持不可见以露出港口。
var _sheet: ColorRect
## 只在港口图形模式下装配的水纹取景。
var _harbor: HarborReveal
## 首次取景之前，港口海图可在同一导航锁内分帧组装。
var _assembling := false
## 当前动作等待宿主，避免重复切场。
var _routing := false
## 已通知宿主的覆盖状态，窗口尺寸和开关阶段变化时才更新。
var _covers_background := false
## 地图中当前选中的目的地，可能与当前位置不同。
var _selected_id := ""
## 本次确实可见的全部目录项。
var _destinations: Dictionary = {}
## 本窗口已生成的缩略图裁切，重选时直接复用。
var _posters: Dictionary[String, Texture2D] = {}
## 开放图钉、确认及关闭按钮形成的模态焦点环。
var _focusable: Array[Control] = []
## 画布不与过渡容器争用位置及缩放。
@onready var canvas: Atlas = $MotionRoot/DesignCanvas
## 管理窗口的开关阶段，港口为它提供一条正反方向共用的取景。
@onready var motion: Node = $ModalMotion

## 装配正式海图：点击地标只选中，情报栏按钮才提交导航。
func _ready() -> void:
	# 仅英文启动时绑定场景自带的固定文案，原版场景与动态状态保持不变。
	if Global.localization.get_locale() != "zh_CN":
		if get_node_or_null("EntryError") != null and get_node("EntryError").title == "无法进入冒险":
			get_node("EntryError").title = Global.localization.revision_text("scene.adventure.AdventureDestinationPicker.EntryError.title", "无法进入冒险")
	motion.opened.connect(_on_opened)
	motion.closed.connect(close_requested.emit)
	resized.connect(_fit_canvas)
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(_fit_canvas)
		Global.mobile.style_dialog($EntryError)
	var catalog := Catalog.new() # 独立打开仍能读取同一目录。
	if layout.is_empty():
		layout = catalog.load_layout()
	var graphical := is_instance_valid(harbor_source) and DisplayServer.get_name() != "headless" # 只有实景取景使用分帧布局。
	_assembling = graphical and not layout.is_empty() and not Global.config_service.optional_rendering_disabled
	if _assembling:
		$Shade.hide()
		$MotionRoot.hide()
	_sheet = ColorRect.new()
	_sheet.color = Style.SHELL
	_sheet.mouse_filter = MOUSE_FILTER_IGNORE
	canvas.add_child(_sheet)
	var atlas: Texture2D = load(Catalog.ROOT + str(layout.chart)) if not layout.is_empty() else null # 后台批次持有首屏原画。
	await canvas.setup(atlas, _assembling)
	_sheet.size = canvas.size
	canvas.back.pressed.connect(_close)
	canvas.action.pressed.connect(_confirm_destination)
	if layout.is_empty():
		canvas.action.hide()
		_focusable.append(canvas.back)
		_fit_canvas()
		remove_meta("prepared_resources")
		motion.play_open()
		show_entry_error(catalog.error_message)
		return
	for destination: Dictionary in layout.destinations: # 保持正式导航的目的地顺序。
		var id: String = destination.id # 地图选中和宿主路由共用同一个键。
		_destinations[id] = destination
		var role := "current" if id == current_destination_id else ("rift" if id == "rift" else "") # 当前港口未必是城镇。
		var pin: BaseButton = canvas.chart.add_pin(id, destination.name, _point(destination.anchor), role,
			_select_destination.bind(id), Catalog.can_enter(destination)) # 图钉负责选中，不直接切场。
		if not pin.disabled:
			_focusable.append(pin)
			if destination.has("poster") and has_meta(&"prepared_resources"):
				var poster := ResourceLoader.get_cached_ref(Catalog.ROOT + str(destination.poster)) as Texture2D # 只接手批次已读入的缩略图。
				if poster != null:
					_posters[id] = poster
		if _assembling:
			await get_tree().process_frame
	if not _focusable.is_empty():
		_focusable.append(canvas.action)
	_focusable.append(canvas.back)
	_link_focus()
	_selected_id = current_destination_id if _destinations.has(current_destination_id) else "zombie_island"
	if current_destination_id == "town":
		_selected_id = "wonderland" if can_select("wonderland") else "zombie_island"
	if can_select(preferred_destination_id):
		_selected_id = preferred_destination_id
	_show_destination(false)
	_fit_canvas()
	_prepare_harbor(atlas)
	remove_meta("prepared_resources") # 海图及可选目的地缩略图由本次窗口持有，其他批次资源不再需要。
	_assembling = false
	$MotionRoot.show()
	motion.play_open()
	SoundManager.play_town_bgm()

## [param art] 是已准备好的海图原画，取景不会加载截图或另一份地图。
func _prepare_harbor(art: Texture2D) -> void:
	if not is_instance_valid(harbor_source) or art == null or DisplayServer.get_name() == "headless":
		return
	$Shade.hide()
	if Global.config_service.optional_rendering_disabled:
		motion.follow_track(_set_static_harbor, Vector2.ZERO)
		return
	_harbor = HarborReveal.new()
	_harbor.name = "HarborReveal"
	add_child(_harbor)
	move_child(_harbor, $MotionRoot.get_index())
	var town: Dictionary = _destinations["town"] # 用正式图钉的经纬接回近海标记。
	_harbor.setup(harbor_source, canvas, art, _point(town.anchor))
	# 留出情报就位和收回的时间，港口到海图的实际镜头速度保持一致。
	motion.follow_track(_paint_harbor, HarborReveal.DURATION * (HarborReveal.ATLAS_REST / HARBOR_CHART_SETTLE))

## [param amount] 先接稳海图，再在固定画幅内就位；退场沿同一行程倒放。
func _paint_harbor(amount: float) -> void:
	var at_rest := amount >= HARBOR_CHART_SETTLE # 投影和原生海图只在这个位置交换。
	var travel := HarborReveal.ATLAS_REST * minf(amount / HARBOR_CHART_SETTLE, 1.0) # 情报出现时镜头留在原位。
	_harbor.seek(travel)
	_sheet.visible = at_rest
	var arrival := clampf(inverse_lerp(HARBOR_CHART_SETTLE, 1.0, amount), 0.0, 1.0) # 就位阶段的独立进度。
	canvas.set_harbor_arrival(at_rest, arrival)
	_sync_background_coverage()

## 简化画质在 [param amount] 到达终点时提交准备好的画面。
func _set_static_harbor(amount: float) -> void:
	$MotionRoot.visible = amount >= 1.0

## 返回是否由港口水纹负责开合表现。
func uses_harbor_motion() -> bool:
	return is_instance_valid(_harbor)

## 导航取消、换档或退出时在同一帧复位港口。
func reset_harbor_view() -> void:
	if is_instance_valid(_harbor):
		_harbor.restore_source()

## 关闭期间也允许退场，但只有结束开场才恢复正常输入。
func _on_opened() -> void:
	_sync_background_coverage()
	set_navigation_pending(_routing)

## 宿主用真实开场状态拒绝过渡中出现的导航意图。
func is_presented() -> bool:
	return motion.phase == motion.Phase.OPEN

## 返回界面是否处于既有开场/退场动效中。
func is_animating() -> bool:
	return _assembling or motion.is_animating()

## [param pending] 锁定鼠标与确认动作。失败保留所选目的地与航线。
func set_navigation_pending(pending: bool) -> void:
	_routing = pending
	$InputShield.visible = pending or is_animating()
	if not pending:
		canvas.reset_departure()
	if not pending and is_presented() and not $EntryError.visible:
		var focus: Control = canvas.back # 禁用地标不会接收焦点。
		if can_select(_selected_id):
			focus = canvas.chart.pins[_selected_id]
		focus.grab_focus()

## 返回 [param destination_id] 的启程前导秒数，供宿主与同一个遮幕衔接。
func departure_lead_seconds(destination_id: String) -> float:
	return canvas.departure_lead_seconds(destination_id)

## 在宿主成功提交切场后为 [param destination_id] 播放海图启程。
func play_departure(destination_id: String) -> void:
	canvas.play_departure(destination_id)

## [param destination_id] 只有当前确实显示且被权威目录许可时可确认。
func can_select(destination_id: String) -> bool:
	return Catalog.can_enter(_destinations.get(destination_id, {}))

## [param destination_id] 更新航线与固定情报栏；没有存档或切场副作用。
func _select_destination(destination_id: String) -> void:
	if _routing or not is_presented() or $EntryError.visible or not can_select(destination_id):
		return
	if destination_id != _selected_id:
		_selected_id = destination_id
		_show_destination(true)

## 提交经过校验的正式导航意图，失败时由宿主恢复。
func _confirm_destination() -> void:
	if _routing or not is_presented() or $EntryError.visible or not can_select(_selected_id):
		return
	set_navigation_pending(true)
	destination_selected.emit(_selected_id)

## 将 [param message] 显示给玩家；错误关闭后可以重试原选项。
func show_entry_error(message: String) -> void:
	set_navigation_pending(false)
	$EntryError.dialog_text = message
	$EntryError.popup_centered(Vector2i(620, 160))

## [param message] 用于没有提供细节的正式入口失败。
func recover_navigation_error(message: String) -> void:
	if $EntryError.visible:
		set_navigation_pending(false)
	else:
		show_entry_error(message)

## 按当前选中项生成航线和资料；[param animate] 控制从实际画面衔接。
func _show_destination(animate: bool) -> void:
	var destination: Dictionary = _destinations[_selected_id] # 名称和描述始终来自展示目录。
	var origin: Dictionary = _destinations.get(current_destination_id, {}) # 未从已知场景打开时不伪造当前位置。
	var current: bool = _selected_id == current_destination_id # 当前场景由宿主关闭选择器。
	var ladder: bool = _selected_id == Catalog.LADDER # 挑战入口在图上标出玩法性质。
	var caption := "前往 " + str(destination.name) # 正式入口按钮显示实际目的地。
	if current:
		caption = "返回当前地点"
	elif ladder:
		caption = "进入天梯"
	var detail := { # 文案、确认目标和画面使用同一个正式目的地。
		"title": destination.name,
		"description": destination.description,
		"badge": "当前位置" if current else ("挑战" if ladder else "目的地"),
		"origin": str(origin.get("name", "")),
		"arrival": "" if current else str(destination.name),
		"poster": _poster_for(destination),
		"action": caption,
	}
	canvas.show_destination(_selected_id, detail, _course(origin, destination), animate)
	canvas.action.disabled = not can_select(_selected_id)

## 返回 [param destination] 的展示图。海图裁切复用原纹理，本次打开内不重复创建。
func _poster_for(destination: Dictionary) -> Texture2D:
	var id: String = destination.id # 与本次打开的海图图层标识一致。
	if _posters.has(id):
		return _posters[id]
	var poster: Texture2D # 已准备好的正式缩略或海图局部视图。
	if destination.has("poster"):
		poster = load(Catalog.ROOT + str(destination.poster)) as Texture2D
	else:
		var photo := AtlasTexture.new() # 只保存现有贴图的 UV 裁切。
		photo.atlas = load(Catalog.ROOT + str(layout.chart)) as Texture2D
		var crop: Array = destination.poster_crop # 归一化裁切区域。
		var pixels: Vector2 = photo.atlas.get_size() # 原始海图像素尺寸。
		photo.region = Rect2(Vector2(crop[0], crop[1]) * pixels, Vector2(crop[2], crop[3]) * pixels)
		photo.filter_clip = true
		poster = photo
	_posters[id] = poster
	return poster

## 返回 [param origin] 到 [param target] 的归一化航线。港口正反向使用同一手工曲线。
func _course(origin: Dictionary, target: Dictionary) -> PackedVector2Array:
	var result := PackedVector2Array() # 没有导航意图时不显示航线。
	if origin.is_empty() or origin.id == target.id:
		return result
	if origin.id == "town" or target.id == "town":
		var course: Array = target.get("course", []) if origin.id == "town" else origin.get("course", []) # 港口为起点时正向。
		for point: Array in course: # 点序来自批准预览的实际海岸路线。
			result.append(_point(point))
		if target.id == "town":
			result.reverse()
		return result
	var start: Vector2 = _point(origin.anchor) # 其它场景根据实际当前位置连接目的地。
	var finish: Vector2 = _point(target.anchor) # 航线在两点之间沿海面平缓转折。
	var normal: Vector2 = (finish - start).orthogonal().normalized() # 中间弯曲的法线。
	return PackedVector2Array([start, start.lerp(finish, 0.52) + normal * 0.065, finish])

## 将配置合法的二元 [param values] 转成海图归一化坐标。
func _point(values: Array) -> Vector2:
	return Vector2(float(values[0]), float(values[1]))

## 环化当前模态的所有可用操作，方向键和手柄不会落到底层场景。
func _link_focus() -> void:
	for index: int in _focusable.size(): # 按地图目录、确认、关闭的顺序导航。
		var node: Control = _focusable[index] # 当前对外可用的控件。
		var previous: NodePath = node.get_path_to(_focusable[posmod(index - 1, _focusable.size())]) # 上一控件。
		var following: NodePath = node.get_path_to(_focusable[(index + 1) % _focusable.size()]) # 下一控件。
		node.focus_previous = previous
		node.focus_next = following
		node.focus_neighbor_left = previous
		node.focus_neighbor_top = previous
		node.focus_neighbor_right = following
		node.focus_neighbor_bottom = following

## 在可用逻辑视口内按设计比例缩放。
func _fit_canvas() -> void:
	canvas.fit_in(size)
	if Global.mobile.enabled and is_instance_valid(_sheet):
		_sheet.size = size # 先铺完整底色，航行动画交接后不再漏出原船和视口背景。
	if is_instance_valid(_harbor):
		_harbor.fit_view()
	_sync_background_coverage()

## 只有不透明画布铺满时才报告覆盖。宽高比留边仍显示实时背景。
func _sync_background_coverage() -> void:
	var gap: Vector2 = size - canvas.size * canvas.scale # 比较逻辑视口，容许整数窗口尺寸带来的亚像素误差。
	var obscured := is_presented() or (is_instance_valid(_harbor) and _harbor.covers_harbor()) # 只有完全离岸才能暂停实景。
	var covered := obscured and gap.x <= 1.0 and gap.y <= 1.0 # 宽高比留边仍保留实际背景。
	if covered == _covers_background:
		return
	_covers_background = covered
	background_coverage_changed.emit(covered)

## 宿主确认目标就在当前场景，解除导航等待并走同一个退场动效。
func close_current_destination() -> void:
	_routing = false
	_close()

## ESC 与关闭按钮共用的退场路线。
func _close() -> void:
	if not _routing:
		if _assembling:
			close_requested.emit()
			return
		get_viewport().gui_release_focus()
		$InputShield.show()
		motion.play_close()
		_sync_background_coverage()

## [param event] 在开关及提交阶段屏蔽确认；ESC 可反向中断开场。
func _input(event: InputEvent) -> void:
	if not is_animating() and not _routing:
		return
	get_viewport().set_input_as_handled()
	if not _routing and event.is_action_pressed("ui_cancel"):
		_close()

## [param event] 是按钮和错误窗口未消费的取消输入。
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
