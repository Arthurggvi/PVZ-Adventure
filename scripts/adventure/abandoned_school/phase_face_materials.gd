## Stage-local composable face material variants. Native material identity remains authoritative.
## Cached by source + face geometry + phase channel, never by actor or species.
extends RefCounted

const SourceRegion = preload("res://scripts/battle/texture_source_region.gd")

const Geometry = preload("res://scripts/adventure/abandoned_school/phase_face_geometry.gd")

class Binding:
	var part: WeakRef
	var base: ShaderMaterial
	var variant: WeakRef
	var inherited: bool
	var local: Material
	var profile_key: String

class VariantEntry:
	var material: WeakRef
	var source: WeakRef
	var native_uniforms: PackedStringArray = []
	var proxy: WeakRef
	var layout: Vector4 = Vector4(1, 1, 0, 0)
	var layout_dirty: bool = false

var geometry := Geometry.new()
var _bindings: Dictionary[int, Binding] = {}
var _variants: Dictionary[String, VariantEntry] = {}
var _uniform_names: Dictionary[int, PackedStringArray] = {}
var _sweep: int = 0
var _watch_keys: Dictionary[int, int] = {}

## 原生继承或直接写材质之后重新计算有效来源，不把我们自己的变体当作源材质。
func source_for(part: CanvasItem) -> Array:
	var binding: Binding = _bindings.get(part.get_instance_id())
	var inherited: bool = part.use_parent_material
	var local: Material = part.material
	if binding != null and not inherited and local == binding.variant.get_ref():
		inherited = binding.inherited
		local = binding.local
		if not inherited:
			return [binding.base, false, local, false]
	if not inherited:
		return [local, false, local, false]
	var effective: CanvasItem = part.get_parent() as CanvasItem
	while effective != null and effective.use_parent_material and effective.get_parent() is CanvasItem:
		effective = effective.get_parent() as CanvasItem
	if effective == null:
		return [null, true, local, false]
	var parent_binding: Binding = _bindings.get(effective.get_instance_id())
	# A face variant is never inherited by a neighboring non-face body part.
	if parent_binding != null and effective.material == parent_binding.variant.get_ref():
		var source: Array = source_for(effective)
		return [source[0], true, local, true]
	return [effective.material, true, local, false]

func _texture(part: CanvasItem) -> Texture2D:
	if part is Sprite2D:
		return part.texture
	if part is AnimatedSprite2D and part.sprite_frames != null:
		if part.sprite_frames.has_animation(part.animation):
			return part.sprite_frames.get_frame_texture(part.animation, part.frame)
	return null

## Material metadata derives from original artwork, not current animation node names.
func apply(part: CanvasItem, base: ShaderMaterial, group: int, inherited: bool, local: Material, force_local: bool) -> ShaderMaterial:
	var id: int = part.get_instance_id()
	var texture: Texture2D = _texture(part)
	var profile: Geometry.Profile = geometry.profile_for(texture)
	if profile == null:
		if force_local:
			_remember(part, base, base, inherited, local, "")
		elif _bindings.has(id):
			_bindings.erase(id)
			part.material = local if inherited else base
			part.use_parent_material = inherited
		return base
	var geometry_key: String = profile.key if profile.mask != null else str(profile.region)
	var proxy: bool = texture.has_meta(SourceRegion.META)
	if proxy:
		geometry_key += ":proxy:%d" % texture.get_instance_id()
	var key: String = "%d:%d:%s" % [base.get_instance_id(), group, geometry_key]
	var entry: VariantEntry = _variants.get(key)
	var variant: ShaderMaterial = entry.material.get_ref() as ShaderMaterial if entry != null else null
	if variant == null:
		if entry != null:
			_retire_variant(key)
		variant = base.duplicate() as ShaderMaterial
		variant.resource_local_to_scene = false
		variant.set_shader_parameter(&"phase_face_region", profile.region)
		variant.set_shader_parameter(&"phase_face_mask_enabled", profile.mask != null)
		if profile.mask != null:
			variant.set_shader_parameter(&"phase_face_mask", profile.mask)
		entry = VariantEntry.new()
		entry.material = weakref(variant)
		entry.source = weakref(base)
		entry.native_uniforms = _native_parameters(base.shader)
		_variants[key] = entry
		if proxy:
			entry.proxy = weakref(texture)
			texture.changed.connect(_layout_changed.bind(key))
			_update_layout(key)
	_remember(part, base, variant, inherited, local, profile.key)
	return variant

