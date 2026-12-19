## 同时采样可动部件、材质掠光和软垫回弹。静止实例无需逐帧更新。
extends RefCounted

## 每件家具使用实际材质和自己调校的触发节奏。
const Palette = preload("res://scripts/home/world/home_furniture_motion_palette.gd")
## 只在确认动作期间临时挂接一次材质叠层。
const RESPONSE = preload("res://shaders/home/furniture_response.gdshader")

## 导入节点的初始轴，及每帧复用的相对偏移。
class Joint:
	## 实际导入的独立关节。
	var node: Node3D
	## 休止位置、欧拉角（度）和比例。
	var translation: Vector3
	var angles: Vector3
	var stretch: Vector3
	## 采样中的相对偏移，写回节点后清零。
	var offset := Vector3.ZERO
	var turn := Vector3.ZERO
	var compress := Vector3.ZERO

	## [param target] 的导入变换保持原样。相对旋转以度为单位，与建模轨道一致。
	func _init(target: Node3D) -> void:
		node = target
		translation = node.position
		angles = node.rotation_degrees
		stretch = node.scale

	## 提交此帧所有轨道叠加后的局部变换。
	func apply() -> void:
		var next_position := translation + offset # 真实位置不累加误差。
		var next_rotation := angles + turn # 转动从导入角度出发。
		var next_scale := stretch * (Vector3.ONE + compress) # 零形变量回到原尺寸。
		if not node.position.is_equal_approx(next_position):
			node.position = next_position
		if not node.rotation_degrees.is_equal_approx(next_rotation):
			node.rotation_degrees = next_rotation
		if not node.scale.is_equal_approx(next_scale):
			node.scale = next_scale
		offset = Vector3.ZERO
		turn = Vector3.ZERO
		compress = Vector3.ZERO

## 单个部件的一个轴。保留上次采样值，重复点击从当前姿势衔接。
class Track:
	## 轨道引用的模型节点及其自由度。
	var joint: Joint
	var channel: int
	var component: int
	## 米、度或比例增量，及以秒表示的时序。
	var amount: float
	var seconds: float
	var delay: float
	var curve: String
	## 重复触发前的实际轴偏移。
	var from_value := 0.0

	## [param target] 为真实节点的休止姿态。[param authored] 为导出时生成的米、度或比例轨道。
	func _init(target: Joint, authored: Array) -> void:
		joint = target
		var axis: String = authored[1] # 位置轴及旋转、比例轴共享末尾的 X/Y/Z 定义。
		channel = 0 if axis.length() == 1 else (1 if axis.begins_with("r") else 2)
		component = "xyz".find(axis.right(1))
		amount = float(authored[2])
		seconds = float(authored[3])
		curve = authored[4]
		delay = float(authored[5]) if authored.size() > 5 else 0.0

	## 把 [param value] 加到这个轴。相同节点的多条轨道在提交变换前合并。
	func add(value: float) -> void:
		match channel:
			0: joint.offset[component] += value
			1: joint.turn[component] += value
			2: joint.compress[component] += value

	## [param elapsed] 是点击后累计秒数，[param space] 缩放柜门等受净空限制的行程。
	func gesture(elapsed: float, space := 1.0) -> float:
		var time := clampf((elapsed - delay) / seconds, 0.0, 1.0) # 分段动作共用归一化时轴。
		var wave := 0.0 # 输出归一化轨道幅度。
		match curve:
			"press":
				wave = smoothstep(0.0, .19, time) * (1.0 - smoothstep(.23, 1.0, time))
			"open":
				wave = smoothstep(0.0, .32, time) * (1.0 - smoothstep(.58, 1.0, time))
			"swing":
				wave = clampf(sin(time * TAU * 1.68) * pow(1.0 - time, 1.7) * 1.27, -1.0, 1.0)
			"spin":
				wave = smoothstep(0.0, 1.0, time)
		var response := amount * wave * space # 本次采样按实际允许的行程换回部件单位。
		var blend := smoothstep(0.0, .060, elapsed) # 从当前姿态重新启动时的接续窗口。
		if curve == "spin":
			return response + wrapf(from_value - response, -180.0, 180.0) * (1.0 - blend)
		return lerpf(from_value, response, blend)

	## [param elapsed] 为连续动作相位。[param strength] 淡入或收束到实体部件的休止姿态。
	func ambient(elapsed: float, strength: float) -> float:
		var time := (elapsed + delay) / seconds # 以周期为单位的相位。
		if curve == "loop":
			return wrapf(time * amount, -180.0, 180.0) * strength
		return amount * sin(time * TAU) * strength

