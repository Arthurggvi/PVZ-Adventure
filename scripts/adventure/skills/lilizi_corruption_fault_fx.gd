## 大型异常的真实目标/结果回执。仅在事件发生时绘制一次短演出，每个故障独立、预算固定。
extends CanvasLayer
const View = preload("res://scripts/adventure/skills/lilizi_corruption_fault_surface.gd")
var _report: RefCounted
func _init(report: RefCounted) -> void:
	_report=report
func _ready() -> void:
	layer=67
	var view: Control=View.new(_report)
	add_child(view)
	if _report.fault in [1,5,8,10,11,17,18]:
		SoundManager.play_other_SFX(&"buzzer")
	elif _report.fault in [0,4,7,12]:
		SoundManager.play_other_SFX(&"seedlift")
	else:
		SoundManager.play_other_SFX(&"tap2")
