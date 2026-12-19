## 实体墙与单平面立面代理分离；镜头只改变覆盖率，不复制或排序真实墙芯。
extends RefCounted

signal picking_changed(blocks: bool)
## 仍可看见的实体覆盖率，也用于同步墙上的摆件。
signal solid_changed(coverage: float)
const Materials = preload("res://scripts/home/world/home_cutout_materials.gd")
const PROXY = preload("res://shaders/home/wall_cutaway_proxy.gdshader")
const COATING = preload("res://shaders/home/editor_covering.gdshader")
const PICK_THRESHOLD := .57

var _root: Node3D
var _meshes: Array[MeshInstance3D] = []
var _layers: Dictionary[MeshInstance3D, int] = {}
var _shadows: Dictionary[MeshInstance3D, int] = {}
var _materials: Materials
var _proxy: MeshInstance3D
var _paint: ShaderMaterial
var _paint_names: Array
var _tints := PackedVector4Array()
var _portal_ids: Array
var _portal_states := Vector2i.ZERO
var _weight := 0.0
var _goal := 0.0
var _veil := 0.0
var _stage := 1.0
var _allowed := true
var _room_view := false
var _blocking := true
var _solid_visible := true
var _shadow_visible := true
var _last_proxy_coverage := -1.0
var _last_proxy_alpha := -1.0
var _motion: Tween
## 最近一次已交付的实体覆盖率。
var _last_solid := 1.0
## 定制窗换装时原立面图不可沿用，实体以相同距离曲线渐隐。
var _proxy_enabled := true

## 返回当前的墙体实体覆盖率，已裁切的立面代理不承载挂件。
func solid_coverage() -> float:
	var goal := 0.0 if _proxy_enabled and _proxy != null else _veil # 可见实体本身保留远端轮廓。
	return lerpf(1.0, goal, _weight) * _stage if _allowed else 0.0

## [param enabled] 为是否可用正式原立面。
func set_proxy_enabled(enabled: bool) -> void:
	_proxy_enabled = enabled
	_refresh()

func _init(root: Node3D, atlas: Resource) -> void:
	_root = root
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(mesh)
		_layers[mesh] = mesh.layers
		_shadows[mesh] = mesh.cast_shadow
		mesh.set_meta(&"home_fade_managed", true)
	_materials = Materials.new(_meshes)
	var entry: Dictionary = atlas.entries.get(String(root.name), {}) if atlas != null else {}
	if entry.is_empty() and atlas != null:
		push_error("Missing cutaway proxy: " + String(root.name))
	elif not entry.is_empty():
		_build_proxy(atlas, entry)

## 一面墙只用一张 Quad；内外侧、门洞状态及装修全部由一次片元着色完成。
func _build_proxy(atlas: Resource, entry: Dictionary) -> void:
	var bounds: Array = entry.bounds
	var quad := QuadMesh.new()
	quad.size = Vector2(bounds[2] - bounds[0], bounds[3] - bounds[1])
	_proxy = MeshInstance3D.new()
	_proxy.name = &"CutawayProxy"
	_proxy.mesh = quad
	_proxy.position = Vector3((bounds[0] + bounds[2]) * .5, (bounds[1] + bounds[3]) * .5, 0.0)
	_proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_proxy.set_meta(&"home_fade_managed", true)
	_paint = ShaderMaterial.new()
	_paint.shader = PROXY
	_paint.set_shader_parameter("color_atlas", atlas.color_atlas)
	_paint.set_shader_parameter("paint_atlas", atlas.paint_atlas)
	var rects := PackedVector4Array()
	for side: Array in entry.sides:
		for tile: Array in side:
			rects.append(Vector4(tile[0], tile[1], tile[2], tile[3]))
	_paint.set_shader_parameter("rects", rects)
	_portal_ids = entry.portals.keys()
	var ranges := Vector4(-2, -2, -2, -2)
	for index: int in _portal_ids.size():
		var limits: Array = entry.portals[_portal_ids[index]]
		ranges[index * 2] = limits[0]
		ranges[index * 2 + 1] = limits[1]
	_paint.set_shader_parameter("portal_ranges", ranges)
	_paint.set_shader_parameter("portal_states", _portal_states)
	_paint_names = entry.paint
	_tints.resize(16)
	_tints.fill(Vector4.ONE)
	_paint.set_shader_parameter("paint_tints", _tints)
	_proxy.material_override = _paint
	_proxy.hide()
	_root.add_child(_proxy)

