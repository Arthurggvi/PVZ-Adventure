## 单株实时攻击调度。常规冷却持续推进，事件赠予攻击与连射组共用原 SpeedTimer 和原动画。
extends BulletAttackCadence
class_name RiftFireScheduler

## 原生动画尚未结束时的低频检查间隔（基础动作秒）。
const CHECK_STEP: float=0.08
## Timer 只接收有限正数。
const MIN_STEP: float=0.001
## 下一次真实离手的资格，不表示任何全场回合。
enum Request { NONE, NORMAL, GRANTED, FOLLOWUP }

## 原生正常攻击周期及剩余基础秒。
var _period: float
var _native_period: float
var _fixed_period: float=0.0
var _normal_left: float
## 正常冷却到期已获得的发射资格；重新请求动画时不重复启动冷却。
var _normal_due: bool=false
## 事件赠予的独立攻击次数与当前攻击已冻结的连射组。
var _granted: int=0
var _followups: int=0
## 原生请求尚未完成的类型及已等待基础秒。
var _request: Request=Request.NONE
var _request_age: float=0.0
## 单个原生 Timer 最近安排的等待量，用于精确消耗常规冷却。
var _scheduled: float=0.0
## 单株真实攻击组件弱引用。
var _attack: WeakRef
## 上次离手是否为同一攻击的后续组。
var last_is_followup: bool=false
## 每次合法原生动作请求的单调序号，多个实际离手刻点共用。
var request_serial: int=0

## [param interval] 基础秒，[param attack] 原生攻击组件。
func _init(interval: float,attack: AttackComponentBulletBase=null,fixed_period: float=0.0) -> void:
	_native_period=maxf(MIN_STEP,interval)
	_fixed_period=maxf(0.0,fixed_period)
	_period=_fixed_period if _fixed_period>0.0 else _native_period
	_normal_left=_period if _fixed_period>0.0 else _period*0.25
	if attack!=null:
		_attack=weakref(attack)

## 战中继承同样经过实际时钟；固定模式不接受缩冷却或额外攻击组。
func set_fixed_period(timer: SpeedTimer,seconds: float) -> bool:
	if is_equal_approx(_fixed_period,seconds):
		return false
	var running: bool=not timer.is_stopped()
	_consume_elapsed(timer)
	var fraction: float=clampf(_normal_left/_period,0.0,1.0)
	_fixed_period=maxf(0.0,seconds)
	_period=_fixed_period if _fixed_period>0.0 else _native_period
	_normal_left=_period*fraction
	if _fixed_period>0.0:
		_granted=0
		_followups=0
	if running:
		_arm(timer)
	return true

func cooldown_rate(multiplier: float,slowdown: float) -> float:
	return slowdown if _fixed_period>0.0 else multiplier

## [param timer] 原生变速时钟。无目标时原宿主不调用恢复。
func resume(timer: SpeedTimer) -> void:
	if timer.is_stopped():
		timer.one_shot=true
		_arm(timer)

## [param timer] 原生时钟。失去目标或冻结保留独立攻击资格及冷却进度。
func suspend(timer: SpeedTimer) -> void:
	_consume_elapsed(timer)
	timer.stop()
	request_serial+=1 # 取消旧齐射尚未离手的刻点。
	cancel_request()

## [param timer] 当前原生计时。仅负责选择下一次实际攻击动画。
func tick(timer: SpeedTimer) -> bool:
	_consume_elapsed(timer)
	var attack: AttackComponentBulletBase=_attack.get_ref() as AttackComponentBulletBase if _attack!=null else null
	var busy: bool=is_instance_valid(attack) and attack.attack_animation_busy()
	if _request!=Request.NONE and _request_age>=maxf(0.5,_period)*2.0 and not busy:
		cancel_request() # 动画请求未产生离手；保留原资格，重新走原生请求。
	if _request!=Request.NONE or busy:
		_arm(timer)
		return false
	if _followups>0:
		_request=Request.FOLLOWUP
	elif _granted>0:
		_request=Request.GRANTED
	elif _normal_due or _normal_left<=MIN_STEP:
		if not _normal_due:
			_normal_due=true
			_normal_left=_period # 保持原生常规周期从攻击请求起算；额外攻击不改它。
		_request=Request.NORMAL
	else:
		_arm(timer)
		return false
	_request_age=0.0
	request_serial+=1
	_arm(timer)
	return true

## [param timer] 原生时钟；只有动画实际离手才消费对应攻击资格。
func take_release(timer: SpeedTimer) -> bool:
	if _request==Request.NONE:
		return false
	_consume_elapsed(timer)
	last_is_followup=_request==Request.FOLLOWUP
	match _request:
		Request.NORMAL: _normal_due=false
		Request.GRANTED: _granted=maxi(0,_granted-1)
		Request.FOLLOWUP: _followups=maxi(0,_followups-1)
	cancel_request()
	_arm(timer)
	return true

## [param count] 本次实际攻击冻结的后续发射组；不修改常规冷却。
func set_followups(count: int) -> void:
	_followups=0 if _fixed_period>0.0 else maxi(0,count)

## [param timer] 原生时钟；返回当前攻击是否还有后续组。
func finish_release_group(timer: SpeedTimer) -> bool:
	_consume_elapsed(timer)
	_arm(timer)
	return _followups>0

## [param timer] 原生时钟，[param count] 外部事件赠予的独立攻击次数。
## 不在事件回调中直接请求攻击动画，保留目标、冻结和正在执行的发射组。
func grant_attacks(timer: SpeedTimer,count: int) -> void:
	if count<=0 or _fixed_period>0.0:
		return
	_granted+=count
	if not timer.is_stopped():
		_consume_elapsed(timer)
		_arm(timer)

## [param timer] 原生时钟，[param seconds] 缩短常规冷却，INF 重置。额外攻击请求不被覆盖。
func shorten(timer: SpeedTimer,seconds: float) -> void:
	if seconds<=0.0 or _fixed_period>0.0:
		return
	var running: bool=not timer.is_stopped()
	_consume_elapsed(timer)
	_normal_left=maxf(0.0,_normal_left-seconds)
	if running:
		_arm(timer)

## 撤销动画请求，不消费真正尚未离手的攻击。
func cancel_request() -> void:
	_request=Request.NONE
	_request_age=0.0

## [param timer] 读取原 Timer 的正常速度剩余量，扣掉本次实际已度过的基础秒。
func _consume_elapsed(timer: SpeedTimer) -> void:
	if _scheduled<=0.0:
		return
	var elapsed: float=clampf(_scheduled-timer.get_base_time_left(),0.0,_scheduled)
	_normal_left=maxf(0.0,_normal_left-elapsed)
	if _request!=Request.NONE:
		_request_age+=elapsed
	_scheduled=0.0

## [param timer] 唯一计时节点，普通空闲只安排下一到期，追加/等待动画才用短检查。
func _arm(timer: SpeedTimer) -> void:
	_scheduled=CHECK_STEP if _request!=Request.NONE or _followups>0 or _granted>0 or _normal_due or _normal_left<=MIN_STEP else maxf(MIN_STEP,_normal_left)
	timer.start_scaled(_scheduled)
