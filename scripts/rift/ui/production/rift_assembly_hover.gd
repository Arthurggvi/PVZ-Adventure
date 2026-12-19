## 每个背包仅有一个按需浮层；鼠标延迟显示，触屏点按可固定。拖拽期间关闭。
extends Node
class_name RiftAssemblyHover

## 牌桌复用相同的安全区、背景与说明字号规则。
const Phone := preload("res://scripts/rift/ui/production/rift_mobile_desk.gd")


const SERVICE: String="AssemblyHover"
var _host: Control
var _timer: Timer
var _source: Control
var _payload: Dictionary={}
var _panel: PanelContainer
## 手机固定详情由整屏按钮承接外侧点击。原生 GUI 将触摸和模拟鼠标交给同一层。
var _shade: Button
var _body: VBoxContainer
var _scroll: ScrollContainer
var _pinned: bool=false
var _blocked: bool=false
var _generation: int=0

static func attach(host: Control) -> RiftAssemblyHover:
	var service:=RiftAssemblyHover.new()
	service.name=SERVICE
	service._host=host
	host.add_child(service)
	service._timer=Timer.new()
	service._timer.one_shot=true
	service._timer.wait_time=.15
	service._timer.process_callback=Timer.TIMER_PROCESS_IDLE
	service.add_child(service._timer)
	service._timer.timeout.connect(service._open_hover)
	service.set_process_input(false)
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(service._relayout, CONNECT_DEFERRED)
		Global.mobile.input_interrupted.connect(service.dismiss)
	return service

static func find_for(target: Node) -> RiftAssemblyHover:
	var cursor: Node=target
	while is_instance_valid(cursor):
		var service:=cursor.get_node_or_null(SERVICE) as RiftAssemblyHover
		if service!=null: return service
		cursor=cursor.get_parent()
	return null

## [param data] 不可变的展示快照；[param press] 为可独立点击的词条/属性/详情图标。
static func bind(target: Control,data: Dictionary,press: bool=false) -> void:
	var service:=find_for(target)
	if service==null: return
	target.set_meta("assembly_detail",data)
	target.tooltip_text=""
	target.mouse_entered.connect(service._enter.bind(target))
	target.mouse_exited.connect(service._leave.bind(target))
	target.tree_exiting.connect(service._leave_tree.bind(target))
	if press and target is Button: target.pressed.connect(service.pin.bind(target))

## 动态预览只更新元数据，不反复连接信号。
static func change(target: Control,data: Dictionary) -> void:
	var service:=find_for(target)
	if service!=null and service._source==target and target.get_meta("assembly_detail",{})!=data:
		service.dismiss()
	target.set_meta("assembly_detail",data)

func suspend(value: bool) -> void:
	_blocked=value
	if value: dismiss()

## 释放本次固定详情及其点击区域，不改变柜台选择或交易状态。
func dismiss() -> void:
	_generation+=1
	if is_instance_valid(_timer): _timer.stop()
	if is_instance_valid(_shade):
		_shade.hide()
		_shade.queue_free()
		_shade=null
	elif is_instance_valid(_panel):
		_panel.hide()
		_panel.queue_free()
	_panel=null
	_body=null
	_scroll=null
	_source=null
	_payload={}
	_pinned=false
	set_process_input(false)

## 失效、隐藏、移出原宿主的控件不能重新打开旧浮层。
func _owns(target: Control) -> bool:
	return is_instance_valid(target) and is_instance_valid(_host) and target.is_visible_in_tree() and not target.is_queued_for_deletion() and _host.is_ancestor_of(target) and find_for(target)==self

func _enter(target: Control) -> void:
	if not _owns(target) or _blocked or _pinned or Global.mobile.touch or get_viewport().gui_is_dragging(): return
	if _source==target: return
	dismiss()
	_source=target
	_timer.start()

func _leave(target: Control) -> void:
	if _source==target and not _pinned: dismiss()

func _leave_tree(target: Control) -> void:
	if _source==target: dismiss()

func pin(target: Control) -> void:
	if _blocked or not _owns(target): return
	if _pinned and _source==target:
		dismiss()
		return
	dismiss()
	_source=target
	_show(true)

