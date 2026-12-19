## 家园家具的点按发声与屏幕播放。保留一个场景内解码器，设备交接顺势收屏。
extends Node

## 音色和短片仍按实际点击惰性读取。
const VIDEO_PATH := "res://assets/home/media/%s.ogv"
const SOUND_PATH := "res://assets/home/media/%s.ogg"
const PLAYBACK_SIZE := Vector2i(256, 192)
const MIN_TAP_MSEC := 135
const SCREEN := preload("res://shaders/home/furniture_screen_power.gdshader")

## 每台设备的屏幕技术、预热色、开关时长。双屏共用解码但各有点亮节奏。
const PROFILES := {
	&"crt_tv": [0, Color("#d5ffdf"), .26, .19],
	&"retro_computer": [0, Color("#a5ecd5"), .22, .17],
	&"dual_monitor_pc": [1, Color("#aedbff"), .18, .14],
	&"arcade_cabinet": [2, Color("#ffdeb3"), .29, .20],
	&"handheld_console": [1, Color("#c9e6b6"), .15, .12],
	&"projector": [3, Color("#ffe2b2"), .38, .25],
}

## 当前解码的设备和其 256×192 的设备视口。
var _active: HomeInteractable
var _viewport: SubViewport
var _player: VideoStreamPlayer
## 屏幕挂在模型自身的锚点，世界变换和碰撞与其他家具一致。
var _screens: Array[MeshInstance3D] = []
var _paints: Array[ShaderMaterial] = []
## 收屏过程中只留最后一个待打开的设备。重新点击当前设备可以反向过渡。
var _queued: HomeInteractable
var _power: Tween
var _powering_off := false
## 仅当住户亲自打开设备时持有；玩家接手后自行决定何时关机。
var _resident_opened: HomeInteractable
## 对应同一家具的连点起音间隔。
var _sound_object: StringName
var _sound_started := -MIN_TAP_MSEC

## [param object] 的已有媒体用途，用于家园提示和近景包络。
static func hint(object: HomeInteractable) -> String:
	var data: Dictionary = HomeDecorCatalog.ASSETS.get(object.definition.asset_id, {})
	if data.has("video"):
		return "点按开关屏幕"
	if data.has("sound"):
		return "点按发声"
	return ""

## 只有 [param object] 经短点手势确认才会执行，编辑和拖动物理不进入此途径。
func tap(object: HomeInteractable) -> void:
	var data: Dictionary = HomeDecorCatalog.ASSETS.get(object.definition.asset_id, {})
	if data.has("video"):
		_resident_opened = null
		object.play_motion()
		if object == _active:
			_queued = null
			_animate_power(not _powering_off)
		elif is_instance_valid(_active):
			_queued = object
			if not _powering_off:
				_animate_power(true)
		else:
			_show_video(object, data.video, data.screen)
	elif data.has("sound"):
		_play_sound(object, data.sound)
	else:
		object.play_motion()

## [param object] 能否供住户观看。玩家已选的其他节目继续独占场景解码器。
func can_resident_watch(object: HomeInteractable) -> bool:
	if not is_instance_valid(object) or not object.is_visible_in_tree() or object.definition == null:
		return false
	if not HomeDecorCatalog.ASSETS.get(object.definition.asset_id, {}).has("video"):
		return false
	if is_instance_valid(_queued):
		return _queued == object
	return not is_instance_valid(_active) or (_active == object and not _powering_off)

## 打开 [param object] 的正式片源和实际屏面；玩家已经点亮或选中的设备直接共看。
func begin_resident_watch(object: HomeInteractable) -> void:
	if not can_resident_watch(object) or resident_is_watching(object):
		return
	var data: Dictionary = HomeDecorCatalog.ASSETS[object.definition.asset_id] # 同玩家短点使用同一节目、画幅和解码器。
	_show_video(object, data.video, data.screen)
	if _active == object:
		_resident_opened = object

## [param object] 已经亮屏，或已排在当前收屏过渡之后。玩家换台或关机会马上返回 false。
func resident_is_watching(object: HomeInteractable) -> bool:
	return is_instance_valid(object) and (_queued == object or (_active == object and not _powering_off))

## 住户离开 [param object] 时只关掉本次自主观看打开、且仍归住户控制的屏幕。
func end_resident_watch(object: HomeInteractable) -> void:
	if not is_instance_valid(object) or _resident_opened != object:
		return
	_resident_opened = null
	if _active == object and not _powering_off:
		_animate_power(true)

## 离开 [param room]，只保留当前取景内仍可操作的屏幕。
func keep_room(room: StringName) -> void:
	if is_instance_valid(_queued) and not _in_room(_queued, room):
		_queued = null
	if is_instance_valid(_active) and not _in_room(_active, room):
		stop()

## 界面切出、节点离场或场景切换时回收本次媒体会话。
func stop() -> void:
	_queued = null
	_release_screen()

