## 家园工作台侧栏。一个面板跟随当前选中的实物，用统一时钟显示生产和领取状态。
extends Control

## 右侧实际占位，供家园相机和底栏避让。
signal inset_changed(width: float)

## 工作台配方、工时和可用物品。
const Rules = preload("res://scripts/home/persistence/home_workshop.gd")
## 和种植卡片共用的家园样式。
const SideStyle = preload("res://scripts/home/ui/home_panel_skin.gd")
## 从背包投影的材料列表，与实验台的整组选择共用。
const Materials = preload("res://scripts/home/ui/home_workshop_materials.gd")
## 事务失败后明确显示原因，未保存时不播放取得回执。
const ERRORS := {
	&"unavailable": "家园档案暂不可用",
	&"clock": "时间暂不可确认，请稍后重试",
	&"busy": "这台设备已有一批在制作",
	&"materials": "库存已变化，请重新选料",
	&"not_ready": "这批还没有完成",
	&"stock": "背包数量已达上限，成品已保留",
	&"save": "保存失败，物品未变动，请重试",
}

## 只对当前家园档案投料和领取。
var _repository: HomeRepository
## 只在当前房间的实物上标记可领取状态。
var _world: HomeStarterWorld
## 选中摆件的持久身份。空串表示侧栏已关闭。
var _id := ""
## 当前摆件的种类，切换同型号设备也重新读取独立批次。
var _asset := &""
## 本次提交后的订单快照，不在倒计时期间轮询或写入主档。
var _orders := {}
## 已到时的设备上方提示，跟随家具位移和遮挡。
var _badges: Dictionary[String, Label3D] = {}
## 编辑和换房时临时隐藏成品提示。
var _suspended := false
## 无制作记录时停用；倒计时不受引擎时间缩放影响。
var _clock: Timer
## 实际占用输入和布局的侧栏外壳。
var _card: PanelContainer
## 使用正式家具名的标题。
var _title: Label
## 待产出物品的背包图标，未揭晓时展示全部可能等级。
var _icons: HBoxContainer
## 当前配方的产出预览。
var _product: Label
## 显示投料进度、S 级效果或倒计时，避免重复显示按钮已有的文字。
var _meter: Label
## 同一进度条用于已选数量和制作工时。
var _bar: ProgressBar
## 不随长列表滚动的批量选择操作。
var _quick: HBoxContainer
## 自动优先取用大库存的材料。
var _fill: Button
## 清空尚未提交的自选配比。
var _clear: Button
## 只有库存列表随内容长短滚动。
var _scroll: ScrollContainer
## 本次选料记录，提交前没有背包副作用。
var _materials: Materials
## 操作提示和领取回执。
var _notice: Label
## 唯一会发起交易的按钮。
var _primary: Button
## 面板开合时的过渡比例。
var _reveal := 0.0
## 切换操作会接续现有的面板滑动。
var _slide: Tween
## 上一次已展示的产物标识，防止每秒重新申请贴图。
var _preview := ""

## 将 [param repository] 和 [param world] 绑定到已进入场景的面板。
func configure(repository: HomeRepository, world: HomeStarterWorld) -> void:
	_repository = repository
	_world = world
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_clock = Timer.new()
	_clock.ignore_time_scale = true
	_clock.wait_time = 1.0
	_clock.timeout.connect(refresh_clock)
	add_child(_clock)
	if _repository != null:
		_repository.watch(_read_orders)
		_read_orders()

## 点击 [param piece] 后按稳定身份打开，非制作家具会自动关闭。
func inspect(piece: HomeInteractable) -> void:
	if _repository == null or not _repository.is_current() or not _world.furnishings.contains(piece) \
			or not Rules.is_station(piece.definition.asset_id):
		dismiss()
		refresh_clock()
		return
	if _card == null:
		_build()
	var opening := not is_open() # 重复点击同一台机器不丢已选数量。
	var next := String(piece.object_id) # 同型号不同实例也会切换当前选择。
	if next != _id:
		_id = next
		_asset = piece.definition.asset_id
		_title.text = HomeDisplayText.asset_name(_asset)
		_orders = _repository.view().get("work_orders", {})
		_present()
	if opening:
		_card.show()
		_slide_to(1.0)
	refresh_clock()

## 关闭当前选择，不中断或重算已经提交的批次。
func dismiss() -> void:
	if not is_open():
		return
	_id = ""
	_slide_to(0.0)

## 是否仍有实际的工作台选择。
func is_open() -> bool:
	return not _id.is_empty()

## 卡片动画期间也按实际位置阻止 [param screen] 穿透到家园手势。
func covers(screen: Vector2) -> bool:
	return is_instance_valid(_card) and _card.visible and _card.get_global_rect().has_point(screen)

