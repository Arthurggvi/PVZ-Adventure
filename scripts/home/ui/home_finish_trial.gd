## 家具百货的客厅试铺。只读档案快照，墙纸和地板在独立预览里即时搭配。
extends Panel

## 独立客厅已完成第一帧，可以从货架切换过来。
signal prepared
## 本次客厅准备失败，货架继续显示。
signal failed
## 玩家请求结束试铺，外层负责淡出并还原货架。
signal dismissed

## 沿用市场的按钮、字体和暖边样式。
const Style = preload("res://scripts/adventure/shop/shop_skin.gd")
## 沿用桌面原生异步及移动端分帧的共享资源批次。
const ResourceBatch = preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 独立三维客厅的视图，只由打开的试铺实例持有。
const TrialView = preload("res://scripts/home/ui/home_finish_trial_view.gd")
## 正式家园和试铺共同使用的房间舞台。
const STAGE_PATH := "res://scenes/home/home_room_stage.tscn"
## 店铺内的主画面位置与尺寸，使用货架逻辑像素。
const STAGE_RECT := Rect2(20, 72, 608, 382)
## 资源准备与渲染首帧共用的上限，单位毫秒。
const PREPARE_TIMEOUT_MSEC := 12_000
## 两类饰面及键盘的阅读顺序。
const CATEGORIES := ["wall", "floor"]

## 保存的客厅饰面，选择「当前」时恢复该类的实际样式。
var _originals: Dictionary = {}
## 独立复制的客厅已摆家具记录，其他房间无需加载。
var _records: Array = []
## 试铺开启时可见盆栽的外观阶段，使用同一次共享时钟读数。
var _crops: Dictionary = {}
## 保存的灯具开关与正式客厅一致。
var _dark_lamps: Dictionary = {}
## 原客厅已开放阁楼时才装配可见的楼梯。
var _attic := false
## 预览中各类使用的商品，空串表示该类沿用当前客厅。
var _selection := {"wall": "", "floor": ""}
## 各类独立的试铺选项，以稳定饰面身份索引。
var _choices := {"wall": {}, "floor": {}}
## 当前项的颜色使用保存的实际饰面。
var _current_swatches: Dictionary[String, StyleBoxFlat] = {}
## Tab 从关闭键到墙纸，再到地板，并在边界循环。
var _focus_ring: Array[Button] = []
## 市场标准关闭按钮也是初次进入试铺的焦点。
var _close: HomeCloseButton
## 资源引用保留到试铺结束，以便切换饰面时命中缓存。
var _batch: ResourceBatch
## 画面只在资源准备成功后装配。
var _view: TrialView
## 准备操作的单调时钟截止点。
var _deadline_msec := 0
## 每个面板实例只接受一次准备请求。
var _started := false
## 只有真正得到客厅首帧后才允许进场。
var _has_frame := false
## 外层进场后开启，退出冻结时立即关闭。
var _interactive := false
## 取消、退出或失败后禁止发布迟到的资源或首帧。
var _stopped := false

## 在原货架位置搭建试铺控制区，准备与淡入时保留选中态但关闭交互。
func _ready() -> void:
	name = &"HomeFinishTrial"
	mouse_filter = MOUSE_FILTER_STOP
	set_process(false)
	_build_shell()
	_refresh_choices()
	_set_controls(false)