func _open_hover() -> void:
	if _owns(_source) and not _blocked and not get_viewport().gui_is_dragging(): _show(false)

## 只有实际按下并抬起在遮罩上的点击才关闭详情。打开浮签的长按松手仍交回原控件。
func _mount_shade() -> void:
	_shade=Button.new()
	_shade.top_level=true
	_shade.z_index=96
	_shade.focus_mode=Control.FOCUS_NONE
	_shade.accessibility_name=Global.localization.text("mobile.close","关闭")
	var veil:=StyleBoxFlat.new() # 收暗下层台面，让说明与金色价格牌分开。
	veil.bg_color=Color("100d0952")
	for style: String in ["normal","hover","pressed","hover_pressed"]: # 避免按压时闪出主题按钮的亮色背景。
		_shade.add_theme_stylebox_override(style,veil)
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.pressed.connect(dismiss)

## [param pinned] 为真时提供关闭键与触摸滚动，普通鼠标悬停仍不拦截输入。
func _show(pinned: bool) -> void:
	if not _owns(_source) or _blocked: return
	_payload=_source.get_meta("assembly_detail",{})
	if _payload.is_empty(): return
	_pinned=pinned
	_panel=PanelContainer.new()
	if pinned and Global.mobile.enabled:
		_mount_shade()
		_shade.add_child(_panel)
	else:
		_panel.top_level=true
		_panel.z_index=96
		add_child(_panel)
	_panel.theme=_host.theme
	_panel.mouse_filter=Control.MOUSE_FILTER_STOP if pinned else Control.MOUSE_FILTER_IGNORE
	var skin:=RiftAssemblyTheme.flat(Color("30271f"),Color("897154"),9)
	for side: int in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]: skin.set_content_margin(side,12)
	skin.shadow_color=Color(0,0,0,.56)
	skin.shadow_size=9
	_panel.add_theme_stylebox_override("panel",skin)
	_panel.modulate.a=0
	var column:=VBoxContainer.new()
	column.add_theme_constant_override("separation",5)
	_panel.add_child(column)
	if pinned and not Global.mobile.enabled:
		var close:=RiftUiStyle.button(column,"×",dismiss) # 桌面沿用原有悬停版布局。
		close.size_flags_horizontal=Control.SIZE_SHRINK_END
		close.custom_minimum_size=Vector2(38,32)
		close.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color(0,0,0,0)))
	_scroll=ScrollContainer.new()
	_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO if pinned else ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	_body=VBoxContainer.new()
	_body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation",6)
	_scroll.add_child(_body)
	RiftAssemblyPopover.fill(_body,_payload)
	Phone.readout(_body, 18, 24)
	var area: Rect2=Global.mobile.safe_rect() # 贴近来源并避开系统遮挡。
	var width: float=minf(_detail_width() * (1.28 if Global.mobile.enabled else 1.0),area.size.x-24) # 短详情留出更多台面，长效果维持原来的阅读宽度。
	if is_instance_valid(_shade):
		_mount_title(column,width)
	_panel.custom_minimum_size.x=width
	_panel.size=Vector2(width,minf(430,area.size.y-24))
	if not pinned: _ignore(_panel)
	var version: int=_generation
	get_tree().process_frame.connect(_fit.bind(version),CONNECT_ONE_SHOT)
	if pinned: set_process_input(true)

