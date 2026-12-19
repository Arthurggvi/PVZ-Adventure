## 深度写入的裁切材质集合。仅在过渡期间替换节点材质，原资源始终不变。
extends RefCounted

const SOLID = preload("res://shaders/home/cutaway_standard.gdshader")
const GLASS = preload("res://shaders/home/cutaway_glass.gdshader")
const COATING = preload("res://shaders/home/editor_covering.gdshader")
const CUT_COATING = preload("res://shaders/home/editor_covering_cutout.gdshader")
const CONTACT = preload("res://shaders/home/furniture_contact.gdshader")
const CROP_CARD = preload("res://assets/home/crops/crop_cutout.gdshader")
## 居民的绘制色、泪痕与室内交接的裁切可在同一材质中显示。
const GARDENER_PAINT = preload("res://shaders/home/character/gardener_paint.gdshader")

var _meshes: Array[MeshInstance3D]
var _originals: Dictionary[MeshInstance3D, Dictionary] = {}
var _variants: Dictionary[Material, ShaderMaterial] = {}
var _coverage := 1.0

func _init(meshes: Array[MeshInstance3D]) -> void:
	_meshes = meshes

## 缓存与原材质一一对应；覆盖率只改每种材质一次。
func set_coverage(value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	if absf(value - _coverage) < .00001:
		return
	_coverage = value
	if value >= .99999:
		restore()
		return
	if _originals.is_empty():
		_prepare()
	_tint()

## 原材质恢复时不会改变网格、材质图集或渲染层。
func restore() -> void:
	for mesh: MeshInstance3D in _originals:
		if not is_instance_valid(mesh):
			continue
		var state: Dictionary = _originals[mesh]
		mesh.material_override = state.override
		for index: int in state.surfaces.size():
			mesh.set_surface_override_material(index, state.surfaces[index])
	_originals.clear()
	_coverage = 1.0

## 装修时对真实材质做事务式替换，旧裁切变体允许回收。
func set_finish(panel: MeshInstance3D, finish: Material) -> void:
	var coverage := _coverage
	restore()
	panel.material_override = finish
	_variants.clear()
	set_coverage(coverage)

func finish_of(panel: MeshInstance3D) -> Material:
	return _originals[panel].override if _originals.has(panel) else panel.material_override

func _prepare() -> void:
	for mesh: MeshInstance3D in _meshes:
		if not is_instance_valid(mesh) or mesh.mesh == null:
			continue
		var state := {"override": mesh.material_override, "surfaces": []}
		_originals[mesh] = state
		if mesh.material_override != null:
			mesh.material_override = _variant(mesh.material_override)
		else:
			for surface: int in mesh.mesh.get_surface_count():
				var base := mesh.get_active_material(surface)
				state.surfaces.append(mesh.get_surface_override_material(surface))
				var replacement := _variant(base)
				if replacement != null:
					mesh.set_surface_override_material(surface, replacement)

func _tint() -> void:
	for base: Material in _variants:
		var material := _variants[base]
		if material.shader == CONTACT:
			var original: Variant = (base as ShaderMaterial).get_shader_parameter("contact_opacity")
			material.set_shader_parameter("contact_opacity", _coverage * (float(original) if original != null else 1.0))
		else:
			material.set_shader_parameter("coverage", _coverage)

func _variant(base: Material) -> Material:
	if base == null:
		return null
	if _variants.has(base):
		return _variants[base]
	var result: ShaderMaterial
	if base is StandardMaterial3D:
		result = _standard(base)
	elif base is ShaderMaterial and base.shader == COATING:
		result = ShaderMaterial.new()
		result.shader = CUT_COATING
		for parameter: String in ["surface_atlas", "oak_pattern", "style_tint", "style_id"]:
			result.set_shader_parameter(parameter, base.get_shader_parameter(parameter))
	elif base is ShaderMaterial and base.shader in [CONTACT, CROP_CARD, GARDENER_PAINT]:
		result = base.duplicate() as ShaderMaterial
	else:
		# 非家园的未知特殊材质不应被强行转换；该资产需要显式增加适配。
		return base
	result.render_priority = base.render_priority
	_variants[base] = result
	return result

## 当前正式家园 GLB 使用纹理、顶点色、金属度与粗糙度；材质仍由同图集供给。
func _standard(base: StandardMaterial3D) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = SOLID if base.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED else GLASS
	result.set_shader_parameter("base_color", base.albedo_color)
	if base.albedo_texture != null:
		result.set_shader_parameter("color_map", base.albedo_texture)
	if base.roughness_texture != null:
		result.set_shader_parameter("rough_map", base.roughness_texture)
	if base.metallic_texture != null:
		result.set_shader_parameter("metal_map", base.metallic_texture)
	result.set_shader_parameter("rough_channel", _channel(base.roughness_texture_channel))
	result.set_shader_parameter("metal_channel", _channel(base.metallic_texture_channel))
	result.set_shader_parameter("rough_value", base.roughness)
	result.set_shader_parameter("metal_value", base.metallic)
	result.set_shader_parameter("specular_value", base.metallic_specular)
	result.set_shader_parameter("use_vertex_color", base.vertex_color_use_as_albedo)
	result.set_shader_parameter("vertex_color_srgb", base.vertex_color_is_srgb)
	result.set_shader_parameter("uv_scale", base.uv1_scale)
	result.set_shader_parameter("uv_offset", base.uv1_offset)
	if base.emission_enabled:
		result.set_shader_parameter("emission_color", base.emission * base.emission_energy_multiplier)
	return result

static func _channel(channel: int) -> Vector4:
	match channel:
		BaseMaterial3D.TEXTURE_CHANNEL_RED: return Vector4(1, 0, 0, 0)
		BaseMaterial3D.TEXTURE_CHANNEL_GREEN: return Vector4(0, 1, 0, 0)
		BaseMaterial3D.TEXTURE_CHANNEL_BLUE: return Vector4(0, 0, 1, 0)
		BaseMaterial3D.TEXTURE_CHANNEL_ALPHA: return Vector4(0, 0, 0, 1)
		_: return Vector4(0.333333, 0.333333, 0.333333, 0)
