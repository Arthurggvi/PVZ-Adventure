## 不依赖渲染帧的释放时钟测试；所有序列均在同一固定模拟时间内比较。
extends SceneTree

const Clock = preload("res://scripts/character/components/attack_behavior_component/attack_release_clock.gd")
var _events: Array[String] = []
var _rate: float = 1.0
var _failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
		push_error(message)

func _clock(times: PackedFloat32Array, duration: float) -> Clock:
	var clock := Clock.new()
	clock.configure(times, duration, func(): _events.append("native"), func(): return _rate)
	root.add_child(clock)
	return clock

func _run() -> void:
	var clock := _clock(PackedFloat32Array([1.0, 2.5]), 3.5)
	_check(clock.configure_extra(4, func(): _events.append("extra")), "extra program")
	clock.arm()
	clock.advance(3.5)
	_check(_events == ["native","extra","extra","extra","extra","native"], "all marks in order across one large step")
	_check(not clock.busy(), "recovery cleared")
	_events.clear()
	clock.arm()
	_rate = 0.0
	clock.advance(40.0)
	_check(_events.is_empty() and clock.busy(), "freeze holds progress")
	_rate = 2.0
	clock.advance(0.5)
	_check(_events == ["native"], "speed factor applies once")
	_rate = 1.0
	clock.cancel()
	clock.advance(50.0)
	_check(_events.size() == 1 and not clock.busy(), "cancel does not replay")
	_events.clear()
	clock.arm()
	clock.advance(0.75)
	clock.arm()
	clock.advance(3.5)
	_check(_events.count("native") == 4 and _events.count("extra") == 8, "overlapping cycles retain every release")
	_check(not clock.busy(), "overlap recovery cleared")
	clock.free()
	_events.clear()

	var expected: Array[String] = []
	for hz: int in [60,180]:
		clock = _clock(PackedFloat32Array([0.916667,1.4]), 1.5)
		for tick: int in 600:
			if tick % 90 == 0:
				clock.arm()
			# The engine raises both its time scale and physical frequency.
			clock.advance((float(hz)/60.0)/float(hz))
		if hz == 60:
			expected = _events.duplicate()
		else:
			_check(_events == expected, "identical release sequence at 1x and 3x")
		clock.free()
		_events.clear()
	_check(expected.size() == 13, "fixed game-time expected count")

	clock = _clock(PackedFloat32Array([0.2,0.4]),0.5)
	clock.arm()
	clock.advance(0.1)
	_check(clock.configure_extra(1,func(): _events.append("extra")), "new program accepted")
	clock.arm()
	clock.advance(1.0)
	_check(_events.count("native")==4 and _events.count("extra")==1, "armed rounds keep their immutable marks")
	clock.free()
	_events.clear()
	var cancelled := Clock.new()
	cancelled.configure(PackedFloat32Array([0.1,0.2]),0.3,func():
		_events.append("native")
		cancelled.cancel(),func(): return 1.0)
	root.add_child(cancelled)
	cancelled.arm()
	cancelled.advance(2.0)
	_check(_events.size()==1 and not cancelled.busy(),"reentrant cancel invalidates the remaining marks")
	cancelled.free()
	print("ATTACK_RELEASE_CLOCK ", "PASS" if _failures.is_empty() else "FAIL", " cases=8 failures=",_failures.size())
	quit(0 if _failures.is_empty() else 1)