## [param object] 是否与 [param room] 同层或属于当前单间。
static func _in_room(object: HomeInteractable, room: StringName) -> bool:
	return object.room_id == room or (room.is_empty() and object.room_id != &"attic")

## 回收单个解码器和显示面，保留切换过程中排队的设备。
func _release_screen() -> void:
	_resident_opened = null
	if _power != null:
		_power.kill()
		_power = null
	_powering_off = false
	if is_instance_valid(_active):
		_active.set_motion_media(0.0)
		if _active.tree_exiting.is_connected(stop):
			_active.tree_exiting.disconnect(stop)
	_active = null
	for screen: MeshInstance3D in _screens:
		if is_instance_valid(screen):
			screen.hide()
			screen.queue_free()
	_screens.clear()
	_paints.clear()
	if is_instance_valid(_viewport):
		_player.stop()
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_viewport.queue_free()
	_viewport = null
	_player = null

## [param object] 的真实屏幕显示 [param clip] 的循环。画幅 [param extent] 单位为米。
func _show_video(object: HomeInteractable, clip: String, extent: Vector2) -> void:
	var anchor := object.find_child("ScreenAnchor", true, false) as Node3D
	if anchor == null:
		return
	var stream := load(VIDEO_PATH % clip) as VideoStream
	if stream == null:
		return
	_active = object
	_active.tree_exiting.connect(stop, CONNECT_ONE_SHOT)
	_viewport = SubViewport.new()
	_viewport.name = &"FurnitureVideo"
	_viewport.size = PLAYBACK_SIZE
	_viewport.disable_3d = true
	_viewport.gui_disable_input = true
	_viewport.world_2d = World2D.new()
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)
	_player = VideoStreamPlayer.new()
	_player.expand = true
	_player.size = Vector2(PLAYBACK_SIZE)
	_player.stream = stream
	_player.loop = true
	_viewport.add_child(_player)
	var profile: Array = PROFILES[object.definition.asset_id]
	_add_screen(anchor, extent, profile)
	var secondary := object.find_child("ScreenAnchor2", true, false) as Node3D
	if secondary != null:
		_add_screen(secondary, extent, profile)
	_player.play()
	_active.set_motion_media(-1.0)
	_animate_power(false)

## [param turn_off] 顺势收拢屏幕。反向时沿用实际亮度，避免连点硬闪。
func _animate_power(turn_off: bool) -> void:
	if _power != null:
		_power.kill()
	_powering_off = turn_off
	var profile: Array = PROFILES[_active.definition.asset_id]
	var target := 0.0 if turn_off else 1.0
	_power = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	for index: int in _paints.size():
		var paint := _paints[index]
		var remaining := absf(float(paint.get_shader_parameter("power")) - target)
		var duration := maxf(.065, float(profile[3 if turn_off else 2]) * remaining)
		_power.tween_property(paint, "shader_parameter/power", target, duration).set_delay(index * .026)
	if turn_off:
		_power.chain().tween_callback(_finish_power_off)

## 前台设备收完后才开始解码新设备，连点只保留最后一次有效选择。
func _finish_power_off() -> void:
	_power = null
	_release_screen()
	var next := _queued
	_queued = null
	if is_instance_valid(next) and next.is_visible_in_tree():
		var data: Dictionary = HomeDecorCatalog.ASSETS[next.definition.asset_id]
		_show_video(next, data.video, data.screen)

## 在 [param anchor] 下建立 [param extent] 的不碰撞屏面。[param profile] 决定显示技术和预热色。
func _add_screen(anchor: Node3D, extent: Vector2, profile: Array) -> void:
	var mesh := QuadMesh.new()
	mesh.size = extent
	var paint := ShaderMaterial.new()
	paint.shader = SCREEN
	paint.render_priority = 2
	paint.set_shader_parameter("footage", _viewport.get_texture())
	paint.set_shader_parameter("mode", int(profile[0]))
	paint.set_shader_parameter("phosphor", profile[1])
	paint.set_shader_parameter("power", 0.0)
	var screen := MeshInstance3D.new()
	screen.mesh = mesh
	screen.material_override = paint
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	anchor.add_child(screen)
	_screens.append(screen)
	_paints.append(paint)

## [param object] 的手势动作与 [param cue] 的实际起音同步，合并过密的连续点击。
func _play_sound(object: HomeInteractable, cue: String) -> void:
	var now := Time.get_ticks_msec()
	if object.object_id == _sound_object and now - _sound_started < MIN_TAP_MSEC:
		return
	var stream := load(SOUND_PATH % cue) as AudioStream
	if stream == null:
		return
	var player := SoundManager.play_sfx_with_pool(stream, -4.0, 1.0, true, SoundManager.SFXSpace.UI)
	if player != null:
		_sound_object = object.object_id
		_sound_started = now
		object.play_motion()
		object.set_motion_media(stream.get_length())
