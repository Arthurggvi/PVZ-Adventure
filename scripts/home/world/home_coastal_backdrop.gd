## 正式家园周边的镇街布景。地形、屋檐、薄雾和天空共用室内日周期。
extends Node3D

## 镇街地形与道具共用着色器，接收原有阳光。
const GROUND = preload("res://shaders/home/coastal_ground.gdshader")
## 以世界方向读取的天空盒。
const SKY = preload("res://shaders/home/coastal_sky.gdshader")
## 单张微缩草地漫反射纹理，地形几何和其他道具保持顶点着色。
const TURF = preload("res://assets/home/models/backdrop/coastal_turf.png")
## 正式日周期提供线性 RGB。用人眼亮度权重提取夜间比例。
const LUMINANCE := Vector3(.2126, .7152, .0722)

## 本场景内的地坪材质，网格和贴图引用仍然共享。
var _ground := ShaderMaterial.new()
## 中景道具和近处的低矮草丛同用原材质响应。
var _props := ShaderMaterial.new()
## 当前天空盒材质。
var _sky := ShaderMaterial.new()
## 镜头推拉和家具编辑都会减弱布景的纹理对比。
var _camera_detail := 1.0
## 抽屉展开程度，0 为正常观察，1 为完整编辑态。
var _editor_amount := 0.0
## 已提交给渲染器的景物细节倍率。
var _shown_detail := -1.0
## 裁剪远端也随房间包络变化，雾层先于实际远裁面融入天空。
var _shown_far := -1.0
## 编辑状态改变由一次短补间完成。
var _editor_fade: Tween
## 与原有家具镜头共享世界位置，避免布景随镜头或房间重置。
@onready var _camera: HomeCamera = $"../CameraRig"
## 使用已经提交给室内自然光的同一个日周期。
@onready var _daylight: Node = $"../Daylight"

## 在展示首帧前装配景物，试铺舞台没有这个节点。
func _ready() -> void:
	_ground.shader = GROUND
	_ground.set_shader_parameter(&"turf_albedo", TURF)
	_ground.set_shader_parameter(&"use_turf", true)
	_ground.set_shader_parameter(&"palette_value", .75) # 晴昼时保持木地板和街面之间的明暗层次。
	_props.shader = GROUND
	_props.set_shader_parameter(&"palette_value", .88)
	_sky.shader = SKY
	for mesh: MeshInstance3D in $Terrain.find_children("*", "MeshInstance3D", true, false): # 批量网格属性由美术分组决定。
		mesh.material_override = _ground if mesh.name in [&"Ground", &"Walkway"] else _props
		if mesh.name != &"Verge":
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sky := Sky.new() # 场景实例独享参数，室内继续使用已有显式环境光。
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.sky_material = _sky
	var environment: Environment = $"../WorldEnvironment".environment # 舞台资源已经按场景实例独立。
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED # 沿用原室内的显式布光，远天保持独立曝光。
	_daylight.light_sample_changed.connect(_apply_sample)
	if not _daylight.clock.values.is_empty():
		_apply_sample(_daylight.clock.values)
	_camera.ground_orbit_min_pitch = .46 # 低机位仍俯看街道，宽景上缘收在树冠与屋檐附近。
	_camera.max_room_zoom = 1.55 # 总览由全部已开放房间拟合，拉远保留街区尺度。
	_camera.pose_changed.connect(_on_camera_pose)
	_on_camera_pose(_camera.camera.global_position)

## [param active] 决定家具操作中的布景退让强度。
func set_editing(active: bool) -> void:
	if _editor_fade != null:
		_editor_fade.kill()
	var target := 1.0 if active else 0.0 # 快速开合时从当前亮度继续。
	_editor_fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_editor_fade.tween_method(_set_editor_amount, _editor_amount, target, .27)

## 随 [param eye] 到实际取景中心的距离柔和改变细节强度。
func _on_camera_pose(eye: Vector3) -> void:
	var distance := eye.distance_to(_camera.rendered_center()) # 按米计算，横竖屏使用同一逻辑。
	_camera_detail = lerpf(.48, 1.0, smoothstep(5.5, 17.5, distance))
	_update_detail()
	var far_depth := _camera.camera.far # 与真正的投影远面一致。
	if not is_equal_approx(far_depth, _shown_far):
		_shown_far = far_depth
		_ground.set_shader_parameter(&"far_depth", far_depth)
		_props.set_shader_parameter(&"far_depth", far_depth)

## [param amount] 直接来自编辑抽屉的短补间。
func _set_editor_amount(amount: float) -> void:
	_editor_amount = amount
	_update_detail()

## 接近时弱化外部纹理，雾色仍来自当前天际。
func _update_detail() -> void:
	var detail := _camera_detail * lerpf(1.0, .56, _editor_amount) # 进出抽屉与推拉可以连续叠加。
	if is_equal_approx(_shown_detail, detail):
		return
	_shown_detail = detail
	for material: ShaderMaterial in [_ground, _props]: # 此倍率仅影响场景外缘的材质。
		material.set_shader_parameter(&"scenery_detail", detail)

## 用室内已经显示的 [param sample] 改变天空与镇街薄雾。
func _apply_sample(sample: Dictionary) -> void:
	var ambient: Vector3 = sample.ambient_rgb # 主菜单原有的环境光谱。
	var luminance := ambient.dot(LUMINANCE) # 用时段原始亮度控制空气色调。
	var night := 1.0 - smoothstep(.096, .283, luminance) # 低照度时逐渐转入夜色。
	var key_spectrum: Vector3 = sample.key_rgb # 日出和日落的直射颜色更偏橘红。
	var warm := smoothstep(.12, .48, key_spectrum.x - key_spectrum.z) * (1.0 - smoothstep(.29, .54, luminance)) # 低角度暖光染暖镇街薄雾。
	var horizon := Color("#89978c").lerp(Color("#b99a82"), warm * .68) # 远处的树线逐渐融入带灰的天际色。
	horizon = horizon.lerp(_display_color(sample.sky_horizon), .44)
	horizon = horizon.lerp(Color("#24343f"), night * .82)
	var zenith := Color("#526f8d").lerp(Color("#584971"), warm * .82) # 余光只染地平附近，天顶逐步转为蓝紫。
	zenith = zenith.lerp(_display_color(sample.sky_top), .58)
	zenith = zenith.lerp(Color("#101c31"), night * .74)
	var clouds := _display_color(sample.cloud_color).lerp(Color("#60728a"), night * .44) # 云层与天际使用同一时间样本。
	_sky.set_shader_parameter(&"zenith_color", zenith)
	_sky.set_shader_parameter(&"horizon_color", horizon)
	_sky.set_shader_parameter(&"cloud_color", clouds)
	_sky.set_shader_parameter(&"light_color", _display_color(key_spectrum))
	_sky.set_shader_parameter(&"light_direction", sample.light_direction)
	_sky.set_shader_parameter(&"night_amount", night)
	for material: ShaderMaterial in [_ground, _props]: # 镇街的空气透视接到天空的缘色。
		material.set_shader_parameter(&"haze_color", horizon)

## 把主菜单线性的 [param spectrum] 转为材质 source_color 所需的颜色。
static func _display_color(spectrum: Vector3) -> Color:
	return Color(spectrum.x, spectrum.y, spectrum.z).linear_to_srgb()