func set_portal_state(id: String, state: int) -> void:
	var index := _portal_ids.find(id)
	if index < 0 or _portal_states[index] == state:
		return
	_portal_states[index] = state
	_paint.set_shader_parameter("portal_states", _portal_states)

func set_finish(panel: MeshInstance3D, finish: Material) -> void:
	if _materials.finish_of(panel) == finish:
		return
	_materials.set_finish(panel, finish)
	var index := _paint_names.find(String(panel.name)) + 1
	if index > 0:
		var tint := Color.WHITE
		if finish is ShaderMaterial and finish.shader == COATING:
			tint = finish.get_shader_parameter("style_tint")
		_tints[index] = Vector4(tint.r, tint.g, tint.b, 1.0)
		_paint.set_shader_parameter("paint_tints", _tints)

func finish_of(panel: MeshInstance3D) -> Material:
	return _materials.finish_of(panel)

func blocks() -> bool:
	return _blocking

func set_enabled(allowed: bool, room_view: bool) -> void:
	_allowed = allowed
	_room_view = room_view
	if not allowed:
		freeze()
	_refresh()

## 只在目标状态变化时重新安排补间，距离连续值不打断补间。
func set_cutaway(covered: bool, veil: float, immediate: bool) -> void:
	var goal := 1.0 if covered else 0.0
	var retarget := goal != _goal
	var changed := covered and absf(veil - _veil) > .0001
	_goal = goal
	if covered:
		_veil = clampf(veil, 0.0, 1.0)
	if immediate or not _allowed:
		freeze()
		_paint_weight(goal)
		return
	if retarget:
		freeze()
	if _motion == null and absf(_weight - goal) > .0001:
		_motion = _root.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_motion.tween_method(_paint_weight, _weight, goal, maxf(.10, .25 * sqrt(absf(goal - _weight))))
		_motion.tween_callback(_settle.bind(goal))
	if changed:
		_refresh()

func freeze() -> void:
	if _motion != null:
		_motion.kill()
		_motion = null

func set_stage_alpha(value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	# 两个精确端点不能被近似去重吞掉。
	if value == _stage or (value > 0.0 and value < 1.0 and absf(value - _stage) < .0001):
		return
	_stage = value
	if _allowed:
		_refresh()

func _paint_weight(value: float) -> void:
	_weight = value
	_refresh()

func _settle(value: float) -> void:
	_motion = null
	_paint_weight(value)

## 在长期远景只提交代理（2三角形），实体网格既不绘制也不投影。
func _refresh() -> void:
	var solid := solid_coverage()
	var proxy_alpha := _veil * _stage if _proxy != null else 0.0
	var show_solid := _allowed and solid > .0001
	var show_proxy := _proxy_enabled and _allowed and _weight > .0001 and proxy_alpha > .0001
	_root.visible = show_solid or show_proxy
	if _solid_visible != show_solid:
		_solid_visible = show_solid
		for mesh: MeshInstance3D in _meshes:
			mesh.layers = _layers[mesh] if show_solid else 0
	var show_shadows := show_solid and not _room_view
	if _shadow_visible != show_shadows:
		_shadow_visible = show_shadows
		for mesh: MeshInstance3D in _meshes:
			mesh.cast_shadow = _shadows[mesh] if show_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_materials.set_coverage(solid if show_solid else 1.0)
	if _proxy != null:
		_proxy.visible = show_proxy
		if show_proxy:
			if _last_proxy_coverage != solid:
				_last_proxy_coverage = solid
				_paint.set_shader_parameter("solid_coverage", solid)
			if _last_proxy_alpha != proxy_alpha:
				_last_proxy_alpha = proxy_alpha
				_paint.set_shader_parameter("proxy_opacity", proxy_alpha)
	# 选取由遮挡进度独立驱动，不因房间过场的透明度改变。
	var blocking := _allowed and lerpf(1.0, _veil, _weight) >= PICK_THRESHOLD
	if _blocking != blocking:
		_blocking = blocking
		picking_changed.emit(_blocking)
	var coverage := solid if show_solid else 0.0 # 实体消失时挂件也一起完全收起。
	if _last_solid != coverage:
		_last_solid = coverage
		solid_changed.emit(coverage)
