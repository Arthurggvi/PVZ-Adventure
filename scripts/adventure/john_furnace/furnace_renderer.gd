extends Sprite2D
## 场景独占的光学管线；不缓存到 Autoload，不读取屏幕，不依赖 Vulkan。
const DISK = preload("res://shaders/adventure/wonderland/john_furnace_disk.gdshader")
const DOWNSAMPLE=preload("res://shaders/adventure/wonderland/furnace_disk_downsample.gdshader")
const DEPOSIT = preload("res://shaders/adventure/wonderland/john_furnace_deposit.gdshader")
const HISTORY = preload("res://shaders/adventure/wonderland/john_furnace_history.gdshader")
const COMPOSITE = preload("res://shaders/adventure/wonderland/john_furnace_composite.gdshader")
@export var platform_texture: Texture2D
@export var lens0: Texture2D
@export var lens1: Texture2D
## Full UV extent of the independently baked, padded secondary-ray tile.
@export var lens1_region:Vector4=Vector4(0.,0.,1.,1.)
@export var disk_field: Texture2D
@export var orbit_lens: Texture2D
var _disk: SubViewport
var _disk_detail:SubViewport
var _deposit: SubViewport
var _history: Array[SubViewport] = []
var _history_materials: Array[ShaderMaterial] = []
var _disk_material: ShaderMaterial
var _deposit_material: ShaderMaterial
var _composite: ShaderMaterial
var _read_index := 0
var _first := true
var _low := false
var _clock := 0.0
var _next_update := 0.0
var _last_frame := 0.0
var _samples := 8
var _width := 640
var _pool := 720
var _base_count := 460
## 默认空；仅显式剖析时统计CPU提交，不改变三RT调度。
var _profile: Node
## 保留原固定池，只改变实际绘制前缀，既有INSTANCE_ID与样本编号不变。
var _deposit_mesh: MultiMesh
## 仅同场AB诊断强制全池，默认省略确定为零的额外密度组。
var _full_pool_diagnostic: bool = false
## 上次提交的可见实例数，避免重复设置渲染状态；-1表示首次尚未提交。
var _deposit_visible: int = -1
var cinematic_budget: bool = false
## 固定尺寸，无逐帧分配。兼容档仍保留真实余辉。
func _ready() -> void:
	_full_pool_diagnostic = "--furnace-full-pool" in OS.get_cmdline_user_args()
	_low = OS.has_feature("mobile") or Global.config_service.optional_rendering_disabled
	if _low:
		_width = 384
		_samples = 6
		_pool = 460
		_base_count = 300
	# Device class controls trails, not core clarity. Choose once per battle
	# from the real drawable size; explicit compatibility mode caps the core.
	var reduced:bool=Global.config_service.optional_rendering_disabled
	var window:Vector2=Vector2(get_window().size)
	var physical_scale:float=minf(window.x/1066.,window.y/600.)
	var detail_width:int=1152 if reduced or physical_scale<1.05 else 1536
	_disk_detail=_make_viewport(Vector2i(detail_width,detail_width/2),true)
	_disk = _make_viewport(Vector2i(512, 256) if _low else Vector2i(768, 384), true)
	_disk_detail.name=&"DiskDetail";_disk.name=&"DiskLighting"
	_disk_material = _make_material(DISK)
	_disk_material.set_shader_parameter("lens0", lens0)
	_disk_material.set_shader_parameter("lens1", lens1)
	_disk_material.set_shader_parameter("lens1_region",lens1_region)
	_disk_material.set_shader_parameter("disk_field", disk_field)
	_add_rect(_disk_detail,_disk_material)
	var illumination:ShaderMaterial=_make_material(DOWNSAMPLE)
	illumination.set_shader_parameter("full_disk",_disk_detail.get_texture())
	_add_rect(_disk,illumination)
	_deposit = _make_viewport(Vector2i(_width, _width), false)
	var clear_rect := ColorRect.new()
	clear_rect.color = Color.BLACK
	clear_rect.size = Vector2(_deposit.size)
	_deposit.add_child(clear_rect)
	_deposit_material = _make_material(DEPOSIT)
	_deposit_material.set_shader_parameter("orbit_lens", orbit_lens)
	_deposit_material.set_shader_parameter("samples", _samples)
	_deposit_material.set_shader_parameter("base_count", _base_count)
	_deposit_material.set_shader_parameter("view_width", float(_width))
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.mesh = mesh
	mm.instance_count = _pool * _samples * 2
	_deposit_mesh = mm
	mm.custom_aabb = AABB(Vector3(-20, -20, -1), Vector3(_width+40, _width+40, 2))
	var matrices := PackedFloat32Array([1.,0.,0.,0.,0.,1.,0.,0.]) # 二维单位矩阵，两个四浮点行。
	while matrices.size() < mm.instance_count * 8: # 按原实例顺序倍增连续单位矩阵。
		matrices.append_array(matrices.slice(0, mini(matrices.size(), mm.instance_count * 8 - matrices.size())))
	mm.buffer = matrices
	var batch := MultiMeshInstance2D.new()
	batch.multimesh = mm
	batch.material = _deposit_material
	_deposit.add_child(batch)
	for i in range(2):
		var vp := _make_viewport(Vector2i(_width,_width), false)
		var mat := _make_material(HISTORY)
		mat.set_shader_parameter("deposit_frame", _deposit.get_texture())
		_add_rect(vp,mat)
		_history.append(vp)
		_history_materials.append(mat)
	_composite = _make_material(COMPOSITE)
	_composite.set_shader_parameter("platform",platform_texture)
	_composite.set_shader_parameter("disk",_disk.get_texture())
	_composite.set_shader_parameter("disk_detail",_disk_detail.get_texture())
	_composite.set_shader_parameter("disk_detail_enabled",true)
	_composite.set_shader_parameter("optical",_history[0].get_texture())
	material = _composite
