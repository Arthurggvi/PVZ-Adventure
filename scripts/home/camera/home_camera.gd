## 家园室内的低畸变透视轨道相机，缩放通过实际推拉镜头完成。
extends Node3D
class_name HomeCamera

## 顺序保留既有近景与交互状态。
enum Mode { OVERVIEW, FOCUS, INTERACTION, EDITING, ROOM, FOLLOW }

## 发出实际经过界面偏移后的相机位置，供遮挡与选取同步。
signal pose_changed(eye: Vector3)

## 固定纵向视角，整间房和家具近景使用相同的透视关系。
const LENS_FOV := 28.0
const LENS_SLOPE := tan(deg_to_rad(LENS_FOV * .5))
## 给顶栏和地坪保留的取景余量。
const FRAME_WIDTH := .90
const FRAME_HEIGHT := .80
const FRAME_DROP := .058
## 一楼初始方位与俯角，单位为弧度。
const DEFAULT_YAW := -0.51
const DEFAULT_PITCH := 0.79
## 近景要能看见摆件脚下的地坪，保持较高的最低俯角。
const DETAIL_MIN_PITCH := 0.28

## 可供按键返回和选取使用的语义状态。
var mode: Mode = Mode.OVERVIEW
## 房间导览的最低俯角，单位为弧度。
var ground_orbit_min_pitch := DETAIL_MIN_PITCH
## 房间包络可拉远的最大倍率，正式街区使用自己的构图范围。
var max_room_zoom := 2.15
## 当前观察的基准楼层。
var upstairs := false
## 目标方位、俯角、观察锚点和近景在锚点处的竖向画幅。
var _yaw := DEFAULT_YAW
var _pitch := DEFAULT_PITCH
var _target := Vector3(0.50, 1.33, -1.92)
var _size := 15.75
## 房间取景使用实际包络和手势倍率。
var _room_size := Vector2.ZERO
var _room_height := 0.0
var _room_zoom := 1.0
## 当前成像使用的锚点、朝向、米制推拉距离以及竖直偏移比例。
var _render_yaw := DEFAULT_YAW
var _render_pitch := DEFAULT_PITCH
var _render_target := _target
var _render_distance := _size / (2.0 * LENS_SLOPE)
var _render_drop := 0.0
## 两侧控件的目标与当前实占宽度，使用视口逻辑像素。
var _drawer_width := 0.0
var _right_width := 0.0
var _render_drawer_width := 0.0
var _render_right_width := 0.0
## 空间运镜绘制期间由运镜统一更新镜头。
var _travelling := false
## 家园实际渲染与投射选取射线的同一台相机。
@onready var camera: Camera3D = $Camera3D

## 用固定镜头视角初始化，不在首屏播放推拉动画。
func _ready() -> void:
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.fov = LENS_FOV
	get_viewport().size_changed.connect(_on_viewport_resize)
	_apply_pose(1.0)
	set_process(false)

## [param delta] 为屏幕像素位移。
func orbit(delta: Vector2) -> void:
	if not delta.is_finite():
		return
	_yaw = wrapf(_yaw - delta.x * 0.006, -PI, PI)
	var minimum := ground_orbit_min_pitch if _uses_bounds() else DETAIL_MIN_PITCH # 家具近景与整间房使用各自的观察下限。
	_pitch = clampf(_pitch + delta.y * 0.004, 0.60 if upstairs else minimum, 1.15)
	set_process(true)

## [param factor] 大于一拉近，房间和家具各保留近端安全画幅。
func zoom(factor: float) -> void:
	if factor <= 0.0 or not is_finite(factor):
		return
	if _uses_bounds():
		_room_zoom = clampf(_room_zoom / factor, .47, max_room_zoom)
	else:
		var minimum := 1.48 if mode in [Mode.FOCUS, Mode.FOLLOW] else 4.60 # 物件与人物近景都保留完整可读的操作区域。
		_size = clampf(_size / factor, minimum, 23.5)
	set_process(true)

## [param point] 为物件的观察锚点。
func focus(point: Vector3) -> void:
	if not point.is_finite():
		return
	mode = Mode.FOCUS
	_pitch = maxf(_pitch, DETAIL_MIN_PITCH)
	_size = 2.34
	recenter_focus(point)

## 以 [param point] 为胸部锚点建立人物近景，保留玩家当前所在的环绕方位。
func follow(point: Vector3) -> void:
	mode = Mode.FOLLOW
	_pitch = .60 if upstairs else clampf(_pitch, .30, .46)
	_size = 2.18
	recenter_focus(point)

## 将已有特写转向新 [param point]，保留玩家调整的观察角度与距离。
func recenter_focus(point: Vector3) -> void:
	if mode not in [Mode.FOCUS, Mode.FOLLOW] or not point.is_finite():
		return
	_target = point
	set_process(true)

