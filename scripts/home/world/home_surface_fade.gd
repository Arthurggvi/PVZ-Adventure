## 非墙体的深度裁切：室内交接与楼梯遮挡。墙体由独立立面代理控制。
extends RefCounted
class_name HomeSurfaceFade

signal picking_changed(blocks: bool)
const Materials = preload("res://scripts/home/world/home_cutout_materials.gd")
const PICK_THRESHOLD := .57

var _root: Node3D
var _meshes: Array[MeshInstance3D] = []
var _shadows: Dictionary[MeshInstance3D, int] = {}
var _materials: Materials
var _opacity := 1.0
var _stage := 1.0
var _goal := 1.0
var _allowed := true
var _blocking := true
var _motion: Tween

## 房间交接只接管非独立管理的网格；楼梯与墙体各有唯一的渲染所有者。
func _init(root: Node3D, only_visible := false, carry: Node3D = null, managed := false) -> void:
	_root = root
	if root is MeshInstance3D:
		_meshes.append(root as MeshInstance3D)
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mesh.has_meta(&"home_fade_managed"):
			continue
		if not only_visible or mesh.is_visible_in_tree() or (carry != null and carry.is_ancestor_of(mesh)):
			_meshes.append(mesh)
	for mesh: MeshInstance3D in _meshes:
		_shadows[mesh] = mesh.cast_shadow
		if managed:
			mesh.set_meta(&"home_fade_managed", true)
	_materials = Materials.new(_meshes)

## 楼梯可见范围和实际阴影；不改变其他房间的渲染配置。
func set_enabled(allowed: bool, room_view: bool) -> void:
	_allowed = allowed
	for mesh: MeshInstance3D in _meshes:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if room_view else _shadows[mesh]
	if not allowed:
		freeze()
	_refresh()

func set_shown(shown: bool, immediate: bool) -> void:
	var goal := 1.0 if shown else 0.0
	if immediate or not _allowed:
		freeze()
		_goal = goal
		_paint(goal)
		return
	if _goal != goal:
		freeze()
		_goal = goal
	if _motion == null and absf(_opacity - goal) > .0001:
		_motion = _root.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_motion.tween_method(_paint, _opacity, goal, maxf(.10, .25 * sqrt(absf(goal - _opacity))))
		_motion.tween_callback(_settle.bind(goal))

func freeze() -> void:
	if _motion != null:
		_motion.kill()
		_motion = null

func blocks() -> bool:
	return _blocking

## 整房交接不改变遮挡选取状态，也不对原有墙材质套第二层过渡。
func set_stage_alpha(alpha: float) -> void:
	_stage = clampf(alpha, 0.0, 1.0)
	_materials.set_coverage(_stage * _opacity if _allowed and _opacity > .0001 else 1.0)

func _paint(alpha: float) -> void:
	_opacity = alpha
	_refresh()

func _settle(alpha: float) -> void:
	_motion = null
	_paint(alpha)

func _refresh() -> void:
	_root.visible = _allowed and _opacity > .0001
	_materials.set_coverage(_stage * _opacity if _root.visible else 1.0)
	var blocking := _allowed and _opacity >= PICK_THRESHOLD
	if _blocking != blocking:
		_blocking = blocking
		picking_changed.emit(_blocking)