## 专属实例和几何根节点。结构件也可以借用此响应层且不改变实体形状。
var _piece: Node3D
var _art: Node3D
var _extent: Vector3
var _scale: Vector3
var _palette: Array
var _current_room_coverage := 1.0
## 只含导出的实际部件和材质叠层的对象。材质表不复制源纹理。
var _joints: Dictionary[String, Joint] = {}
var _click_tracks: Array[Track] = []
var _idle_tracks: Array[Track] = []
var _meshes: Array[MeshInstance3D] = []
var _overrides: Dictionary[MeshInstance3D, Material] = {}
var _response: ShaderMaterial
## 各家具的运动只在手势或当前近景期间推进。
var _clicked_at := INF
var _click_end := 0.0
var _cue_at := INF
var _previous_level := 0.0
var _shown_level := 0.0
var _idle_time := 0.0
var _idle_mix := 0.0
var _focus := false
var _media_only := false
var _media_left := 0.0
var _placing := false
## 柜门在邻近墙和家具时缩小开合行程，零时仍显示点击反馈。
var opening_room := 1.0
## 当前点击已使用的行程，供下一次连续触发延续原有姿势。
var _opening_at_press := 1.0
## 落位和轻触共用底座作为软体支撑。旧电脑椅复用自带机械关节。
var _chair: HomeChairRig
var _chair_from := 0.0
var _chair_amount := 0.0
## 灯具能量由实际房间补光额度统一赋值。
var light_gain := 1.0

## [param owner] 保存落位语义，[param art] 是真实导入根，[param definition] 提供米制包络，[param data] 提供导出轨道。
func _init(owner: Node3D, art: Node3D, definition: HomeAssetDefinition, data: Dictionary) -> void:
	_piece = owner
	_art = art
	_extent = definition.hit_size
	_scale = _art.scale
	_chair = _art as HomeChairRig
	_palette = Palette.CUES.get(definition.asset_id, Palette.DEFAULT)
	_media_only = data.has("sound") or data.has("video")
	if _art is MeshInstance3D:
		_meshes.append(_art)
	for mesh: MeshInstance3D in _art.find_children("*", "MeshInstance3D", true, false):
		if mesh.name != &"Contact":
			_meshes.append(mesh)
	for authored: Array in data.get("motion", []):
		var target: String = authored[0] # 导出器已验证轨道和部件名称一一匹配。
		var joint := _joints.get(target) as Joint
		if joint == null:
			var node := _art.find_child(target, true, false) as Node3D
			if node == null:
				continue
			joint = Joint.new(node)
			_joints[target] = joint
		var track := Track.new(joint, authored)
		if track.curve in ["idle", "loop"]:
			_idle_tracks.append(track)
		else:
			_click_tracks.append(track)
			_click_end = maxf(_click_end, track.seconds + track.delay)

## [param confirmed] 为只播放落位质感的编辑确认。正常短点会触发实际可动件。
func cue(confirmed: bool) -> void:
	_placing = confirmed
	_previous_level = _shown_level
	_cue_at = 0.0
	if not confirmed:
		for track: Track in _click_tracks:
			track.from_value = track.gesture(_clicked_at, _opening_at_press if track.curve == "open" else 1.0)
		_opening_at_press = opening_room
		_clicked_at = 0.0
		_chair_from = _chair_amount
	if _response == null and not _meshes.is_empty():
		_attach_response()

## [param shown] 为普通模式下当前近景。媒体设备的待机轨只在播放时进入。
func set_focus(shown: bool) -> void:
	_focus = shown

## [param seconds] 是真实音色时长，负数表示循环屏幕，零表示停止。
func set_media(seconds: float) -> void:
	_media_left = seconds

## [param coverage] 沿用挂件实体墙的覆盖率，掠光和墙表面逐像素同步。
func set_wall_coverage(coverage: float) -> void:
	_current_room_coverage = coverage
	if _response != null:
		_response.set_shader_parameter("wall_coverage", coverage)

## 当前是否需要独立模型提交，而非同型号静态批次。
func needs_mesh() -> bool:
	return _response != null or _clicked_at < _click_end or _idle_mix > 0.0

## 是否有真实可动关节，可用于显示短点操作提示。
func articulated() -> bool:
	return not _click_tracks.is_empty() or not _idle_tracks.is_empty() or _chair != null

## 只有存在打开行程的部件才需要检查相邻物件。
func opens() -> bool:
	for track: Track in _click_tracks:
		if track.curve == "open":
			return true
	return false

## 没有手势、播放或近景的实例不做逐帧采样。
func active() -> bool:
	return _cue_at < float(_palette[1]) or _clicked_at < _click_end or _idle_mix > 0.0 or _wants_idle()