func _make_viewport(dim: Vector2i, transparent: bool) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = dim
	vp.disable_3d = true
	vp.transparent_bg = transparent
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	return vp
func _make_material(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat
func _add_rect(vp: SubViewport, mat: ShaderMaterial) -> void:
	var rect := ColorRect.new()
	rect.size = Vector2(vp.size)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = mat
	vp.add_child(rect)
## 每 30 Hz 刷新光场（低档 24 Hz），场景合成随显示刷新；时间积分以秒为单位。
func advance(t: float, age: float, strength: float, flash: float, after: float, levels: Vector4, speed: float, density: float, delta: float, shift: Vector2, collapse_age: Vector2) -> void:
	if _composite == null:
		return
	var started: int = Time.get_ticks_usec() if _profile != null else 0 # 不含渲染线程/GPU执行时间。
	_clock += delta * speed
	var failure := clampf((levels.x+levels.y+levels.z+levels.w)*0.25,0.0,1.0)
	_composite.set_shader_parameter("elapsed",t)
	_composite.set_shader_parameter("event_age",age)
	_composite.set_shader_parameter("flash",flash)
	_composite.set_shader_parameter("after_flash",after)
	_composite.set_shader_parameter("failure",failure)
	_composite.set_shader_parameter("levels",levels)
	_composite.set_shader_parameter("collapse_age",collapse_age)
	_composite.set_shader_parameter("view_shift",shift)
	if not _first and t < _next_update:
		if _profile != null: _profile.call("renderer", Time.get_ticks_usec() - started, false)
		return
	var step := clampf(t-_last_frame,0.001,0.10) if not _first else 0.033333
	_last_frame = t
	# Optical persistence is integrated over the real interval; actor motion and composite remain full rate.
	var hz: float = (18.0 if _low else 24.0) if cinematic_budget else (24.0 if _low else 30.0)
	_next_update = t + 1.0/hz - 0.001
	_disk_material.set_shader_parameter("elapsed",t)
	_disk_material.set_shader_parameter("event_age",age)
	_disk_material.set_shader_parameter("event_strength",strength)
	_disk_material.set_shader_parameter("failure",failure)
	_disk_detail.render_target_update_mode=SubViewport.UPDATE_ONCE
	_disk.render_target_update_mode = SubViewport.UPDATE_ONCE
	_deposit_material.set_shader_parameter("elapsed",t)
	_deposit_material.set_shader_parameter("orbital_clock",_clock)
	_deposit_material.set_shader_parameter("interval",step)
	_deposit_material.set_shader_parameter("velocity_gain",speed)
	_deposit_material.set_shader_parameter("event_age",age)
	_deposit_material.set_shader_parameter("event_strength",strength)
	_deposit_material.set_shader_parameter("density_gain",density)
	_deposit_material.set_shader_parameter("view_shift",shift)
	# 额外组出生区间为 [-1.05,-0.1)，最长寿命小于1.9秒，历史采样延迟不超过0.1秒。
	# 区间外全部额外样本严格为零；保留原始实例编号、密度及完整池诊断入口。
	var event_has_energy: bool = density > 1.0 and age > -1.05 and age < 1.9
	var visible_count: int = (_pool if _full_pool_diagnostic or event_has_energy else _base_count) * _samples * 2 # 只提交可能具有曝光的组。
	if visible_count != _deposit_visible:
		_deposit_mesh.visible_instance_count = visible_count
		_deposit_visible = visible_count
	_deposit.render_target_update_mode = SubViewport.UPDATE_ONCE
	var write_index := 1-_read_index
	# 解除上一目标的反向引用，禁止两张历史纹理形成循环依赖。
	_history_materials[_read_index].set_shader_parameter("previous_frame",null)
	var mat := _history_materials[write_index]
	mat.set_shader_parameter("previous_frame",_history[_read_index].get_texture())
	mat.set_shader_parameter("reset_history",_first)
	mat.set_shader_parameter("interval",step)
	_history[write_index].render_target_update_mode = SubViewport.UPDATE_ONCE
	_composite.set_shader_parameter("optical",_history[write_index].get_texture())
	_read_index = write_index
	_first = false
	if _profile != null: _profile.call("renderer", Time.get_ticks_usec() - started, true, _deposit_visible)
func reset_clock() -> void:
	_first = true
	_clock = 0.0
	_next_update = 0.0
	_last_frame = 0.0
## 仅返回确定的颜色目标预算，不冒充驱动实际 VRAM。
func target_bytes() -> int:
	return (_width*_width*3+_disk.size.x*_disk.size.y+_disk_detail.size.x*_disk_detail.size.y)*4
## [param feet] 两个真实世界接触点；其它参数供盘面解析光源使用。
func set_john_visual(feet:Vector4,contact:float,light:Vector4,wake:Vector2,shock:Vector4)->void:
	if _composite==null:return
	_composite.set_shader_parameter("john_feet",feet)
	_composite.set_shader_parameter("john_contact",contact)
	_composite.set_shader_parameter("john_light",light)
	_composite.set_shader_parameter("john_wake",wake)
	_composite.set_shader_parameter("john_shock",shock)