## [param suspended] 为真时进入编辑或切换房间，清除可能浮在旧家具上的提示。
func suspend(suspended: bool) -> void:
	_suspended = suspended
	if suspended:
		dismiss()
	refresh_clock()

## 只在档案提交后更换任务快照，其他家具变化不打断当前配料。
func _read_orders() -> void:
	var previous: Dictionary = _orders.get(_id, {}) # 用于识别当前机器是否发生变化。
	_orders = _repository.view().get("work_orders", {})
	if is_open() and previous != _orders.get(_id, {}):
		_present()
	refresh_clock()

## 按统一时钟更新真实到期状态，重获焦点时也会立刻同步。
func refresh_clock() -> void:
	var now := GameTimeService.hot_unix_seconds() if not _orders.is_empty() else -1 # 空闲房间无需读取制作时钟。
	var running := false # 全部完成后也停止轮询。
	var ready := {} # 当前房间中尚未领取的设备。
	for key: String in _orders: # 不为没有批次的家具申请额外三维节点。
		var job: Dictionary = _orders[key] # 开工时已决定的唯一产出。
		var left := Rules.remaining(job, now) # 时间不可读时不得提前领取。
		running = running or left != 0
		if key == _id:
			_update_timer(job, left)
		if left != 0 or _suspended or _world.travelling:
			continue
		var piece := _world.furnishings.placed_piece(key) # 只显示已经装配的可见家具。
		if is_instance_valid(piece) and _world.room_in_view(piece.room_id):
			ready[key] = true
			if not is_instance_valid(_badges.get(key)):
				_add_badge(key, piece)
	for key: String in _badges.keys(): # 离开房间或成功交付时立刻撤掉对应提示。
		if not ready.has(key):
			var badge := _badges[key] # 家具若已释放，其子节点也可能已被清除。
			if is_instance_valid(badge):
				badge.hide()
				badge.queue_free()
			_badges.erase(key)
	if running and _clock.is_stopped():
		_clock.start()
	elif not running:
		_clock.stop()

## 把到期文字绑定到 [param key] 对应的 [param piece]，保留场景深度遮挡。
func _add_badge(key: String, piece: HomeInteractable) -> void:
	var badge := Label3D.new() # 仅用实物上的短标签，避免额外屏幕侧栏。
	badge.text = HomeDisplayText.caption("workshop.ready", "可领取")
	badge.position.y = piece.definition.hit_size.y + .10
	badge.font = get_theme_default_font()
	badge.font_size = 32
	badge.outline_size = 10
	badge.pixel_size = .0017
	badge.fixed_size = true
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.modulate = SideStyle.AMBER
	badge.outline_modulate = Color("16362a")
	piece.add_child(badge)
	_badges[key] = badge

## 进入空闲选料或已投料状态。切换设备或成功领取后才重建库存行。
func _present() -> void:
	var idle := not _orders.has(_id) # 制作和待领取期间隐藏所有投料操作。
	_scroll.visible = idle
	_quick.visible = idle and _asset != Rules.BENCH
	_preview = ""
	_feedback("")
	if idle:
		_materials.populate(_asset, _repository.workshop_items(_asset))
		_scroll.scroll_vertical = 0
		_selection_changed()
	else:
		_materials.populate(_asset, {})
		var job: Dictionary = _orders[_id] # 制作中只显示动态倒计时。
		_update_timer(job, Rules.remaining(job, GameTimeService.hot_unix_seconds()))
	_layout()

## 根据当前选择更新用量、预期产出和开始按钮，不自动提交任何配方。
func _selection_changed() -> void:
	var merge := _asset == Rules.BENCH # 实验台只选择整份。
	var goal := Rules.MERGE_COUNT if merge else Rules.MATERIAL_COUNT # 当前设备每批用量。
	var total := _materials.total # 面板内尚未消费的总数。
	var next := Rules.upgrade(_materials.inputs.keys()[0]) if merge and total > 0 else "" # 选中时才能预告升级产出。
	_show_output(next)
	_meter.text = "" if merge else HomeDisplayText.caption("workshop.selected", "材料  %d / %d") % [total, goal]
	if next == ItemRegistry.S_FERTILIZER:
		_meter.text = HomeDisplayText.caption("workshop.double", "升星成功率 ×2")
	elif next == ItemRegistry.S_GROWTH_AGENT:
		_meter.text = HomeDisplayText.caption("workshop.guarantee", "5 星 → 6 星必成")
	_meter.visible = not _meter.text.is_empty()
	_bar.visible = not merge
	_bar.value = float(total) / goal
	_clear.disabled = total == 0
	_fill.disabled = total >= _materials.capacity
	_primary.disabled = total != goal
	@warning_ignore("integer_division")
	_primary.text = HomeDisplayText.caption("workshop.start", "制作  ·  %d 小时") % (Rules.duration_for(next) / 3600)
	if merge and next.is_empty():
		_primary.text = HomeDisplayText.caption("workshop.awaiting", "选择配方")
	if not merge and _materials.capacity < goal:
		_feedback(HomeDisplayText.caption("workshop.short", "还差 %d 份材料") % (goal - _materials.capacity), true)
	else:
		_feedback("")

