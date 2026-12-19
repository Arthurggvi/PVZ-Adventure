## 验证真实施放快照按每个目标的首领身份独立缩放，并与技能详情保持一致。
extends Node

const Cast = preload("res://scripts/adventure/skills/don_bloodlust_cast.gd")
const Effect = preload("res://scripts/adventure/skills/don_blood_skill_effect.gd")

func _ready() -> void:
	var normal := Character000Base.new()
	var boss := ZB000Base.new()
	for target: Character000Base in [normal, boss]:
		target.hp_component = HpComponent.new()
		target.add_child(target.hp_component)
		target.hp_component.max_hp = 100000
	var targets: Array[Character000Base] = [normal, boss]
	var effect = Effect.new()
	effect.mode = Effect.Mode.BLOODLUST
	var failures: int = 0
	for rank: int in range(1, 8):
		var percent: int = 20 + 5 * (rank - 1)
		var cast = Cast.new(null, null, targets, Effect.loss_fraction(rank))
		var normal_total: int = cast._victims[0].total
		var boss_total: int = cast._victims[1].total
		var metrics: Dictionary = effect.rank_metrics(rank)
		var boss_percent: String = String.num(percent / 10.0, 2).trim_suffix(".0")
		if normal_total != percent * 1000 or boss_total != percent * 100 \
				or metrics["最大生命流失"] != "%d%%" % percent \
				or metrics["Boss生命流失"] != "%s%%" % boss_percent \
				or not effect.rank_description(rank).contains("Boss：%s%%" % boss_percent):
			failures += 1
			push_error("Bloodlust rank %d: normal=%d boss=%d metrics=%s" % [rank, normal_total, boss_total, metrics])
		else:
			print("PASS rank %d: normal=%d boss=%d" % [rank, normal_total, boss_total])
		cast.free()
	# 非整除生命值先缩放、后取整；五段整数累计不能多扣或少扣。
	boss.hp_component.max_hp = 12347
	var odd = Cast.new(null, null, targets, Effect.loss_fraction(1))
	var planned: int = odd._victims[1].total
	var summed: int = 0
	for tick: int in range(1, Cast.TICKS + 1):
		summed += roundi(float(planned) * tick / Cast.TICKS) - roundi(float(planned) * (tick - 1) / Cast.TICKS)
	if planned != 247 or summed != planned:
		failures += 1
		push_error("Boss fractional HP allocation failed.")
	odd.free()
	effect = null
	normal.free()
	boss.free()
	print("DON_BLOODLUST_BOSS_LOSS failures=", failures)
	get_tree().quit(0 if failures == 0 else 1)
