## 独立离手计数审计；保留原断言并记录每次忧郁菇靶子的真实扣血调用栈。
extends "res://tests/adventure/test_attack_release_native.gd"

func _record(index: int) -> void:
	if index == 8 and _started:
		var frames: Array = get_stack()
		var calls: Array[String] = []
		for frame: Dictionary in frames:
			calls.append(str(frame.get("function","")) + "@" + str(frame.get("source","")).get_file() + ":" + str(frame.get("line",0)))
		print("GLOOM_RECEIPT ", " > ".join(calls))
	super(index)
