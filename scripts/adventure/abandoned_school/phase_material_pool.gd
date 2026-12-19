## Battle-owned surface material channels. The two phase groups share transition uniforms.
## No CanvasItem instance-uniform allocation, per-sprite material duplication or screen capture.
extends RefCounted

const MIST = preload("res://shaders/adventure/wonderland/phase_mist_body.gdshader")
const EXPOSURE = preload("res://shaders/adventure/wonderland/phase_exposure.gdshader")
const FaceMaterials = preload("res://scripts/adventure/abandoned_school/phase_face_materials.gd")
var faces := FaceMaterials.new()
var _compatible_shaders: Dictionary[int, bool] = {}
var noise: Texture2D
var exposure: ShaderMaterial
var clock: float = 0.0
var unsupported: Dictionary[String, bool] = {}
var _default: Array[ShaderMaterial] = []
var _states: Array[Vector3] = [Vector3.ZERO, Vector3(1.0, 1.0, 0.0)]
## Existing live native materials retain their owner and their dynamic parameters.
var _materials: Dictionary[int, WeakRef] = {}
var _groups: Dictionary[int, int] = {}
## Explicitly shared immutable palette materials receive one stage-local variant per group.
var _variants: Dictionary[String, ShaderMaterial] = {}

func _init() -> void:
	var generator := FastNoiseLite.new()
	generator.seed = 74029
	generator.frequency = 0.043
	generator.fractal_octaves = 3
	noise = ImageTexture.create_from_image(generator.get_seamless_image(128, 128))
	exposure = _make(EXPOSURE)
	for group: int in range(2):
		var body: ShaderMaterial = _make(MIST)
		_default.append(body)
		_track(body, group)

func _make(shader: Shader) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = shader
	result.set_shader_parameter(&"phase_noise", noise)
	return result

func _track(material: ShaderMaterial, group: int) -> bool:
	var identity: int = material.get_instance_id()
	if _groups.has(identity):
		return _groups[identity] == group
	_materials[identity] = weakref(material)
	_groups[identity] = group
	material.set_shader_parameter(&"phase_noise", noise)
	material.set_shader_parameter(&"phase_clock", clock)
	material.set_shader_parameter(&"phase_mist_state", _states[group])
	return true

func strength(group: int, at: float) -> float:
	var state: Vector3 = _states[group]
	return lerpf(state.x, state.y, smoothstep(0.0, 0.25, at - state.z))

func set_mist(group: int, mist: bool) -> void:
	var target: float = 1.0 if mist else 0.0
	if is_equal_approx(_states[group].y, target):
		return
	_states[group] = Vector3(strength(group, clock), target, clock)
	for identity: int in _materials.keys():
		if _groups[identity] != group:
			continue
		var surface := _materials[identity].get_ref() as ShaderMaterial
		if surface != null:
			# 实体组停止更新时钟后，切换时先恢复当前时间，保证渐变仍从原提交时刻开始。
			surface.set_shader_parameter(&"phase_clock", clock)
			surface.set_shader_parameter(&"phase_mist_state", _states[group])

## 原生继承/自定义材质仍是来源。面部变体按原始材质、区域和阵营缓存，不按实例分配。
func bind_surface(part: CanvasItem, group: int) -> bool:
	if not is_instance_valid(part):
		return false
	var source: Array = faces.source_for(part)
	var native: Material = source[0]
	var inherited: bool = source[1]
	var local: Material = source[2]
	var force_local: bool = source[3]
	if native == null:
		native = _default[group]
		inherited = false
		local = native
	if native is ShaderMaterial and native.shader != null and _is_composable(native.shader):
		if native.has_meta(&"shared_static_surface"):
			var key: String = "%d:%d" % [native.get_instance_id(), group]
			if not _variants.has(key):
				var variant := native.duplicate() as ShaderMaterial
				variant.remove_meta(&"shared_static_surface")
				_variants[key] = variant
			native = _variants[key]
			inherited = false
			local = native
		if _track(native, group):
			var selected: ShaderMaterial = faces.apply(part, native, group, inherited, local, force_local)
			_track(selected, group)
			if selected == native:
				if inherited and not force_local:
					part.material = local
					part.use_parent_material = true
				elif part.material != native or part.use_parent_material:
					part.material = native
					part.use_parent_material = false
			_watch_texture(part, group)
			return true
	var key: String = native.resource_path if native != null else ""
	if native is ShaderMaterial and native.shader != null:
		key = native.shader.resource_path
	unsupported[key if not key.is_empty() else "non-composable material"] = true
	return false

## Resolve shader capability once per shader, rather than scanning its source at every animation frame.
func _is_composable(shader: Shader) -> bool:
	var id: int = shader.get_instance_id()
	if not _compatible_shaders.has(id):
		_compatible_shaders[id] = shader == MIST or shader.code.contains("phase_mist.gdshaderinc")
	return _compatible_shaders[id]

## Native texture swaps (blink, damage, atlas page) rebind the same shared profile immediately.
func _watch_texture(part: CanvasItem, group: int) -> void:
	faces.texture_changed(part)
	var refresh: Callable = _on_texture_changed.bind(part, group)
	if part is Sprite2D and not part.texture_changed.is_connected(refresh):
		part.texture_changed.connect(refresh)
	elif part is AnimatedSprite2D and not part.frame_changed.is_connected(refresh):
		part.frame_changed.connect(refresh)

func _on_texture_changed(part: CanvasItem, group: int) -> void:
	if is_instance_valid(part) and faces.texture_changed(part):
		bind_surface(part, group)

## [param group] 对应原有阵营，[param previous] 是上次已推进的表现时间。
## 完全实体化之后着色器直接返回原画，只有最后一次渐变提交和持续迷雾需要时钟。
func _needs_clock(group: int, previous: float) -> bool:
	var state: Vector3 = _states[group] # 起始强度、目标强度、切换时间。
	return state.y > 0.0 or (state.x > 0.0 and previous < state.z + 0.25)

## [param value] 为共享表现时钟；仍同步全部原生材质变体并回收失效引用。
func advance(value: float) -> void:
	var plant_active: bool = _needs_clock(0, clock) # 植物雾化或尚未完成消散。
	var zombie_active: bool = _needs_clock(1, clock) # 僵尸雾化或尚未完成消散。
	clock = value
	faces.synchronize()
	for identity: int in _materials.keys():
		var surface := _materials[identity].get_ref() as ShaderMaterial
		if surface == null:
			_materials.erase(identity)
			_groups.erase(identity)
		elif (plant_active if _groups[identity] == 0 else zombie_active):
			surface.set_shader_parameter(&"phase_clock", clock)

## Restore only the phase feature on native materials; their authored properties are not touched.
func release() -> void:
	faces.release()
	for reference: WeakRef in _materials.values():
		var surface := reference.get_ref() as ShaderMaterial
		if surface != null:
			surface.set_shader_parameter(&"phase_mist_state", Vector3.ZERO)
			surface.set_shader_parameter(&"phase_noise", null)
	_materials.clear()
	_groups.clear()
	_variants.clear()
