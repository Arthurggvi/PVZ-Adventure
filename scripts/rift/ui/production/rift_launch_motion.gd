## 样片时间轴的实时移植；Tween 只在交互时运行，所有位置由一个 pose 推动。
extends RefCounted
class_name RiftLaunchMotion

## 新封套沿桌面送达时的少量过冲，单位为大厅设计像素。
const OVERSHOOT: Vector2=Vector2(-14,10)

var packet: RiftLaunchPacket
var config: RiftLaunchConfig
var _motion: Tween
var _hover: Tween
var _owner: Control
var _changed: Callable
var _cue: Callable
var _sound: int=0
var _finishing: bool=false
var _initial_tear: float=0
var _gesture: bool=false

func _init(owner: Control,target: RiftLaunchPacket,profile: RiftLaunchConfig,changed: Callable,cue: Callable) -> void:
	_owner=owner
	packet=target
	config=profile
	_changed=changed
	_cue=cue

func hover(value: bool) -> void:
	if _finishing: return
	if _hover!=null and _hover.is_valid(): _hover.kill()
	_hover=_owner.create_tween().set_ignore_time_scale(true)
	_hover.tween_method(_set_hover,packet.hover,1.0 if value else 0.0,config.hover_seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _set_hover(value: float) -> void:
	packet.pose(value,packet.tear,packet.tension,packet.release,packet.extract,packet.enter)
	_changed.call()

func pull(value: float) -> void:
	if _finishing: return
	if _motion!=null and _motion.is_valid(): _motion.kill()
	var tension: float=clampf(value/maxf(.01,config.tension_fraction),0,1)
	var tear: float=clampf((value-config.tension_fraction)/maxf(.01,1-config.tension_fraction),0,1)
	packet.pose(1,tear,tension if tear<=.002 else 0,0,0,0)
	_changed.call()

func cancel() -> void:
	if _finishing: return
	if _motion!=null and _motion.is_valid(): _motion.kill()
	var old: Vector2=Vector2(packet.tear,packet.tension)
	_motion=_owner.create_tween().set_ignore_time_scale(true)
	_motion.tween_method(func(v: float):
		packet.pose(packet.hover,old.x*(1-v),old.y*(1-v),0,0,0)
		_changed.call(),0.0,1.0,config.rebound_seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_cue.call("launch_release")
	hover(false)

func finish(gesture: bool,done: Callable) -> void:
	if _finishing: return
	_finishing=true
	_gesture=gesture
	_initial_tear=packet.tear
	_sound=0
	_stop_tweens()
	var duration: float=(config.gesture_enter_start+config.gesture_enter_time if gesture else config.click_enter_start+config.click_enter_time) if packet.sealed else config.resume_enter_time
	_motion=_owner.create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_motion.tween_method(_tick,0.0,duration,maxf(.1,duration))
	_motion.tween_callback(done)

## 大厅重新可见后从画外递入新封套，[param done] 在完全落稳后才交还拆封输入。
func deliver_packet(done: Callable) -> void:
	packet.pivot_offset=packet.origin()
	_deliver(0.0)
	_motion=_owner.create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	_motion.tween_callback(_cue.bind("launch_air")).set_delay(.08)
	_motion.tween_method(_deliver,0.0,1.0,.53).set_delay(.08).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_callback(_cue.bind("launch_touch")).set_delay(.61)
	_motion.tween_method(_settle,0.0,1.0,.19).set_delay(.61).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.chain().tween_callback(done)

## 停止前一个悬停或回弹，保证只有当前时间轴驱动纸张。
func _stop_tweens() -> void:
	if _hover!=null and _hover.is_valid(): _hover.kill()
	if _motion!=null and _motion.is_valid(): _motion.kill()

## [param amount] 密封纸套从桌面右上方送达的归一化进度。
func _deliver(amount: float) -> void:
	packet.position=Vector2(1010,-435).lerp(OVERSHOOT,amount)-Vector2(0,38*sin(PI*amount))
	packet.rotation=lerpf(.245,-.018,amount)
	packet.scale=Vector2.ONE*lerpf(.93,1.012,amount)

## [param amount] 纸边触桌后缓停至原稿位置的归一化进度。
func _settle(amount: float) -> void:
	packet.position=OVERSHOOT*(1.0-amount)
	packet.rotation=-.018*(1.0-amount)
	packet.scale=Vector2.ONE*lerpf(1.012,1.0,amount)

static func _ramp(t: float,start: float,duration: float) -> float:
	var p: float=clampf((t-start)/maxf(.001,duration),0,1)
	return p*p*(3-2*p)

func _tick(t: float) -> void:
	if not packet.sealed:
		packet.pose(packet.hover,0,0,0,0,_ramp(t,0,config.resume_enter_time))
		_changed.call()
		return
	var tear_time: float=config.gesture_tear if _gesture else config.click_tear
	var r_start: float=config.gesture_release_start if _gesture else config.click_release_start
	var r_time: float=config.gesture_release_time if _gesture else config.click_release_time
	var x_start: float=config.gesture_extract_start if _gesture else config.click_extract_start
	var x_time: float=config.gesture_extract_time if _gesture else config.click_extract_time
	var e_start: float=config.gesture_enter_start if _gesture else config.click_enter_start
	var e_time: float=config.gesture_enter_time if _gesture else config.click_enter_time
	packet.pose(packet.hover,lerpf(_initial_tear,1,_ramp(t,0,tear_time)),0,_ramp(t,r_start,r_time),_ramp(t,x_start,x_time),_ramp(t,e_start,e_time))
	if _sound==0:
		_cue.call("launch_tear")
		_sound=1
	if _sound==1 and t>=x_start:
		_cue.call("launch_extract")
		_sound=2
	if _sound==2 and t>=e_start:
		_cue.call("launch_air")
		_sound=3
	_changed.call()
