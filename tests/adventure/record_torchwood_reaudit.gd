## 二轮实机预览：低阶双色火舌、四转连续过火、洛基真实弹种和炮弹。
extends "res://tests/adventure/record_torchwood_promotions.gd"

func _run() -> void:
	if not OS.get_user_data_dir().contains("torchwood-audit"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if not await _open_board():
		get_tree().quit(1)
		return
	Global.config_service.display_zombie_HP_label = true
	seed(230412)
	_create_caption()
	await _low_tiers()
	await _stacked()
	await _randomized()
	print("TORCHWOOD_REAUDIT_RECORD_DONE failures=",_failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _formation(row: int, rules: Array[String]) -> Plant023TorchWood:
	for col: int in [0,1]:
		_pea(row,col)
	_targets(row)
	return _promoted_torch(row,3,rules)

func _clean_demo() -> void:
	for entry: Node in _game.bullets.get_children():
		if entry is Bullet000Base or entry is ElectricPeaProjectile:
			entry.queue_free()
	await _frames(3)
	await _clear()

func _low_tiers() -> void:
	_title("01 / 一转、二转","第1行 灼火　　第2行 感电　　下方 引爆 / 淬毒")
	_formation(0,["scorch"])
	_formation(1,["electrocute"])
	_formation(4,["scorch","detonate"])
	_formation(5,["electrocute","venom"])
	await _wait(7.0)
	await _clean_demo()

func _stacked() -> void:
	_title("02 / 三转、灭世","上方 震撼 / 吞没　　下方 灭世 · 连续火炬不叠加")
	_formation(0,["scorch","detonate","shock"])
	_formation(1,["electrocute","venom","devour"])
	_formation(4,["electrocute","venom","shock","world_end"])
	_formation(5,["scorch","detonate","devour","world_end"])
	_promoted_torch(4,5,["scorch","detonate","devour","world_end"])
	await _wait(7.0)
	await _clean_demo()

func _randomized() -> void:
	_title("03 / 洛基","真实随机弹种 · 晨星分裂 · 加农炮落点")
	var cannon_torch: Plant023TorchWood = _formation(0,["scorch","detonate","devour","loki"])
	var star_torch: Plant023TorchWood = _formation(1,["electrocute","venom","shock","loki"])
	_formation(4,["electrocute","detonate","devour","loki"])
	_formation(5,["scorch","venom","shock","loki"])
	_promoted_torch(4,5,["scorch","detonate","shock","loki"])
	# 强制抽签只用于保证录到低概率炮弹与晨星，复用真实弹体构造、飞行和伤害。
	await _wait(1.0)
	_show_kind(cannon_torch,16)
	await _wait(0.6)
	_show_kind(star_torch,Loki.MORNING_STAR)
	await _wait(7.0)

func _show_kind(torch: Plant023TorchWood, kind: int) -> void:
	var bullet: Bullet000NormBase = _shot(GREEN,torch.global_position + Vector2(5,-37.5),torch.lane)
	torch.capture_infusion().grant(bullet)
	_check(Loki.morph(bullet,kind),"show genuine payload %d" % kind)