## 显示目标 [param output]。随机机器完成前只展示三个可能的背包道具，实验台可预知结果。
func _show_output(output: String) -> void:
	var key := String(_asset) + ":" + output # 同一状态不重建图标。
	if _preview == key:
		return
	_preview = key
	for old: Node in _icons.get_children(): # 不保留上一台机器的产物。
		_icons.remove_child(old)
		old.queue_free()
	if not output.is_empty():
		_icons.add_child(Materials.icon(output, 48))
		_product.text = Materials.item_name(output)
	elif _asset == Rules.BENCH:
		_product.text = HomeDisplayText.caption("workshop.choose", "同级 3 合 1")
	else:
		for item: String in Rules.series(_asset).slice(0, Rules.RANDOM_TIERS): # 机器只生产前三档。
			_icons.add_child(Materials.icon(item, 36))
		_product.text = HomeDisplayText.caption("workshop.random_f", "随机 1～3 星化肥") if _asset == Rules.MIXER else HomeDisplayText.caption("workshop.random_g", "随机 1～3 星生长剂")

## 用 [param job] 的开工记录和剩余秒数 [param left] 刷新进度，不使用引擎累加时间。
@warning_ignore("integer_division")
func _update_timer(job: Dictionary, left: int) -> void:
	var done := left == 0 # 时钟无效时继续锁定。
	_show_output(job.output if done or _asset == Rules.BENCH else "")
	_primary.disabled = not done
	_primary.text = HomeDisplayText.caption("workshop.claim", "领取") if done else HomeDisplayText.caption("workshop.running", "制作中")
	_bar.value = 1.0 - float(left) / Rules.duration_for(job.output) if left >= 0 else 0.0
	_bar.visible = not done
	_meter.visible = not done
	if left < 0:
		_meter.text = HomeDisplayText.caption("workshop.sync", "等待时钟同步")
	else:
		_meter.text = HomeDisplayText.caption("workshop.left", "%02d:%02d:%02d") % [left / 3600, left / 60 % 60, left % 60]

## 提交一次开工或领取。成功才替换面板状态，领取后明确告知所得，拒绝时不吞材料。
func _submit() -> void:
	if _primary.disabled or not is_open() or _suspended or _world.travelling:
		return
	var claim := _orders.has(_id) # 捕获点击时的语义，不能在到期瞬间把开工变为领取。
	var output: String = _orders[_id].output if claim else "" # 只展示已保存的产物。
	_primary.disabled = true
	var error := _repository.claim_work(_id) if claim else _repository.start_work(_id, _materials.inputs) # 仓库再次校验现场。
	if error.is_empty() or error in [&"materials", &"busy", &"not_ready"]:
		_orders = _repository.view().get("work_orders", {})
		_present()
		refresh_clock()
	else:
		_primary.disabled = false
	if not error.is_empty():
		_feedback(HomeDisplayText.caption("workshop.error." + String(error), ERRORS.get(error, "操作未完成，请重试")), true)
		return
	var piece := _world.furnishings.placed_piece(_id) # 成交后以实物运动确认反馈。
	if is_instance_valid(piece):
		piece.play_motion(true)
	SoundManager.play_other_SFX(&"coin" if claim else &"tap")
	if claim:
		_feedback(HomeDisplayText.caption("workshop.receipt", "获得 %s ×1") % Materials.item_name(output))

## 显示 [param message]；[param warning] 时使用高对比错误色。
func _feedback(message: String, warning := false) -> void:
	_notice.text = message
	_notice.visible = not message.is_empty()
	_notice.add_theme_color_override("font_color", SideStyle.ALERT if warning else SideStyle.MINT)

## [param target] 为零时收起，为一时展开。切换家具时从当前位置继续。
func _slide_to(target: float) -> void:
	if is_instance_valid(_slide):
		_slide.kill()
	_slide = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide.tween_method(_set_reveal, _reveal, target, .21)
	if target == 0.0:
		_slide.tween_callback(_card.hide)

## 让镜头、点击范围和透明度一起跟随 [param value]。
func _set_reveal(value: float) -> void:
	_reveal = value
	_layout()

