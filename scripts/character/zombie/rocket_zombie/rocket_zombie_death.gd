## 播放独立死亡视觉并把图集帧与 JSON 轨迹同步到同一个时钟。
extends AnimatedSprite2D

## 正式素材 JSON 包含每帧绝对偏移与末帧后的坠落参数。
const DEATH_MOTION_PATH: String = "res://assets/adventure/zombies/rocket_zombie/animations_death.json"
## 击落后前 0.1 秒在原姿态与坠落帧之间过渡，单位为动作秒。
const ENTRY_BLEND_SECONDS: float = 0.10

## 所有坠落实例共用的源图像素位移，首次死亡时解析一次。
static var _offsets: PackedVector2Array
## 动画结束时的速度，单位为源图像素每秒。
static var _fall_velocity: Vector2
## 续坠加速度，单位为源图像素每秒平方。
static var _fall_acceleration: Vector2

## 死亡原点在战斗行坐标系中的变换，包含精灵缩放和朝向。
var _start_pose: Transform2D
## 已经过的演出秒数，所属战斗行暂停时停止累计。
var _elapsed: float = 0.0
## 共享死亡帧库的一倍速帧率。
var _fps: float
## 当前演出从首帧开始到末帧播完的秒数。
var _duration: float
## 末帧在精灵本地坐标中的完整绘制范围，含透明边距。
var _last_frame_rect: Rect2
## 击落瞬间的单张图集帧，与坠落精灵共用世界姿态。
var _entry_pose: Sprite2D
## 坠落精灵原有的不透明度，入场混合结束后恢复。
var _entry_alpha: float


## 从 [param live] 取出最后一帧并保留仍可见的 [param helmet]。入树前完成绘制交接。
func capture_entry_pose(live: AnimatedSprite2D, helmet: Sprite2D) -> void:
	var texture: Texture2D = live.sprite_frames.get_frame_texture(live.animation, live.frame) # 直接引用原有图集帧。
	if texture == null:
		return

	_entry_pose = Sprite2D.new()
	_entry_pose.texture = texture
	_entry_pose.centered = live.centered
	_entry_pose.offset = live.offset
	_entry_pose.flip_h = live.flip_h
	_entry_pose.flip_v = live.flip_v
	_entry_pose.self_modulate = self_modulate
	_entry_alpha = self_modulate.a
	self_modulate.a = 0.0
	if helmet.is_visible_in_tree():
		var headgear := helmet.duplicate(0) as Sprite2D # 共享当前损伤贴图，离开源节点后保留同一姿态。
		headgear.transform = live.global_transform.affine_inverse() * helmet.global_transform
		_entry_pose.add_child(headgear)
	add_child(_entry_pose)


## 加载共用轨迹并记录起点；死亡节点从首帧开始，且不继承冻结或减速。
func _ready() -> void:
	if _offsets.is_empty():
		_read_motion()
	_start_pose = transform
	_fps = sprite_frames.get_animation_speed(animation)
	_duration = float(_offsets.size()) / _fps
	var frame_size: Vector2 = sprite_frames.get_frame_texture(animation, _offsets.size() - 1).get_size() # 末帧含透明边距的尺寸。
	_last_frame_rect = Rect2(offset - frame_size * 0.5, frame_size)


## 从蓝图读取相对死亡起点的坐标、离开末帧后的速度和加速度。
func _read_motion() -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DEATH_MOTION_PATH)) # 与图集配套的原始元数据。
	var motion: Dictionary = config["animations"]["death"]["root_motion"] # 轨迹的单位统一为源图像素。
	for point: Array in motion["offsets"]: # 每项是该帧相对死亡原点的绝对偏移。
		_offsets.append(Vector2(point[0], point[1]))

	var continuation: Dictionary = motion["after_last_frame"] # 末帧播完后的续坠参数。
	var velocity: Array = continuation["initial_velocity_px_per_s"] # 横向及向下初速度。
	var acceleration: Array = continuation["acceleration_px_per_s2"] # 横向及向下加速度。
	_fall_velocity = Vector2(velocity[0], velocity[1])
	_fall_acceleration = Vector2(acceleration[0], acceleration[1])


## [param delta] 为未暂停的场景秒数；末帧播完后继续下坠，直到完整离开视口下缘。
func _process(delta: float) -> void:
	_elapsed += delta
	_blend_entry_pose()
	var last: int = _offsets.size() - 1 # 最后一帧的索引，续坠时保持这一帧。
	var ticks: float = minf(_elapsed * _fps, float(last)) # 当前帧的连续采样位置。
	frame = floori(ticks)
	var following: int = mini(frame + 1, last) # 相邻轨迹点，末帧和自身插值。
	var displacement: Vector2 = _offsets[frame].lerp(_offsets[following], ticks - frame) # 相对原点，已包含动画内坠落。
	var fall_time: float = maxf(0.0, _elapsed - _duration) # 完整播放末帧后才开始续坠。
	displacement += _fall_velocity * fall_time + 0.5 * _fall_acceleration * fall_time * fall_time
	position = _start_pose * displacement

	if _elapsed >= _duration:
		var viewport_bounds: Rect2 = get_global_transform_with_canvas() * _last_frame_rect # 与相机同一坐标系，包含镜像和缩放。
		if viewport_bounds.position.y >= get_viewport_rect().end.y:
			queue_free()


## 与坠落轨迹共用场景时钟，混合结束即释放原姿态。
func _blend_entry_pose() -> void:
	if _entry_pose == null:
		return
	var weight: float = smoothstep(0.0, ENTRY_BLEND_SECONDS, _elapsed) # 坠落帧的显示权重。
	self_modulate.a = _entry_alpha * weight
	_entry_pose.modulate.a = 1.0 - weight
	if weight >= 1.0:
		_entry_pose.queue_free()
		_entry_pose = null
