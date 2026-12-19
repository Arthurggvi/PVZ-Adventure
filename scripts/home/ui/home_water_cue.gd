## 锚定在花盆内的缺水气泡。绘制受世界深度遮挡，短点由家园原手势路由处理。
extends Node3D
class_name HomeWaterCue

## 四边形大小为逻辑像素，周边包含柔和阴影的留白。
const PIXEL_SIZE := Vector2(56.0, 58.0)
## 拉远时仍在盆身和点击热区之间保留一小段屏幕距离。
const SCREEN_LIFT := 20.0
## 短点使用围绕真实锚点投影的圆，单位为逻辑像素。
const HIT_RADIUS := 25.0
## 气泡共用贴近家园主题的程序化材质，不引入纹理。
const CUE_SHADER = preload("res://shaders/home/water_cue.gdshader")

## 所有气泡共享一份只用于生成裁剪空间四边形的网格。
static var _quad: QuadMesh
## 气泡的透明度独立动画，着色器由所有材质共同持有。
var _material: ShaderMaterial
## 渲染节点不生成任何物理碰撞体。
var _mesh: MeshInstance3D
## 点击使用的家园相机，锚点随花盆移动由三维节点树处理。
var _camera: Camera3D
## 只在视口逻辑尺寸发生变化时换算屏幕大小。
var _viewport: Viewport
## 入场或退场的单次动画，静止时不进行脚本逐帧更新。
var _motion: Tween
## 当前入场比例，也是渐隐时的透明度起点。
var _reveal := 0.0
## 开始退场时立即停止被点击，避免重复浇水。
var _retiring := false

## 使用 [param camera] 的视锥和逻辑视口判定点击，可在入树前或入树后调用。
func configure(camera: Camera3D) -> void:
	if is_instance_valid(_viewport) and _viewport.size_changed.is_connected(_sync_extent):
		_viewport.size_changed.disconnect(_sync_extent)
	_camera = camera
	_viewport = camera.get_viewport() if is_instance_valid(camera) and camera.is_inside_tree() else null
	if is_instance_valid(_viewport):
		_viewport.size_changed.connect(_sync_extent)
	_sync_extent()

## 初始化单一渲染面，随后仅播放一次微缩渐入。
func _ready() -> void:
	if _quad == null:
		_quad = QuadMesh.new()
	_material = ShaderMaterial.new()
	_material.shader = CUE_SHADER
	_material.set_shader_parameter(&"pixel_extent", PIXEL_SIZE)
	_mesh = MeshInstance3D.new()
	_mesh.mesh = _quad
	_mesh.material_override = _material
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.extra_cull_margin = .6
	add_child(_mesh)
	_sync_extent()
	_set_reveal(0.0)
	_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_method(_set_reveal, 0.0, 1.0, .20)

## 检查 [param screen] 是否命中气泡的实际投影。房间或家具遮挡由调用方在世界中核对。
func contains(screen: Vector2) -> bool:
	if _retiring or _reveal < .32 or not is_visible_in_tree() or not is_instance_valid(_camera) or not is_instance_valid(_viewport):
		return false
	if _viewport.get_camera_3d() != _camera or not _camera.is_position_in_frustum(global_position):
		return false
	var anchor := screen_center() # 与着色器相同的中心，单位为视口逻辑像素。
	var frame := _viewport.get_visible_rect() # 视口之外的气泡及手势均不可命中。
	return frame.has_point(anchor) and frame.has_point(screen) and anchor.distance_squared_to(screen) <= HIT_RADIUS * HIT_RADIUS

## 返回已绑定相机下的气泡中心，保留与着色器相同的额外上移。
func screen_center() -> Vector2:
	return _camera.unproject_position(global_position) - Vector2(0.0, SCREEN_LIFT)

## 停止接收新的短点，淡出后释放渲染面。重复调用无副作用。
func retire() -> void:
	if _retiring:
		return
	_retiring = true
	if not is_inside_tree() or not is_instance_valid(_mesh):
		queue_free()
		return
	if is_instance_valid(_motion):
		_motion.kill()
	_motion = create_tween()
	_motion.tween_method(_set_reveal, _reveal, 0.0, .14)
	_motion.tween_callback(queue_free)

## [param reveal] 只影响绘制，中心深度与点击锚点不因动画偏移。
func _set_reveal(reveal: float) -> void:
	_reveal = reveal
	_material.set_shader_parameter(&"reveal", reveal)

## 按相机的逻辑视口把固定大小转换为裁剪空间尺度。
func _sync_extent() -> void:
	if not is_instance_valid(_mesh):
		return
	_mesh.visible = is_instance_valid(_viewport)
	if not _mesh.visible:
		return
	var size := _viewport.get_visible_rect().size # 与 HomeInput 的屏幕坐标处在同一逻辑空间。
	if size.x > 0.0 and size.y > 0.0:
		_material.set_shader_parameter(&"clip_extent", 2.0 * PIXEL_SIZE / size)
		_material.set_shader_parameter(&"clip_lift", 2.0 * SCREEN_LIFT / size.y)
