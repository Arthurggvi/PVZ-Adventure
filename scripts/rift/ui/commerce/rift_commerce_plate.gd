## 固定命中区内的黄铜与皮革按钮衬片。只移动装饰层，文字、焦点和真实报价不随压力抖动。
extends Control
class_name RiftCommercePlate

## 衬片所属的原生按钮；输入始终由它接收。
var button: Button
## 主报价使用宽一些的抛光边，其余入口保持克制。
var primary: bool=false
## 装饰片短压下量，单位为设计像素。
var depth: float=0.0
## 当前悬停或键盘焦点的暖反光强度。
var warmth: float=0.0
## 压力变化结束后不再逐帧更新。
var motion: Tween

## [param host] 固定命中按钮，[param prominent] 是否主操作；不拦截原生输入。
static func attach(host: Button,prominent: bool=false) -> void:
	var plate:=RiftCommercePlate.new() # 单个轻量自绘衬片。
	plate.button=host
	plate.primary=prominent
	plate.show_behind_parent=true
	plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
	host.add_child(plate)
	plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for key: String in ["normal","hover","pressed","disabled","focus","hover_pressed"]: # 保留原生文字和键盘语义。
		host.add_theme_stylebox_override(key,StyleBoxEmpty.new())
	host.mouse_entered.connect(plate._state)
	host.mouse_exited.connect(plate._state)
	host.focus_entered.connect(plate._state)
	host.focus_exited.connect(plate._state)
	host.button_down.connect(plate._press)
	host.button_up.connect(plate._release)
	host.draw.connect(plate.queue_redraw)
	plate.resized.connect(plate.queue_redraw)

## 光带只响应真实悬停或键盘焦点，静置不循环呼吸。
func _state() -> void:
	warmth=1.0 if button.is_hovered() or button.has_focus() else 0.0
	queue_redraw()

## 主键压下时衬片下降，原生报价热点完全固定。
func _press() -> void:
	if button.disabled: return
	preload("res://scripts/rift/ui/production/rift_commerce_sound.gd").contact(button,"button")
	_tween(1.6,.065)

## 松开后只有一次小幅收势。
func _release() -> void:
	_tween(0.0,.14)

## [param target] 目标压力，[param seconds] 收势秒数；接续当前装饰位置。
func _tween(target: float,seconds: float) -> void:
	if motion!=null and motion.is_valid(): motion.kill()
	motion=create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	motion.tween_method(_depth,depth,target,seconds)

## [param value] 当前装饰压力，不改变按钮节点的位置或尺度。
func _depth(value: float) -> void:
	depth=value
	queue_redraw()

## 分层铜边、沉静皮革和磨亮铆钉；没有常驻的动态纹理。
func _draw() -> void:
	if not is_instance_valid(button) or size.x<12: return
	var off:=Vector2(0,depth) # 只移动可视衬片。
	var area:=Rect2(Vector2.ZERO+off,size-Vector2(0,2)) # 为压入留下底边空间。
	var lit: float=warmth if not button.disabled else 0.0 # 禁用仍保持费用可辨。
	var brass:=Color("8b7650").lerp(Color("cbb47d"),lit*.55) # 铜边与场景木色相容。
	var leather:=Color("343c34") if primary else Color("302f27") # 大按钮使用深绿皮衬。
	var skin:=StyleBoxFlat.new() # 外层有真实厚边的短阴影。
	skin.bg_color=leather.lightened(lit*.055)
	skin.border_color=brass
	skin.set_border_width_all(1)
	skin.border_width_bottom=2
	skin.set_corner_radius_all(7)
	skin.shadow_color=Color(0.04,.035,.02,.28)
	skin.shadow_size=3
	skin.shadow_offset=Vector2(0,3-depth)
	draw_style_box(skin,area)
	var inset:=area.grow(-4) # 内缘与外边之间保留深色压槽。
	draw_line(inset.position+Vector2(5,0),Vector2(inset.end.x-5,inset.position.y),Color(Color("e7cd92"),.23+lit*.16),1,true)
	draw_line(Vector2(inset.position.x+5,inset.end.y),inset.end-Vector2(5,0),Color(Color("121710"),.74),1,true)
	for index: int in 6: # 低对比短纤维只在按钮边沿出现，中央报价留白。
		var y: float=area.position.y+8+index*maxf(2,(size.y-18)/6) # 等距微细皮纹。
		draw_line(Vector2(11,y),Vector2(24+index%3*3,y+.4),Color(Color("bdac7c"),.055),1,true)
	for side: int in 2: # 两端铜钉拥有不同侧的亮暗半圆。
		var center:=Vector2(9 if side==0 else size.x-9,size.y*.5)+off # 固定装饰铆钉。
		draw_circle(center,2.2,Color("171d17"))
		draw_circle(center-Vector2(.4,.5),1.4,brass.lightened(.22))
	if button.has_focus():
		draw_style_box(_focus(),area.grow(3))

## 键盘焦点仅画外缘，永不盖住付款金额。
func _focus() -> StyleBoxFlat:
	var skin:=StyleBoxFlat.new() # 清楚但轻薄的焦点轮廓。
	skin.draw_center=false
	skin.border_color=Color("efd69a")
	skin.set_border_width_all(1)
	skin.set_corner_radius_all(9)
	return skin
