## 飞离剧院的立体道具。只有在棋盘前景需要透视和遮挡时才打开第二架与剧院同轴的摄影机。
extends Node2D

## 全剧唯一的偏轴视锥。
const Plan := preload("res://scripts/adventure/carnival/stage_plan.gd")
## 硬边蒙皮和装配工具。
const Wood := preload("res://scripts/adventure/carnival/joinery.gd")
## 不清空原有剧场，不受舞台景片遮挡。
var plate := SubViewport.new()
## 非居中构图的眼点仍固定在剧院里。
var camera := Camera3D.new()
## 这个根下面的零件由每个节目各自定位。
var hardware := Node3D.new()
## 前景底片与战场共用 1600×900 坐标。
var glass := Sprite2D.new()

## 预热一次，之后只在动作取样时刷新。
func focus_camera() -> void:
	plate.size = Vector2i(1280,720)
	plate.own_world_3d = true
	plate.transparent_bg = true
	plate.gui_disable_input = true
	plate.msaa_3d = Viewport.MSAA_2X
	plate.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(plate)
	plate.add_child(camera)
	plate.add_child(hardware)
	camera.current = true
	camera.position = Plan.EYE
	var ratio := 8.0/Plan.FOCAL # 近平面比例。
	var shift := (Vector2(800,450)-Plan.PRINCIPAL)*Vector2(1,-1) # 原剧院的偏轴视锥。
	camera.set_frustum(900*ratio,shift*ratio,8.0,6560.0)
	glass.centered = false
	glass.texture = plate.get_texture()
	glass.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	glass.scale = Vector2.ONE*(1600.0/plate.size.x)
	add_child(glass)
	hide()
