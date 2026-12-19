## 沿用不日城按悬停、触摸和键盘焦点淡入卡槽的逻辑，镁光下也要能辨认费用。
extends "res://scripts/adventure/midnight_city/midnight_city_hud_visibility.gd"

## [param group] 仍由原生界面发现，给 [param target] 设置夜袭最低对比度，淡入计时沿用 [param now]。
func _advance_alpha(group: Dictionary, target: float, now: float) -> void:
	super(group,maxf(.73,target),now)