## [param point]、[param dimensions] 和 [param height] 定义实际房间包络，[param yaw]、[param upper] 确定取景方位与楼层。
func frame_room(point: Vector3, dimensions: Vector2, height: float, yaw: float, upper := false) -> void:
	upstairs = upper
	mode = Mode.ROOM
	_target = point
	_yaw = yaw
	_pitch = 0.83 if upper else 0.74
	_room_size = dimensions
	_room_height = height
	_room_zoom = 1.0
	set_process(true)

## 返回当前机位的渲染参数，快速切房从同一机位继续。
func capture_pose() -> Dictionary:
	return {"center": _render_target, "yaw": _render_yaw, "pitch": _render_pitch, "distance": _render_distance,
			"drawer": _render_drawer_width, "right": _render_right_width, "drop": _render_drop}

## 返回实际观察锚点，用于世界底盘的受光位置。
func rendered_center() -> Vector3:
	return _render_target

## [param from] 是出发机位，[param fraction] 是两处房间锚点之间的行程。
func travel_pose(from: Dictionary, fraction: float) -> void:
	_travelling = true
	set_process(false)
	var movement := smoothstep(0.0, 1.0, fraction) # 两端停稳后才交接输入。
	var rotation := smoothstep(.04, .93, fraction) # 环绕和推拉分别插值。
	var approach := sin(PI * fraction) # 中途轻拉远，留出相邻房间的线索。
	var start: Vector3 = from.center # 中途改目标时从真实屏幕继续。
	var viewport_size := get_viewport().get_visible_rect().size # 包含左右抽屉的逻辑画幅。
	_render_target = start.lerp(_target, movement)
	_render_yaw = lerp_angle(from.yaw, _yaw, rotation)
	_render_pitch = lerpf(from.pitch, _pitch, rotation) + .052 * approach
	_render_drawer_width = lerpf(from.drawer, _drawer_width, movement)
	_render_right_width = lerpf(from.right, _right_width, movement)
	_render_drop = lerpf(from.drop, _frame_drop(), movement)
	var end_distance := _fit_distance(viewport_size, _drawer_width, _right_width, _yaw, _pitch, _frame_drop())
	var pullback := minf(6.8, start.distance_to(_target) * .86) * approach * approach # 中段留出布局空间。
	_render_distance = lerpf(from.distance, end_distance, movement) + pullback
	_render_camera(viewport_size.y)

## 返回目标机位的成像原点，用于空间交接时布置新房墙面。
func destination_eye() -> Vector3:
	var viewport_size := get_viewport().get_visible_rect().size # 与实际投影一致的画幅及控件留白。
	var drop := _frame_drop() # 单间与总览留出顶栏空间。
	var distance := _fit_distance(viewport_size, _drawer_width, _right_width, _yaw, _pitch, drop)
	var basis := Basis.looking_at(-_orbit_direction(_yaw, _pitch), Vector3.UP) # 形成目标镜头坐标系。
	var offset := _lens_offset(_drawer_width, _right_width, viewport_size.y, drop) * distance
	return _target + basis * Vector3(offset.x, offset.y, distance)

## [param width] 为左侧抽屉宽度，移动透视镜头的拍摄中心。
func set_drawer_width(width: float) -> void:
	_drawer_width = maxf(0.0, width)
	if not _travelling:
		set_process(true)

## [param width] 为右侧扩建卡实际占用宽度。
func set_right_width(width: float) -> void:
	_right_width = maxf(0.0, width)
	if not _travelling:
		set_process(true)

## 空间运镜结束后恢复普通环绕。
func finish_travel() -> void:
	_travelling = false
	set_process(true)

## 首屏揭幕前直接定位到正式构图。
func settle() -> void:
	_apply_pose(1.0)

## 总览使用 [param center]、[param dimensions]、[param height] 框住实际房间及施工占地。
func overview(center: Vector3, dimensions: Vector2, height: float) -> void:
	frame_room(center, dimensions, height, DEFAULT_YAW)
	mode = Mode.OVERVIEW
	_pitch = DEFAULT_PITCH

## [param delta] 为帧时长，透视推拉与构图留白使用相同的时间尺度。
func _process(delta: float) -> void:
	_apply_pose(1.0 - exp(-10.0 * delta))

## 窗口变化时重新求取透视画幅。
func _on_viewport_resize() -> void:
	if not _travelling:
		set_process(true)