## 读取 [param snapshot] 中客厅饰面、布置和楼梯资格。只试用传入 [param category] 的 [param style]。
## 必须在入树后调用。准备成功或失败分别发出对应信号，不修改存档。
func start(snapshot: Dictionary, category: String, style: String) -> void:
	if _started or _stopped or not is_node_ready():
		return
	_started = true
	var styles: Dictionary = HomeDecorCatalog.FINISHES.get(category, {}) # 试铺入口只来自正式替换商品。
	if style == HomeDecorCatalog.DEFAULT_FINISH or not styles.has(style):
		_fail_preparation()
		return
	_selection[category] = style
	_originals = snapshot.get("finishes", {}).get(String(HomeStarterLayout.LIVING_ID), {}).duplicate(true)
	_dark_lamps = snapshot.get("dark_lamps", {}).duplicate()
	_attic = "attic" in snapshot.get("unlocked", [])
	var paths := PackedStringArray([STAGE_PATH, HomeStarterWorld.INITIAL_ATLAS,
		HomeFinishPalette.ATLAS_PATH, HomeFinishPalette.OAK_PATH]) # 预备客厅关墙和两种米制材质。
	if _attic:
		paths.append_array(HomeStarterWorld.module_paths(["attic"]))
	var plots: Dictionary = snapshot.get("plots", {}) # 只准备客厅内有对应花盆的作物。
	var now := GameTimeService.hot_unix_seconds() if not plots.is_empty() else -1 # 预览无需提交冷时钟锚或持续读秒。
	for record: Dictionary in snapshot.get("furniture", []): # 只装配客厅，保留原来的身份与承载关系。
		if record.room != String(HomeStarterLayout.LIVING_ID):
			continue
		_records.append(record.duplicate(true))
		paths.append(HomeFurnitureSet.resource_path(StringName(record.asset)))
		if plots.has(record.id):
			var plot: Dictionary = plots[record.id] # 档案校验已确认记录属于真实花盆。
			var stage := HomePlantingRules.stage(plot, now) # 取试铺开启时的观赏阶段。
			_crops[record.id] = {"plant": plot.plant, "quality": plot.quality, "stage": stage}
			paths.append(HomeCropVisual.FORMS_PATH)
			if stage == HomePlantingRules.Stage.MATURE and int(plot.plant) != HomeCropVisual.MARIGOLD:
				var portrait := HomeCropVisual.CARD_PATH % int(plot.plant) # 缺图时沿用花盆现有的叶片回退。
				if ResourceLoader.exists(portrait):
					paths.append(portrait)
	paths.append_array(HomeStarterWorld.structure_paths(_records))
	for kind: String in CATEGORIES: # 「当前」色片反映原来实际铺设的材质。
		var options: Dictionary = HomeDecorCatalog.FINISHES[kind] # 各自的原有样式作为无存档时的缺省值。
		var current := String(_originals.get(kind, HomeDecorCatalog.DEFAULT_FINISH)) # 空类别没有保存替换项。
		var swatch: Color = options.get(current, options[HomeDecorCatalog.DEFAULT_FINISH]).swatch # 目录共享的色片。
		_current_swatches[kind].bg_color = swatch
		_current_swatches[kind].border_color = swatch.darkened(.24)
	_refresh_choices()
	_deadline_msec = Time.get_ticks_msec() + PREPARE_TIMEOUT_MSEC
	_batch = ResourceBatch.new()
	if _batch.start(paths, PREPARE_TIMEOUT_MSEC) != OK:
		_fail_preparation()
		return
	set_process(true)

## 外层淡入之后开启模型旋转、缩放及选项，焦点从关闭键开始。
func activate() -> void:
	if not _has_frame or _stopped or _interactive:
		return
	_interactive = true
	_set_controls(true)
	_view.set_interactive(true)
	_close.grab_focus()

## 撤销未交付的试铺；对已显示的客厅只冻结画面，由外层负责淡出与释放面板。
func stop() -> void:
	if _stopped:
		return
	_stopped = true
	_interactive = false
	set_process(false)
	_set_controls(false)
	if is_instance_valid(_view):
		_view.stop()
	_abandon_batch()

## [param _delta] 为渲染帧间隔。只在准备资源或等待首帧时推进状态。
func _process(_delta: float) -> void:
	if Time.get_ticks_msec() >= _deadline_msec:
		_fail_preparation()
		return
	if is_instance_valid(_view):
		return
	match _batch.poll():
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		ResourceLoader.THREAD_LOAD_LOADED:
			_mount_view()
		_:
			_fail_preparation()

## 读取批次持有的正式舞台，并等待独立三维画面真正可见。
func _mount_view() -> void:
	var stage := _batch.get_resource(STAGE_PATH) as PackedScene # 资源到齐后才构造场景实例。
	if stage == null:
		_fail_preparation()
		return
	_view = TrialView.new()
	_view.name = &"TrialView"
	_view.position = _stage_rect().position
	_view.size = _stage_rect().size
	_view.frame_ready.connect(_on_frame_ready, CONNECT_ONE_SHOT)
	add_child(_view)
	_view.mount(stage, _originals, _records, _attic, _selection, _crops, _dark_lamps)

