## 备战以实体卡与独立开战为主；交战后备战工具退场，灰烬锚点保持不动。
extends Control
class_name RiftBattleHeader

## 左上战备带位置，单位为画布像素。
const FIELD_AT := Vector2(20, 15)
## 数字与心形固定在相同区域，不随快装退场移动。
const READOUT_SIZE := Vector2(153, 62)
## 装配扣占据的末端宽度。
const LATCH_SPAN := 53.0
## 尺寸与常用操作的热区保持一致。
const LATCH_SIZE := Vector2(42, 42)
## 扣件与牌轨相隔一段短皮边。
const ROSTER_X := 238.0
## 与试炼册、背包相近的低饱和金属压边。
const WELT := Color("a18d65")
## 按真实UID维持身份的备战植物列。
var roster: RiftBattleRibbon
## 开战后保留在原位的灰烬列。
var ashes: RiftBattleRibbon
## 独立的开战主操作。
var start_button: RiftBattleLaunch
## 次要装配入口，开战后隐藏。
var quick_button: RiftBattleAction
## 永久保留的容量与生命；其余事实在浮签内。
var _readout: RiftBattleReadout
## 备战工具整体连贯收起。
var _prep: Control
## 仅阶段切换时存在的收栏动画。
var _motion: Tween
## -1为首次布局，0为备战，1为交战或结算。
var _phase: int=-1
## 本场真实构筑的只读引用。
var _build: RiftBuildState
## 隔离不同场景拖放载荷的输入域。
var _scope: int=0
var _touch_session: RiftBattleTokenTouch
## 开场确定的灰烬区域宽度，使用后不挪动其余灰烬。
var _ash_width: float=0.0
## 当前交战状态，用于立即关闭回收入口。
var _fighting: bool=false
## 上一份战况签名，避免重复布局。
var _last: String=""
## 图形下方渐隐的环境压暗，无通栏容器。
var _shade: GradientTexture2D
## 永久读数的皮革外缘和内层植绒。
var _field: StyleBoxFlat
## 直接沿用净牌背织纹，仅在战备带上较暗地透出。
var _weave: StyleBox
## 开战后只收窄后端，不拉动读数。
var _latch_space: float = LATCH_SPAN
## [param data] 被选中卡片的真实载荷。
signal activated(data: Dictionary)
## 请求打开备战装配。
signal open_quick
## 请求以当前布阵开战。
signal start_requested
## [param uid] 请求回收的植物身份。
signal recall_requested(uid: String)
## [param data] 查看内容，[param rect] 浮签锚点。
signal inspected(data: Dictionary,rect: Rect2)
## 结束当前物件的只读查看。
signal inspection_ended
## [param data] 本场被拿起的卡片载荷。
signal drag_began(data: Dictionary)
## [param success] 原生拖放是否被目标接纳。
signal drag_finished(success: bool)

## [param build] 当前构筑，[param scope] 同场输入域；只创建一次对象。
func setup(build: RiftBuildState,scope: int,touch_session: RiftBattleTokenTouch=null) -> void:
	_build=build
	_scope=scope
	_touch_session=touch_session
	mouse_filter=Control.MOUSE_FILTER_PASS
	var gradient: Gradient=Gradient.new() # 仅承托悬浮工具的对比度。
	gradient.colors=PackedColorArray([Color(.025,.055,.035,.55),Color(.025,.055,.035,0)])
	_shade=GradientTexture2D.new()
	_shade.gradient=gradient
	_shade.width=2
	_shade.height=128
	_shade.fill_from=Vector2.ZERO
	_shade.fill_to=Vector2(0,1)
	_make_field()
	_prep=Control.new()
	_prep.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(_prep)
	roster=_ribbon(_prep,Vector2(60,72))
	roster.rack_skin = RiftBattleSkin.panel(Color("263228ec"), Color(WELT, 0.48), 0.0)
	ashes=_ribbon(self,Vector2(56,72))
	_ash_width=minf(252,RiftBattleCards.ashes(build).size()*62+12)
	_readout=RiftBattleReadout.new()
	_readout.touch_session=_touch_session
	add_child(_readout)
	_readout.inspected.connect(inspected.emit)
	_readout.inspection_ended.connect(inspection_ended.emit)
	quick_button=RiftBattleAction.new()
	quick_button.touch_session=_touch_session
	_prep.add_child(quick_button)
	quick_button.setup("bag",open_quick.emit)
	_skin_latch()
	quick_button.set_hint("装配","备战时调整植物和弹药。开战后构筑锁定。")
	quick_button.inspected.connect(inspected.emit)
	quick_button.inspection_ended.connect(inspection_ended.emit)
	start_button=RiftBattleLaunch.new()
	start_button.touch_session=_touch_session
	_prep.add_child(start_button)
	start_button.setup("launch",start_requested.emit)
	start_button.set_hint("开战","确认当前阵容。交战后只可投放灰烬，不能换装、移动或回收。")
	start_button.inspected.connect(inspected.emit)
	start_button.inspection_ended.connect(inspection_ended.emit)
	resized.connect(_layout)
	refresh(false,false)