## 按 [param blend] 逼近实际目标的机位与两侧界面占用。
func _apply_pose(blend: float) -> void:
	_render_yaw = lerp_angle(_render_yaw, _yaw, blend)
	_render_pitch = lerpf(_render_pitch, _pitch, blend)
	_render_target = _render_target.lerp(_target, blend)
	_render_drawer_width = lerpf(_render_drawer_width, _drawer_width, blend)
	_render_right_width = lerpf(_render_right_width, _right_width, blend)
	_render_drop = lerpf(_render_drop, _frame_drop(), blend)
	var viewport := get_viewport().get_visible_rect().size # 透视拟合用真实可用宽高。
	var fit := _fit_distance(viewport, _render_drawer_width, _render_right_width, _render_yaw, _render_pitch, _render_drop)
	var settled := absf(angle_difference(_render_yaw, _yaw)) < .0003 and absf(_render_pitch - _pitch) < .0003 \
			and _render_target.distance_to(_target) < .001 and absf(_render_distance - fit) < .002 \
			and absf(_render_drawer_width - _drawer_width) < .05 and absf(_render_right_width - _right_width) < .05 \
			and absf(_render_drop - _frame_drop()) < .0002 # 稳定画面没有逐帧镜头开销。
	if settled:
		_render_yaw = _yaw
		_render_pitch = _pitch
		_render_target = _target
		_render_drawer_width = _drawer_width
		_render_right_width = _right_width
		_render_drop = _frame_drop()
	_render_distance = fit if settled else lerpf(_render_distance, fit, blend)
	_render_camera(viewport.y)
	if settled:
		set_process(false)

## 用 [param viewport]、[param left]、[param right]、[param yaw]、[param pitch] 和 [param drop] 求各角点实际入画的距离。
func _fit_distance(viewport: Vector2, left: float, right: float, yaw: float, pitch: float, drop: float) -> float:
	var aspect := maxf((viewport.x - left - right) / maxf(viewport.y, 1.0), .25) # 以两侧控件之间为有效画幅。
	if not _uses_bounds():
		return _size * maxf(1.0, (.93 if mode in [Mode.FOCUS, Mode.FOLLOW] else 1.30) / aspect) / (2.0 * LENS_SLOPE)
	var view_basis := Basis.looking_at(-_orbit_direction(yaw, pitch), Vector3.UP).transposed() # 将米制包络转到镜头局部轴。
	var lens := _lens_offset(left, right, viewport.y, drop) # 保留镜头偏移对近角投影的影响。
	var half_size := Vector3(_room_size.x, _room_height, _room_size.y) * .5
	var limit := Vector2(aspect * FRAME_WIDTH, FRAME_HEIGHT) * LENS_SLOPE # 保留顶栏和画面边缘空间。
	var distance := 0.0 # 最靠近镜头的角有更强的透视放大。
	for i: int in 8: # 盒体极值出现在八个角，旋转时不误裁最近的墙角。
		var corner := Vector3(half_size.x if i & 1 else -half_size.x, half_size.y if i & 2 else -half_size.y,
				half_size.z if i & 4 else -half_size.z)
		var local := view_basis * corner
		var extent := (Vector2(local.x, local.y) - lens * local.z).abs() / limit
		distance = maxf(distance, local.z + maxf(extent.x, extent.y))
	return maxf(3.0, distance * _room_zoom)

## 只有房间和已知占地的总览使用房间包络。
func _uses_bounds() -> bool:
	return mode == Mode.ROOM or (mode == Mode.OVERVIEW and _room_size.x > 0.0)

## 房间把观察中心略向下移，让屋顶边缘远离顶栏。
func _frame_drop() -> float:
	return FRAME_DROP if _uses_bounds() else 0.0

## 把两侧 [param left]、[param right] 保留宽度与 [param drop] 换成每米推拉距离的镜头位移。[param height] 是视口高。
func _lens_offset(left: float, right: float, height: float, drop: float) -> Vector2:
	return Vector2((right - left) / maxf(height, 1.0), drop) * LENS_SLOPE

## 同步 [param viewport_height] 下的实际相机位置、镜头偏移和用于选取的透视投影。
func _render_camera(viewport_height: float) -> void:
	var basis := Basis.looking_at(-_orbit_direction(_render_yaw, _render_pitch), Vector3.UP) # 镜头始终沿轨道朝向锚点。
	var offset := _lens_offset(_render_drawer_width, _render_right_width, viewport_height, _render_drop) * _render_distance
	camera.global_transform = Transform3D(basis, _render_target + basis.z * _render_distance)
	camera.h_offset = offset.x
	camera.v_offset = offset.y
	camera.far = maxf(65.0, _render_distance + 30.0)
	pose_changed.emit(camera.get_camera_transform().origin)

## 把米制房间的 [param yaw] 和 [param pitch] 变成朝相机的方向。
func _orbit_direction(yaw: float, pitch: float) -> Vector3:
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