## 首帧交给外层开场。关闭或准备失败后丢弃迟到信号。
func _on_frame_ready() -> void:
	if _stopped:
		return
	if Time.get_ticks_msec() >= _deadline_msec:
		_fail_preparation()
		return
	_has_frame = true
	set_process(false)
	prepared.emit()

## 取消失败批次并通知外层保留原货架。
func _fail_preparation() -> void:
	stop()
	failed.emit()

## 释放本面板的准备引用，不等待仍由共享后台收尾的请求。
func _abandon_batch() -> void:
	if _batch != null:
		_batch.abandon()
		_batch = null

## 即使外层直接释放，资源请求也随试铺生命周期撤销。
func _exit_tree() -> void:
	_abandon_batch()

## 装配市场风格的标题、舞台外框与分类选项。
func _build_shell() -> void:
	var frame := Style.box(Color("203b36"), Color("ad8c60"), 22) # 和原货架保持一致的暖色外框。
	frame.set_border_width_all(2)
	frame.shadow_size = 18
	frame.shadow_offset = Vector2(0, 9)
	add_theme_stylebox_override("panel", frame)
	var title := Style.label(self, Global.localization.revision_text("ui.home.home_finish_trial._build_shell", "客厅试铺"), Rect2(21, 10, 288, 40), 31, Color("fff1d3")) # 分量与货架店名一致。
	title.add_theme_font_override("font", Style.FONT)
	var gesture := "拖动旋转 · 双指缩放" if Global.mobile.touch else "拖动旋转 · 滚轮或双指缩放" # 手机手势提示不显示鼠标滚轮。
	Style.label(self, Global.localization.revision_text("ui.home.home_finish_trial._build_shell", gesture), Rect2(23, 43 if Global.mobile.enabled else 49, 430, 19), Global.mobile.font_size(15, 18, 20), Color("c7d3bf"))
	_close = HomeCloseButton.new()
	_close.name = &"TrialClose"
	_close.tooltip_text = Global.localization.revision_text("ui.home.home_finish_trial._build_shell", "关闭客厅试铺")
	for color_key: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color"]: # 原生叉号沿用商店暖白墨色。
		_close.add_theme_color_override(color_key, Style.CREAM)
	_close.add_theme_stylebox_override("normal", Style.box(Color("2a4942"), Color("698276"), 10))
	_close.add_theme_stylebox_override("hover", Style.box(Color("456055"), Color("c6a47a"), 10))
	_close.add_theme_stylebox_override("pressed", Style.box(Color("182e2a"), Style.GOLD, 10))
	_close.add_theme_stylebox_override("focus", Style.box(Color.TRANSPARENT, Style.GOLD, 10))
	add_child(_close)
	_close.position = Vector2(578, 12) if Global.mobile.enabled else Vector2(584, 21)
	_close.size = Vector2(42, 42)
	_close.pressed.connect(_request_dismiss)
	_focus_ring.append(_close)
	Style.panel(self, _stage_rect().grow(2.0), Color("142b26"), Color("708779"), 5)
	var tray := Style.panel(self, Rect2(20, 440, 608, 122) if Global.mobile.enabled else Rect2(20, 464, 608, 92), Color("192f2a"), Color("5b7361"), 13) # 两行在舞台下并排对齐。
	for row: int in CATEGORIES.size(): # 墙纸在上，地板在下。
		var kind: String = CATEGORIES[row] # 和饰面持久键一致。
		_build_row(tray, kind, 7.0 + row * 56.0 if Global.mobile.enabled else 6.0 + row * 42.0)
	for index: int in _focus_ring.size(): # 首尾相连，Tab 与 Shift+Tab 都不回到底层货架。
		var button := _focus_ring[index] # 全部按钮都已入树，使用相对路径。
		button.focus_next = button.get_path_to(_focus_ring[(index + 1) % _focus_ring.size()])
		button.focus_previous = button.get_path_to(_focus_ring[posmod(index - 1, _focus_ring.size())])