## 选料时给滚动区留足空间，制作时缩短卡片，位置与种植侧栏对齐。
func _layout() -> void:
	var width := minf(370.0, size.x - 32.0) # 窄窗口给侧板两边各留 16 个逻辑像素。
	if Global.mobile.enabled:
		width = clampf(size.x * 0.34 * Global.mobile.ui_scale, 390.0, 450.0) # 预留两边的安全间距。
	var height := 502.0 if _scroll.visible else _card.get_combined_minimum_size().y # 制作和领取卡紧贴内容，错误提示按需撑高。
	_card.size = Vector2(width, minf(height, maxf(1.0, size.y - 90.0)))
	var inset := (_card.size.x + 18.0) * _reveal # 真实镜头让位宽度。
	_card.position = Vector2(size.x - inset, 78)
	_card.modulate.a = smoothstep(0.0, .8, _reveal)
	inset_changed.emit(inset)

## 首次点中设备时才装配侧栏控件，其他家具不触发物品资源加载。
func _build() -> void:
	_card = PanelContainer.new()
	_card.name = &"WorkshopCard"
	_card.mouse_filter = MOUSE_FILTER_STOP
	var frame := SideStyle.surface(Color("19322ffa"), Color("739b87"), 14, 13) # 同家园种植面板的海绿外壳。
	frame.shadow_size = 9
	frame.shadow_color = Color("081b1766")
	frame.shadow_offset = Vector2(0, 5)
	_card.add_theme_stylebox_override("panel", frame)
	add_child(_card)
	var column := VBoxContainer.new() # 预览和动作均在滚动区之外。
	column.add_theme_constant_override("separation", 8)
	_card.add_child(column)
	var header := HBoxContainer.new() # 左侧标题、右侧关闭。
	column.add_child(header)
	_title = SideStyle.label("", 25, SideStyle.INK)
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(_title)
	var close := HomeCloseButton.new() # Esc 和点关闭均不影响已提交批次。
	close.tooltip_text = HomeDisplayText.caption("workshop.close", "关闭制作面板")
	close.pressed.connect(dismiss)
	header.add_child(close)
	var well := PanelContainer.new() # 深色产物托盘，突出道具和进度。
	well.add_theme_stylebox_override("panel", SideStyle.surface(Color("102924"), Color("436a59"), 10, 10))
	column.add_child(well)
	var details := VBoxContainer.new() # 产物行和进度条。
	well.add_child(details)
	var result := HBoxContainer.new() # 图标紧跟文字，不占用库存列表宽度。
	result.add_theme_constant_override("separation", 9)
	result.custom_minimum_size.y = 49
	details.add_child(result)
	_icons = HBoxContainer.new()
	_icons.add_theme_constant_override("separation", -2)
	result.add_child(_icons)
	var summary := VBoxContainer.new() # 完成后用物品名称替换随机预告。
	summary.size_flags_vertical = SIZE_SHRINK_CENTER
	summary.size_flags_horizontal = SIZE_EXPAND_FILL
	result.add_child(summary)
	_product = SideStyle.label("", 20, SideStyle.AMBER)
	_product.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	summary.add_child(_product)
	_meter = SideStyle.label("", 19, SideStyle.MINT)
	summary.add_child(_meter)
	_bar = ProgressBar.new()
	_bar.max_value = 1.0
	_bar.step = 0.00001
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 7
	_bar.add_theme_stylebox_override("background", SideStyle.surface(Color("29463c"), Color("29463c"), 4))
	_bar.add_theme_stylebox_override("fill", SideStyle.surface(Color("89d5a9"), SideStyle.MINT, 4))
	details.add_child(_bar)
	_quick = HBoxContainer.new()
	column.add_child(_quick)
	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(_scroll)
	_materials = Materials.new()
	_materials.size_flags_horizontal = SIZE_EXPAND_FILL
	_materials.add_theme_constant_override("separation", 5)
	_materials.changed.connect(_selection_changed)
	_scroll.add_child(_materials)
	_fill = SideStyle.button(false)
	_fill.text = HomeDisplayText.caption("workshop.fill", "一键补齐")
	_fill.tooltip_text = HomeDisplayText.caption("workshop.priority", "优先使用库存多的材料")
	_fill.pressed.connect(_materials.fill)
	_quick.add_child(_fill)
	_clear = SideStyle.button(false)
	_clear.text = HomeDisplayText.caption("workshop.clear", "清空")
	_clear.pressed.connect(_materials.reset_selection)
	_quick.add_child(_clear)
	_notice = SideStyle.label("", 17, SideStyle.MINT)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(_notice)
	_primary = SideStyle.button(true)
	_primary.add_theme_font_size_override("font_size", 20)
	_primary.custom_minimum_size.y = 50
	_primary.pressed.connect(_submit)
	column.add_child(_primary)
	_card.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
	resized.connect(_layout)