## [param column] 的短标题与关闭键放一行，给滚动正文腾出高度。[param width] 包含纸边。
func _mount_title(column: VBoxContainer,width: float) -> void:
	var row:=HBoxContainer.new() # 标题留在首行，滚动商品效果时仍能看到名称。
	row.alignment=BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation",12)
	column.add_child(row)
	column.move_child(row,0)
	var title:=_body.get_child(0) as Label if _body.get_child_count()>0 else null # 图示组合标题沿用完整正文。
	if title!=null:
		var face:=title.get_theme_font("font") # 以真实字体判断是否能与按钮并排，长标题保持换行和滚动。
		var size_px:=title.get_theme_font_size("font_size") # 实际字号已含玩家的阅读偏好。
		if not title.text.contains("\n") and face.get_string_size(title.text,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x<=width-96:
			title.reparent(row,false)
			title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
			_scroll.visible=_body.get_child_count()>0
	var close:=RiftUiStyle.button(row,"×",dismiss) # 有键盘或手柄时，确认键也只关闭详情。
	close.custom_minimum_size=Vector2(60,50)
	close.add_theme_font_size_override("font_size",30)
	close.add_theme_color_override("font_color",RiftAssemblyTheme.GOLD)
	close.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color("49392c"),Color("92734e"),10))
	close.add_theme_stylebox_override("focus",RiftAssemblyTheme.flat(Color.TRANSPARENT,RiftAssemblyTheme.GOLD,10))
	close.accessibility_name=_shade.accessibility_name
	close.focus_next=^"."
	close.focus_previous=^"."
	for side: int in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]: # 方向键也不回落到下方的购买或刷新。
		close.set_focus_neighbor(side,^".")
	close.grab_focus()

## 下层完成系统栏及横屏重排后，再按新锚点定位。不重建正文，不重置滚动进度。
func _relayout() -> void:
	if is_instance_valid(_shade):
		_fit(_generation,false)

## [param version] 拦住旧浮签的延迟回调，[param opening] 仅在首次显示时做淡入。
func _fit(version: int,opening: bool=true) -> void:
	if version!=_generation or not is_instance_valid(_panel) or not _owns(_source): return
	var area: Rect2=Global.mobile.safe_rect() # 贴近来源并避开系统遮挡。
	var width: float=_panel.size.x # 建立浮层时已按当前内容和视口选择宽度。
	var full_height: float=_body.get_combined_minimum_size().y+(_body.get_child_count()*0.5)
	var height: float=clampf(full_height+(_pinned as int)*(60 if Global.mobile.enabled else 38)+26,80,area.size.y-24) # 为固定面板的触控按钮留位，超出安全区的正文滚动阅读。
	_panel.size=Vector2(width,height)
	var transform: Transform2D=_source.get_global_transform_with_canvas()
	var rect:=Rect2(transform*Vector2.ZERO,transform*_source.size-transform*Vector2.ZERO)
	var at:=Vector2(rect.end.x+10,rect.position.y)
	if at.x+width>area.end.x-12: at.x=rect.position.x-width-10
	if at.x<area.position.x+12:
		at.x=clampf(rect.position.x,area.position.x+12,area.end.x-width-12)
		at.y=rect.end.y+10 if rect.end.y+height+10<area.end.y else rect.position.y-height-10
	at.x=clampf(at.x,area.position.x+12,area.end.x-width-12)
	at.y=clampf(at.y,area.position.y+12,area.end.y-height-12)
	_panel.position=at
	if opening: RiftUiFeedback.reveal(_panel,.11)

## 采用装配浮层同一尺寸上限。短卡有自己的稳定位宽。
func _detail_width() -> float:
	var kind: String = str(_payload.get("kind","")) # 操作提示继续使用原来的最大宽度。
	if kind=="readout" and _payload.readout.effects.is_empty() and _payload.readout.get("affixes",[]).is_empty():
		return 304.0
	if kind=="projectile" and _payload.affixes.is_empty() and _payload.mechanics.is_empty():
		return 304.0
	if kind=="base" and _payload.affixes.is_empty() and _payload.mechanics.size()<=1:
		return 304.0
	return 365.0

func _ignore(node: Node) -> void:
	if node is Control: node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children(): _ignore(child)

## [param event] 的返回键始终先收起详情。手机外侧触摸由遮罩处理，不向下层按钮补发点击。
func _input(event: InputEvent) -> void:
	if not _pinned or not is_instance_valid(_panel): return
	if event.is_action_pressed("ui_cancel"):
		dismiss()
		get_viewport().set_input_as_handled()
	elif is_instance_valid(_shade):
		return
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if not _panel.get_global_rect().has_point(event.position) and (not is_instance_valid(_source) or not _source.get_global_rect().has_point(event.position)): dismiss()
	elif event is InputEventScreenTouch and event.pressed:
		if not _panel.get_global_rect().has_point(event.position):
			dismiss()