## 在 [param tray] 的高度 [param y] 展示 [param category] 的当前项和两种目录商品。
func _build_row(tray: Panel, category: String, y: float) -> void:
	var caption: String = HomeDisplayText.category_name(StringName(category)) # 沿用市场分类名。
	var height := 52 if Global.mobile.enabled else 36 # 底部两排饰面与色片垂直居中。
	Style.label(tray, caption, Rect2(14, y, 59, height), Global.mobile.font_size(17, 19, 23), Color("c7d3bf"))
	var catalog: Dictionary = HomeDecorCatalog.FINISHES[category] # 原有项占当前席位，每款可替换商品按目录顺序显示。
	var index := 0 # 首格为「当前」，其后是两个试铺选项。
	for id: String in catalog: # 按目录的稳定顺序读出样式身份。
		var info: Dictionary = catalog[id] # 仅取目录中文名称与色片，未触发价格或购买逻辑。
		var current := id == HomeDecorCatalog.DEFAULT_FINISH # 「当前」可以是已铺的目录材质。
		var key := "" if current else id # 空键交给舞台恢复存档的该类饰面。
		var text := Global.localization.revision_text("ui.home.home_finish_trial._build_row", "当前") if current else HomeDisplayText.finish_name(category, id) # 当前项描述保持独立于商品名。
		var button := Style.button(tray, text, Rect2(77 + index * 174, y, 165, height), _choose.bind(category, key)) # 两类的点击区保持对齐。
		button.name = "Trial_%s_%s" % [category, "current" if current else id]
		button.accessibility_name = "%s，%s" % [caption, text]
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", Global.mobile.font_size(16, 18, 21))
		if Global.mobile.enabled:
			button.add_theme_font_override("font", Style.FONT)
		button.add_theme_color_override("font_pressed_color", Color("283a31"))
		button.add_theme_color_override("font_hover_pressed_color", Color("283a31"))
		button.add_theme_stylebox_override("pressed", Style.box(Color("e1c38c"), Color("f5d6a1"), 8))
		button.add_theme_stylebox_override("hover_pressed", Style.box(Color("edd09c"), Color("ffe2af"), 8))
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]: # 保留色片和品名之间的固定间距。
			var box := button.get_theme_stylebox(state) as StyleBoxFlat # 每个按钮状态都有独立样式。
			box.content_margin_left = 41.0
			box.shadow_size = 0
		var ink: Color = info.swatch # 当前项的实际颜色在读入客厅快照后更新。
		var sample := Style.panel(button, Rect2(11, (height - 18) * .5, 21, 18), ink, ink.darkened(.24), 4) # 同一目录的清晰小色片。
		var swatch := sample.get_theme_stylebox("panel") as StyleBoxFlat # 小色片只保留清晰边缘。
		swatch.shadow_size = 0
		if current:
			_current_swatches[category] = swatch
		_choices[category][key] = button
		_focus_ring.append(button)
		index += 1

## 更新 [param category] 为 [param id]，另一类保持原选项。空串恢复当前项。
func _choose(category: String, id: String) -> void:
	if not _interactive:
		return
	var changed: bool = _selection[category] != id # 再按当前选中项时只复原原生按钮的选中态。
	_selection[category] = id
	_refresh_choices()
	if changed:
		SoundManager.play_other_SFX(&"tap")
		_view.show_finishes(_selection)

## 每一类始终保留一个明确的选中状态。
func _refresh_choices() -> void:
	for category: String in CATEGORIES: # 同时保留墙纸与地板的选中效果。
		var row: Dictionary = _choices[category] # 各类各自维护按钮状态。
		for id: String in row: # 只修改按钮表现，不引发新的选择信号。
			var button: Button = row[id] # 原生选中态同时服务图形和辅助功能。
			button.set_pressed_no_signal(id == _selection[category])

## [param enabled] 为外层淡入后的可交互状态。面板始终挡住底层点击。
func _set_controls(enabled: bool) -> void:
	for button: Button in _focus_ring: # 禁止鼠标与键盘进入过渡期间的控件，保留当前颜色。
		if not enabled and button.has_focus():
			button.release_focus()
		button.mouse_filter = MOUSE_FILTER_STOP if enabled else MOUSE_FILTER_IGNORE
		button.focus_mode = FOCUS_ALL if enabled else FOCUS_NONE

## 关闭只向外层请求退场，由外层接回原订单。
func _request_dismiss() -> void:
	if _interactive:
		dismissed.emit()

## 手机的两行样式按钮增高；相框与 3D 预览使用相同边界，触控位置跟随舞台。
func _stage_rect() -> Rect2:
	return Rect2(20, 74, 608, 356) if Global.mobile.enabled else STAGE_RECT
