## 按房间实际占地与门洞画出换房期间的空间参照。
extends Node3D
class_name HomeRoomGuides

## 使用世界深度遮挡的轻量平面。
const GUIDE = preload("res://shaders/home/room_guide.gdshader")
## 目标、起点与其余房间的提示色。
const DESTINATION := Color("#f4d09a")
const ORIGIN := Color("#c4ddd3")
const OTHER := Color("#a6cac5")

## 房间边线与四处实际门槛。
var _rooms: Dictionary[StringName, MeshInstance3D] = {}
var _doors: Dictionary[StringName, MeshInstance3D] = {}
## 当前换房的两端。
var _from: StringName
var _to: StringName

## 预建参照线，正式浏览单间时全部隐藏。
func _ready() -> void:
	for id: StringName in HomeStarterLayout.ROOM_NAMES:
		var bounds := HomeStarterLayout.footprint(id) # 与家具摆放和装配使用同一份几何。
		var center := bounds.get_center()
		var y := HomeStarterLayout.ATTIC_LANDING.y if id == &"attic" else 0.0
		_rooms[id] = _plane(bounds.size, Vector3(center.x,y+.014,center.y), false)
	for id: StringName in HomeStarterLayout.EXTENSIONS:
		var slot: Dictionary = HomeStarterLayout.EXTENSIONS[id] # 门槛停在真实房间接缝上。
		var marker := _plane(Vector2(1.14,.30), slot.point+Vector3.UP*.016, true)
		marker.rotation.y = PI*.5 if absf(slot.outward.x) > .5 else 0.0
		_doors[id] = marker
	hide()

## [param previous] 与 [param destination] 为运镜两端，[param areas] 指定已装配或即将装配的房间。
func route(previous: StringName, destination: StringName, areas: Array) -> void:
	_from = previous
	_to = destination
	for id: StringName in _rooms: # 参照只显示真实存在的房间。
		_rooms[id].visible = id in areas and (id != &"attic" or previous == &"attic" or destination == &"attic")
		var ink := DESTINATION if id == _to else (ORIGIN if id == _from else OTHER)
		(_rooms[id].material_override as ShaderMaterial).set_shader_parameter("ink", ink)
		(_rooms[id].material_override as ShaderMaterial).set_shader_parameter("destination", id == _to)
	for id: StringName in _doors: # 与房间一起隐藏未开通的门洞参照。
		_doors[id].visible = id in areas

## [param strength] 同步参照透明度，端点不在常显房间里留下边线。
func set_strength(strength: float) -> void:
	visible = strength > .001
	if not visible:
		return
	for id: StringName in _rooms:
		var peak := 1.0 if id == _to else (.76 if id == _from else .60) # 目标以暖金显示。
		(_rooms[id].material_override as ShaderMaterial).set_shader_parameter("strength", strength * peak)
	for id: StringName in _doors:
		var peak := .78 if id == _to or id == _from else .34 # 沿实际出入口识别房间对接关系。
		(_doors[id].material_override as ShaderMaterial).set_shader_parameter("strength", strength * peak)

## 生成 [param dimensions] 大小的参照。[param point] 是建筑局部位置，[param threshold] 区分门槛与边线。
func _plane(dimensions: Vector2, point: Vector3, threshold: bool) -> MeshInstance3D:
	var shape := PlaneMesh.new() # 给淡入淡出使用稳定的地坪坐标。
	shape.size = dimensions
	var paint := ShaderMaterial.new() # 各房间及门洞分别设置颜色与透明度。
	paint.shader = GUIDE
	paint.render_priority = 2
	paint.set_shader_parameter("area", dimensions)
	paint.set_shader_parameter("threshold", threshold)
	var plane := MeshInstance3D.new() # 只呈现平面线条，不加入选取和遮挡体。
	plane.mesh = shape
	plane.position = point
	plane.material_override = paint
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plane)
	return plane