## 深皮革压着暗色织纹，使用同一套温室的蕨叶纸背素材。
func _make_field() -> void:
	_field = RiftBattleSkin.panel(Color("1e2a21"), Color(WELT, 0.90), 0.0)
	_field.set_corner_radius_all(7)
	_field.shadow_size = 8
	_field.shadow_offset = Vector2(0, 3)
	_field.shadow_color = Color(0.04, 0.05, 0.025, 0.44)
	_weave = RiftBattleSkin.surface("paper", 0.0)
	if _weave is StyleBoxTexture:
		_weave.modulate_color = Color(0.58, 0.64, 0.51, 0.50)
		for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: # 缩短花边，保留数字下方的净布。
			_weave.set_texture_margin(side, 13.0)

## 复用选关背包图形，按钮成为战备带的实体扣件。
func _skin_latch() -> void:
	quick_button.icon = RiftRouteConfig.icon("bag")
	quick_button.expand_icon = true
	quick_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quick_button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	quick_button.add_theme_constant_override("icon_max_width", 35 if Global.mobile.enabled else 29)
	quick_button.add_theme_color_override("icon_normal_color", Color("ffe3b6"))
	quick_button.add_theme_color_override("icon_hover_color", Color("fff4dd"))
	quick_button.add_theme_color_override("icon_pressed_color", Color("ded0a8"))
	quick_button.add_theme_color_override("icon_disabled_color", Color("c1b493"))
	for mode: StringName in [&"normal", &"hover", &"pressed", &"disabled"]: # 轻压低起伏，保留整个扣件作点击热区。
		var tone: Color = {"normal": Color("283127"), "hover": Color("434832"), "pressed": Color("20271f"), "disabled": Color("262a21")}[String(mode)] # 原生按钮状态。
		var lip: Color = Color("c9b089") if mode == &"hover" else Color("796c50") # 暖色压边只随指向提高反射。
		var style := RiftBattleSkin.panel(tone, lip, 0.0) # 扣件与底座之间留出窄暗缝。
		style.set_corner_radius_all(5)
		style.shadow_size = 2
		quick_button.add_theme_stylebox_override(mode, style)
		if mode == &"pressed":
			quick_button.add_theme_stylebox_override("hover_pressed", style)
	var focus := RiftBattleSkin.panel(Color.TRANSPARENT, Color("d8c8a3"), 0.0) # 保留键盘焦点并贴合扣件本身。
	focus.set_corner_radius_all(5)
	quick_button.add_theme_stylebox_override("focus", focus)

## [param parent] 备战或常驻宿主，[param extent] 物件尺寸。
func _ribbon(parent: Control,extent: Vector2) -> RiftBattleRibbon:
	var ribbon: RiftBattleRibbon=RiftBattleRibbon.new() # 薄实体牌承载真实图像。
	parent.add_child(ribbon)
	ribbon.item_size=extent
	ribbon.setup(_scope,_touch_session)
	ribbon.activated.connect(activated.emit)
	ribbon.inspected.connect(inspected.emit)
	ribbon.inspection_ended.connect(inspection_ended.emit)
	ribbon.drag_began.connect(drag_began.emit)
	ribbon.drag_finished.connect(drag_finished.emit)
	return ribbon

## [param at] 只让顶部成为回收目标，不拦截棋盘或原生右上菜单。
func _has_point(at: Vector2) -> bool:
	return at.y>=0 and at.y<88 and at.x>=0 and at.x<size.x-112

## [param fighting] 交战，[param finished] 结算；不自动拿起下一张卡。
func refresh(fighting: bool,finished: bool) -> void:
	if bool(get_meta(&"receipt_retired",false)): return # 已交给结算页的工具不能被重试回执重新装配。
	_fighting=fighting
	if not fighting and not finished: roster.set_items(RiftBattleCards.bases(_build,false))
	ashes.set_items(RiftBattleCards.ashes(_build))
	ashes.visible=not finished and _ash_width>12
	start_button.disabled=fighting or finished or _build.formation().is_empty()
	quick_button.disabled=fighting or finished
	_change_phase(1 if fighting or finished else 0)
	_layout()
	update_status({"used":_build.used_capacity(),"limit":_build.effective_capacity()})

## [param next] 仅阶段改变时创建一个收起动画，迟到输入由运行时拒绝。
func _change_phase(next: int) -> void:
	if next==_phase: return
	var initial: bool=_phase<0 # 首屏直接出现，不从屏幕外突然飞入。
	_phase=next
	if _motion!=null and _motion.is_valid(): _motion.kill()
	if initial or next==0:
		_prep.visible=next==0
		_prep.position=Vector2.ZERO
		_prep.modulate.a=1.0
		_reserve_latch(LATCH_SPAN if next == 0 else 0.0)
		return
	for node: Node in _prep.find_children("*","BaseButton",true,false): # 收栏仍可见的所有备战按钮。
		var button: BaseButton=node as BaseButton # 退场画面可见，但当下已不能再拿起任何备战物件。
		button.disabled=true
		button.focus_mode=Control.FOCUS_NONE
	_motion=create_tween().set_ignore_time_scale(true).set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_motion.tween_property(_prep,"modulate:a",0.0,.22)
	_motion.tween_property(_prep,"position:y",-18.0,.22)
	_motion.tween_method(_reserve_latch, _latch_space, 0.0, 0.21).set_delay(0.075).set_trans(Tween.TRANS_SINE)
	_motion.chain().tween_callback(_release_prep)