func _remember(part: CanvasItem, base: ShaderMaterial, variant: ShaderMaterial, inherited: bool, local: Material, profile_key: String) -> void:
	var id: int = part.get_instance_id()
	var old: Binding = _bindings.get(id)
	if old == null or old.variant.get_ref() != variant or old.inherited != inherited or part.use_parent_material or part.material != variant:
		var binding := Binding.new()
		binding.part = weakref(part)
		binding.base = base
		binding.variant = weakref(variant)
		binding.inherited = inherited
		binding.local = local
		binding.profile_key = profile_key
		_bindings[id] = binding
		part.material = variant
		part.use_parent_material = false

## Same native atlas page: a frame/part swap changes UV, not the material or coverage table.
func texture_changed(part: CanvasItem) -> bool:
	var texture: Texture2D = _texture(part)
	var key: int = 0
	if texture != null:
		if texture is AtlasTexture and not texture.has_meta(SourceRegion.META) and texture.atlas != null:
			key = texture.atlas.get_instance_id()
		else:
			key = texture.get_instance_id()
	var id: int = part.get_instance_id()
	if _watch_keys.get(id, -1) == key:
		return false
	_watch_keys[id] = key
	return true

## A packed proxy is shared by all instances using this appearance. Layout updates
## change the cached material once; no per-actor rebind, no disabling the native atlas.
func _layout_changed(key: String) -> void:
	var entry: VariantEntry = _variants.get(key)
	if entry == null or entry.layout_dirty:
		return
	entry.layout_dirty = true
	_update_layout.call_deferred(key)

func _update_layout(key: String) -> void:
	var entry: VariantEntry = _variants.get(key)
	if entry == null:
		return
	entry.layout_dirty = false
	if entry.proxy == null:
		return
	var proxy := entry.proxy.get_ref() as Texture2D
	var variant := entry.material.get_ref() as ShaderMaterial
	if proxy == null or variant == null:
		return
	var mapping: Vector4 = SourceRegion.uv_mapping(proxy)
	if not mapping.is_equal_approx(entry.layout):
		entry.layout = mapping
		variant.set_shader_parameter(&"phase_face_uv_map", mapping)

func _retire_variant(key: String) -> void:
	var entry: VariantEntry = _variants.get(key)
	if entry != null and entry.proxy != null:
		var texture := entry.proxy.get_ref() as Texture2D
		var callback: Callable = _layout_changed.bind(key)
		if texture != null and texture.changed.is_connected(callback):
			texture.changed.disconnect(callback)
	_variants.erase(key)

func release() -> void:
	for key: String in _variants.keys():
		_retire_variant(key)
	_bindings.clear()
	_uniform_names.clear()
	_watch_keys.clear()

## Only the source's authored uniforms are copied; phase clock and face geometry are not overwritten.
func _native_parameters(shader: Shader) -> PackedStringArray:
	var id: int = shader.get_instance_id()
	if _uniform_names.has(id):
		return _uniform_names[id]
	var names := PackedStringArray()
	for descriptor: Dictionary in shader.get_shader_uniform_list():
		var name: String = str(descriptor.get("name", ""))
		if not name.is_empty() and not name.begins_with("phase_"):
			names.append(name)
	_uniform_names[id] = names
	return names

## Called by the existing shared 30 Hz presentation tick, not an additional actor process.
func synchronize() -> void:
	for key: String in _variants.keys():
		var entry: VariantEntry = _variants[key]
		var variant := entry.material.get_ref() as ShaderMaterial
		var source := entry.source.get_ref() as ShaderMaterial
		if variant == null or source == null:
			_retire_variant(key)
			continue
		for name: String in entry.native_uniforms:
			var value: Variant = source.get_shader_parameter(name)
			if variant.get_shader_parameter(name) != value:
				variant.set_shader_parameter(name, value)
	_sweep += 1
	if _sweep % 30 == 0:
		for id: int in _bindings.keys():
			if _bindings[id].part.get_ref() == null:
				_bindings.erase(id)
		for id: int in _watch_keys.keys():
			if not is_instance_id_valid(id):
				_watch_keys.erase(id)

func bound_count(group: int, actors: Array) -> int:
	var count: int = 0
	for entry: RefCounted in actors:
		if entry.group != group:
			continue
		for part: WeakRef in entry.parts:
			var node := part.get_ref() as CanvasItem
			if is_instance_valid(node) and node.is_visible_in_tree() and _bindings.has(node.get_instance_id()) and not _bindings[node.get_instance_id()].profile_key.is_empty():
				count += 1
	return count
