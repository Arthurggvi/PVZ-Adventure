## 封板园丁的骨骼、表情和绘制材质。每个场景实例独立播放及擦除泪痕。
class_name HomeCharacterVisual
extends Node3D

## 单次啜泣与擦泪全部演完，可以恢复生活行为。
signal cry_finished

## 供手动预览或演出使用的静态表情。
enum FaceExpression { NORMAL, CRYING }

## 在家园灯光下显示服装原色、睫毛及泪痕的统一材质。
const PAINT := preload("res://shaders/home/character/gardener_paint.gdshader")
## 以投影包络的像素直径判断服装细节；极近景恢复导入器默认 LOD。
const OUTFIT_FAR_PIXELS := 80.0
const OUTFIT_NEAR_PIXELS := 370.0
const OUTFIT_HYSTERESIS := 12.0
const OUTFIT_DIAMETER := 1.2
## 在封板动作之后求解家具的实际支点和手掌接触。
const FurniturePose = preload("res://scripts/home/character/home_furniture_pose.gd")

## 手动指定表情，正常状态使用动作中原有的表情变化。
@export var expression := FaceExpression.NORMAL:
	set(value):
		expression = value
		if is_node_ready():
			_update_face()

## 实例内的动画播放器，位移动画均在原地播放。
@onready var animation_player: AnimationPlayer = $Model/AnimationPlayer
## 与面部变形同步导出的三条连续曲线，分别为啜泣、泪长、擦泪。
@onready var _control := $Model.find_child("ExpressionControl", true, false) as Node3D
## 当前实例使用的 Shipa 骨架，家具目标从外观局部坐标换算到这里。
@onready var _skeleton := $Model.find_children("*", "Skeleton3D", true, false).front() as Skeleton3D
## 第一次使用家具时才安装。普通待机与行走期间禁用。
var _furniture: FurniturePose
## 只有当前角色的脸需要逐帧写入表情参数。
var _face_material: ShaderMaterial
## 避免待机或走路时重复更新相同的材质参数。
var _last_weights := Vector3(-1.0, -1.0, -1.0)
## 只保存无面部形变的服装网格；LOD 切换交由渲染器，绝不替换骨架或材质。
var _outfit_meshes: Array[MeshInstance3D] = []
var _outfit_bias := 1.0


## 从导入的 GLB 取得服装和脸部图集，安装动作循环并进入待机。
func _ready() -> void:
	for child in $Model.find_children("*", "MeshInstance3D", true, false): # 逐个处理本实例的服装与脸部蒙皮。
		# 两个蒙皮网格使用各自的烘焙图；面部网格同时携带表情变形。
		var part := child as MeshInstance3D
		var is_face := part.get_blend_shape_count() > 0 # 脸部含表情形变，可独立安装角色的泪痕着色器。
		if not is_face:
			_outfit_meshes.append(part)
		for surface in part.mesh.get_surface_count(): # 给当前网格的每个表面保留原色图集。
			# GLB 内嵌的原色图由导入器解析，Godot 端只替换着色方式。
			var source := part.get_active_material(surface) as BaseMaterial3D
			var painted := ShaderMaterial.new() # 着色参数只属于当前住户。
			painted.shader = PAINT
			painted.set_shader_parameter("paint", source.albedo_texture)
			painted.set_shader_parameter("is_face", is_face)
			part.set_surface_override_material(surface, painted)
			if is_face:
				_face_material = painted
	for clip in [&"Idle", &"Walk"]: # 生活动作共享首尾相接的播放方式。
		# 两个生活动作首尾相接，受击反应单次播放。
		animation_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	animation_player.animation_finished.connect(_on_finished)
	_update_face()
	play_idle()


## 读取封板动作同帧的表情取值。
func _process(_delta: float) -> void:
	_update_face()
	_update_outfit_lod()


## 以当前相机的投影尺寸选择质量偏置，不依赖房间模式，也不改动画/阴影的更新频率。
func _update_outfit_lod() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not is_visible_in_tree():
		return
	var center := global_position + Vector3.UP * (OUTFIT_DIAMETER * .5)
	if camera.is_position_behind(center):
		return
	var up := camera.get_camera_transform().basis.y * (OUTFIT_DIAMETER * .5)
	var pixels := camera.unproject_position(center - up).distance_to(camera.unproject_position(center + up))
	var bias := outfit_lod_bias(pixels, _outfit_bias)
	if bias == _outfit_bias:
		return
	_outfit_bias = bias
	for part in _outfit_meshes:
		part.lod_bias = bias


## 滞回区避免在镜头轻微移动时反复改变偏置；脸部始终使用原生默认值。
static func outfit_lod_bias(pixels: float, previous: float) -> float:
	var far_limit := OUTFIT_FAR_PIXELS + OUTFIT_HYSTERESIS if previous == .25 else OUTFIT_FAR_PIXELS
	var near_limit := OUTFIT_NEAR_PIXELS - OUTFIT_HYSTERESIS if previous == 1.0 else OUTFIT_NEAR_PIXELS
	if pixels <= far_limit:
		return .25
	if pixels >= near_limit:
		return 1.0
	return .5


## 设置静态哭脸或在原有步态中恢复中性表情。
func _update_face() -> void:
	# 手动预览时完整显示泪痕；平时随动画逐渐落泪和擦拭。
	var weights := Vector3(1.0, 1.0, 0.0) if expression == FaceExpression.CRYING else _control.position
	if not weights.is_equal_approx(_last_weights):
		_face_material.set_shader_parameter("expression_weights", weights)
		_last_weights = weights


## 进入循环待机。
func play_idle() -> void:
	_play(&"Idle")


## 进入循环步行，将前移距离留给导航。
func play_walk() -> void:
	clear_furniture_pose()
	_play(&"Walk")


## 播放一次完整的啜泣与擦泪动作。
func play_cry() -> void:
	clear_furniture_pose()
	_play(&"Cry")


## 以 [param weight] 从原动作进入或离开 [param kind]，范围为零至一。
## [param phase] 是进入后经过的秒数。[param target_local] 是外观局部的座面、床面、掌触面、土面或屏幕点。
func set_furniture_pose(kind: StringName, weight: float, phase: float, target_local: Vector3) -> void:
	if weight <= 0.0 or not target_local.is_finite():
		clear_furniture_pose()
		return
	if _furniture == null:
		_furniture = FurniturePose.new()
		_furniture.name = &"FurniturePose"
		_skeleton.add_child(_furniture)
		_skeleton.move_child(_furniture, 0)
	_furniture.sample(kind, clampf(weight, 0.0, 1.0), maxf(phase, 0.0), _skeleton.to_local(to_global(target_local)))


## 归还骨骼控制并立即收起手里的道具，可安全重复调用。
func clear_furniture_pose() -> void:
	if _furniture != null and _furniture.active:
		_furniture.clear_pose()


## 返回家具动作本帧实际的 [param landmark] 世界点，可取 chest、support、palm 或 spout。未求值时返回无穷。
func furniture_world_point(landmark: StringName) -> Vector3:
	if _furniture != null and _furniture.active and _furniture.points.has(landmark):
		return _skeleton.to_global(_furniture.points[landmark])
	return Vector3.INF


## 平滑过渡到 [param clip]，重复的状态请求保留当前播放进度。
func _play(clip: StringName) -> void:
	if animation_player.current_animation != clip:
		animation_player.play(clip, 0.12)


## [param clip] 为自然播放结束的动作名；受击结束后通知生活行为恢复。
func _on_finished(clip: StringName) -> void:
	if clip == &"Cry":
		cry_finished.emit()
