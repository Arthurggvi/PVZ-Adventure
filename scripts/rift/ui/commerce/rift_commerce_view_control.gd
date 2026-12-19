## 检视区的小型固定镜头开关。减少镜头运动独立于低特效，选择仅在当前房间内保留。
extends Button
class_name RiftCommerceViewControl

## 本房间观看导演的唯一入口。
var physical: RiftPhysicalStage
## 只有原收款台继续使用实体价格栏旁的挂牌方法。
var boxed: bool

## [param canvas] 固定原生界面，[param stage] 实体舞台，[param kind] 房间品类，[param toolbar] 商店模态隐藏时同步收起开关。
static func install(canvas: Control,stage: RiftPhysicalStage,kind: String,toolbar:Control=null) -> void:
	var control:=RiftCommerceViewControl.new() # 图标在操作条中占固定位置。
	control.physical=stage
	control.boxed=kind=="shop"
	canvas.add_child(control)
	if toolbar: toolbar.visibility_changed.connect(func(): control.visible=toolbar.visible)
	control.position=Vector2(1180,655) if control.boxed else Vector2(1126,34)
	control.size=Vector2(48,42)
	if Global.mobile.enabled:
		control.position=Vector2(1206,618) if control.boxed else Vector2(1052,24)
		control.scale=Vector2.ONE*(1.63 if control.boxed else 1.45)
	control.toggle_mode=true
	control.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	control.tooltip_text=Global.localization.revision_text("ui.rift.ui.commerce.rift_commerce_view_control.install", "固定镜头")
	control.accessibility_name=Global.localization.revision_text("ui.rift.ui.commerce.rift_commerce_view_control.install", "固定镜头")
	control.focus_mode=Control.FOCUS_ALL
	for state: String in ["normal","hover","pressed","disabled","focus","hover_pressed"]: # 简洁描线图标不另加文字牌。
		control.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	control.toggled.connect(control._toggle)
	for change: Signal in [control.mouse_entered,control.mouse_exited,control.focus_entered,control.focus_exited]: # 静止没有每帧绘制。
		change.connect(control.queue_redraw)
	RiftAssemblyHover.bind(control,{"kind":"fact","title":"固定镜头","body":"保留固定近景与工具动作，关闭自主绕拍和镜头反冲。可随时切换。"})
	var hold:=RiftCommerceHold.new() # 触屏长按说明，不同时切换开关。
	control.add_child(hold)
	hold.setup(control)

## [param enabled] 是否减少自主运镜；不影响材质、阴影与工具实际动作。
func _toggle(enabled: bool) -> void:
	physical.set_reduced_motion(enabled)
	queue_redraw()

## 摄影机轮廓配静止锁扣，选中、焦点及悬停均有可辨状态。
func _draw() -> void:
	var ink:=Color("ead09a") if button_pressed or is_hovered() or has_focus() else Color("bbaa85") # 轮廓亮度不依赖粒子效果。
	if boxed: draw_style_box(_plate(ink),Rect2(Vector2(2,2),size-Vector2(4,4)))
	draw_rect(Rect2(13,13,19,15),ink,false,1.5)
	draw_circle(Vector2(22.5,20.5),4.2,ink,false,1.4,true)
	draw_line(Vector2(15,12),Vector2(17,9),ink,1.5,true)
	draw_line(Vector2(17,9),Vector2(25,9),ink,1.5,true)
	if button_pressed:
		draw_line(Vector2(31,26),Vector2(34,29),ink,1.7,true)
		draw_line(Vector2(34,29),Vector2(39,23),ink,1.7,true)
	else:
		draw_arc(Vector2(23,21),14,-.7,.8,12,ink.darkened(.25),1.1,true)

## [param ink] 当前状态边色；背景保留与按钮一致的低对比皮革。
func _plate(ink: Color) -> StyleBoxFlat:
	var box:=StyleBoxFlat.new() # 只在实际重绘时分配小图标描边。
	box.bg_color=Color("26362bc2")
	box.border_color=ink.darkened(.5)
	box.set_border_width_all(1)
	box.set_corner_radius_all(5)
	return box