## 推进 [param delta] 秒。一次更新计算所有轴，最后只写实际变化的变换。
func advance(delta: float) -> void:
	if _media_left > 0.0:
		_media_left = maxf(_media_left - delta, 0.0)
	var idle := _wants_idle() # 相位只在连续播放时推进，退出时从当前角度顺势回位。
	var playing := _idle_mix > 0.0 or idle
	_idle_mix = move_toward(_idle_mix, 1.0 if idle else 0.0, delta / (.44 if idle else .24))
	if idle and _idle_mix >= 1.0:
		_idle_time += delta
	if playing:
		for track: Track in _idle_tracks:
			track.add(track.ambient(_idle_time, _idle_mix))
	var clicked := _clicked_at < _click_end # 避免在静止时重复计算曲线。
	if clicked:
		_clicked_at = minf(_clicked_at + delta, _click_end)
		for track: Track in _click_tracks:
			track.add(track.gesture(_clicked_at, _opening_at_press if track.curve == "open" else 1.0))
	if clicked or playing:
		for name: String in _joints: # 直接遍历本实例的关节绑定。
			_joints[name].apply()
	if _cue_at < float(_palette[1]):
		_cue_at += delta
		_update_cue(clampf(_cue_at / float(_palette[1]), 0.0, 1.0))
		if _cue_at >= float(_palette[1]):
			_clear_response()

## 进入编辑、离开可见层或被物理接管时复原所有驱动过的轴。
func stop() -> void:
	for name: String in _joints: # 清空动作时，关节中的相对偏移已经归零。
		_joints[name].apply()
	_clicked_at = INF
	_cue_at = INF
	_idle_mix = 0.0
	_idle_time = 0.0
	_media_left = minf(_media_left, 0.0) # 仍在播放的屏幕由媒体会话负责停止。
	_clear_response()

## 当前视角选中后启用连续动作。循环动作保持到真实媒体停止或机位离开。
func _wants_idle() -> bool:
	return not _idle_tracks.is_empty() and _focus and (not _media_only or not is_zero_approx(_media_left))

## 只留原材质叠层的引用。退出时回填，房间淡化的实体材质始终由既有裁切控制。
func _attach_response() -> void:
	_response = ShaderMaterial.new()
	_response.shader = RESPONSE
	var feel: StringName = _palette[0]
	_response.set_shader_parameter("ink", Palette.TINT[feel])
	_response.set_shader_parameter("origin", _piece.global_position)
	_response.set_shader_parameter("extent", _extent)
	_response.set_shader_parameter("side", _piece.global_basis.x.normalized())
	_response.set_shader_parameter("wall_coverage", _current_room_coverage)
	_response.set_shader_parameter("narrow", 1.0 if feel in [&"glass", &"metal", &"screen"] else .26)
	for mesh: MeshInstance3D in _meshes:
		_overrides[mesh] = mesh.material_overlay
		mesh.material_overlay = _response

## [param time] 是本次触发的归一化进度。软压从底面形变，刚性件只显示材质响应。
func _update_cue(time: float) -> void:
	var feel: StringName = _palette[0]
	var strength := float(_palette[2])
	var impulse := smoothstep(0.0, .18, time) * (1.0 - smoothstep(.25, .88, time))
	_shown_level = lerpf(_previous_level, impulse * strength, smoothstep(0.0, .19, time))
	if _response != null:
		_response.set_shader_parameter("phase", time)
		_response.set_shader_parameter("level", _shown_level * (1.0 if _placing or _click_tracks.is_empty() else .43))
	if feel == &"soft":
		var weight := _shown_level * (.054 if _placing else .095)
		_art.scale = _scale * Vector3(1.0 - weight * .17, 1.0 - weight, 1.0 - weight * .17)
	if feel == &"light":
		light_gain = 1.0 + .30 * _shown_level
	if _chair != null and not _placing:
		var curve := sin(time * TAU * 1.31) * pow(1.0 - time, 1.55)
		_chair_amount = lerpf(_chair_from, curve, smoothstep(0.0, .12, time))
		_chair.set_pose(_chair_amount * .34, maxf(0.0, _chair_amount) * .32, absf(_chair_amount) * .045)

## 结束本轮材质与形变反馈，完整恢复实体根节点的初始比例。
func _clear_response() -> void:
	_shown_level = 0.0
	light_gain = 1.0
	if _palette[0] == &"soft" and is_instance_valid(_art):
		_art.scale = _scale
	if _chair != null and is_instance_valid(_chair) and not is_zero_approx(_chair_amount):
		_chair.set_pose(0.0, 0.0, 0.0)
		_chair_amount = 0.0
	for mesh: MeshInstance3D in _overrides:
		if is_instance_valid(mesh):
			mesh.material_overlay = _overrides[mesh]
	_overrides.clear()
	_response = null