## 备战永久结束；保留布局锚点和轻量按钮，释放牌件及敌情头像。
func _release_prep() -> void:
	_prep.hide()
	roster.release_contents()
	var forecast: Node = _prep.get_node_or_null("EnemyForecast") # 未打开的情报层也可能持有静态敌人美术。
	if is_instance_valid(forecast): forecast.queue_free()

## 结算淡出完成后释放连同灰烬在内的全部旧操作牌。
func release_receipt_contents() -> void:
	hide()
	_release_prep()
	ashes.release_contents()

## [param width] 仍露在状态牌右侧的扣件底座宽度。
func _reserve_latch(width: float) -> void:
	_latch_space = width
	queue_redraw()

## [param facts] 原运行时快照，静止内容不重绘。
func update_status(facts: Dictionary) -> void:
	var signature: String=str(facts) # 数据改变时刷新数字和查看信息。
	if signature==_last: return
	_last=signature
	_readout.update_facts(facts)

## [param uid] 显式手持；视觉选择不触发操作。
func select(uid: String) -> void:
	roster.set_selected(uid)
	ashes.set_selected(uid)

## [param uid] 回收与出生使用同一真实卡片位置。
func card_anchor(uid: String) -> Vector2:
	return ashes.anchor(uid) if bool(_build.base_definition(uid).get("ash",false)) else roster.anchor(uid)

## [param locked] 拖放期间固定补位，顶部接收备战回收。
func lock_input(locked: bool) -> void:
	roster.set_input_locked(locked)
	ashes.set_input_locked(locked)
	_readout.lock_input(locked)
	for button: RiftBattleAction in [quick_button,start_button]: # 拖放时不让操作按钮截获落点。
		button.mouse_filter=Control.MOUSE_FILTER_IGNORE if locked else Control.MOUSE_FILTER_STOP

## 卡列在上方，主操作位于棋盘左侧空地，不遮最下行或Boss条。
func _layout() -> void:
	if roster==null: return
	_prep.size=size
	var end: float = maxf(600.0, size.x - 128.0) # 给原生右上菜单留下安全区。
	var ash_span: float = minf(_ash_width, maxf(0.0, end - ROSTER_X - 134.0)) # 防止紧凑视口下灰烬和植物牌轨重叠。
	_readout.position = FIELD_AT
	_readout.size = READOUT_SIZE
	var latch := Vector2(49,54) if Global.mobile.enabled else LATCH_SIZE # 在黄铜框内扩大锁扣热区。
	quick_button.position = FIELD_AT + Vector2(READOUT_SIZE.x, 0) + Vector2(LATCH_SPAN - latch.x, READOUT_SIZE.y - latch.y) * .5
	quick_button.size = latch
	roster.position = Vector2(ROSTER_X, 10)
	roster.size = Vector2(maxf(120.0, end - ROSTER_X - 14.0 - ash_span), 74)
	ashes.position = Vector2(end - ash_span, 10)
	ashes.size = Vector2(maxf(1.0, ash_span - 6.0), 74)
	start_button.position=Vector2(24,maxf(110,size.y-84))
	start_button.size=Vector2(152,58)
	queue_redraw()

## 斗篷布面和细边承托数值，舞台及其它角位保持原有曝光。
func _draw() -> void:
	if _shade!=null: draw_texture_rect(_shade,Rect2(0,0,size.x,110),false)
	if _field == null:
		return
	var panel := Rect2(FIELD_AT, READOUT_SIZE + Vector2(_latch_space, 0)) # 收起只缩短右侧压边。
	draw_style_box(_field, panel)
	if _weave != null:
		draw_style_box(_weave, panel.grow(-2))
	draw_line(panel.position + Vector2(10, 2), Vector2(panel.end.x - 10, panel.position.y + 2),
		Color("#b8a58256"), 1.0, true)
	if _latch_space > 2.0:
		var split: float = FIELD_AT.x + READOUT_SIZE.x # 布面进入扣件的浅缝。
		draw_line(Vector2(split, FIELD_AT.y + 11), Vector2(split, panel.end.y - 11),
			Color(WELT, 0.60 * _latch_space / LATCH_SPAN), 1.0, true)

## [param _at] 顶部，[param value] 稳定载荷，回收只在备战。
func _can_drop_data(_at: Vector2,value: Variant) -> bool:
	return not _fighting and value is Dictionary and int(value.get("rift_scope",-1))==_scope and str(value.get("kind",""))=="base" and not _build.cell_for(str(value.get("uid",""))).is_empty()

## [param _at] 落点，[param value] 回收意图；运行时二次检查。
func _drop_data(_at: Vector2,value: Variant) -> void:
	recall_requested.emit(str(value.uid))
