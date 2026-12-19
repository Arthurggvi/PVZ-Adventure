## 实机演示：实际卡槽用卡、实际占格、吞噬、收益与召唤，不伪造战斗结果。
extends "res://tests/adventure/test_grave_buster_promotions.gd"

var _heading: Label
var _detail: Label

func _run() -> void:
	if not OS.get_user_data_dir().contains("grave-buster-audit"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if not await _open_board():
		get_tree().quit(1)
		return
	seed(121209)
	Global.config_service.display_zombie_HP_label = true
	_create_caption()
	await _basic()
	await _targets_demo()
	await _summons_demo()
	await _cancel_demo()
	await _reset()
	print("GRAVE_RECORD_DONE failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _create_caption() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var strip := ColorRect.new()
	strip.position = Vector2(403, 0)
	strip.size = Vector2(657, 51)
	strip.color = Color("#29221eef")
	layer.add_child(strip)
	_heading = Label.new()
	_heading.position = Vector2(414, 1)
	_heading.add_theme_font_size_override("font_size", 20)
	_heading.add_theme_color_override("font_color", Color("#fff1c1"))
	layer.add_child(_heading)
	_detail = Label.new()
	_detail.position = Vector2(415, 27)
	_detail.add_theme_font_size_override("font_size", 15)
	_detail.add_theme_color_override("font_color", Color("#d6e8cc"))
	layer.add_child(_detail)

func _title(title: String, detail: String) -> void:
	_heading.text = title
	_detail.text = detail
	print("GRAVE_RECORD ", title)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout

func _basic() -> void:
	_title("01 / 安息 · 阳光转化 / 回忆 · 大富翁", "上方：3秒吞噬 + 125阳光       下方：4.5秒吞噬 + 5枚金币")
	var upper: PlantCell = _at(1, 3)
	var lower: PlantCell = _at(3, 6)
	upper.create_tombstone(PVZ2)
	lower.create_tombstone(DUKE)
	await _wait(0.9)
	_use(upper, ["rest","solar"])
	_use(lower, ["memory","rich"])
	await _wait(6.0)
	await _reset()

func _targets_demo() -> void:
	_title("02 / 植物回收 · 清理服务", "上方：回收豌豆，双倍返阳       下方：吞噬499血僵尸")
	var upper: PlantCell = _at(1, 3)
	var lower: PlantCell = _at(3, 6)
	var victim: Plant000Base = upper.create_plant(PEASHOOTER, false, true)
	var zombie: Zombie000Base = _spawn(lower, 499)
	await _wait(0.6)
	if is_instance_valid(zombie):
		var plant_eater: Plant012GraveBuster = _use(upper, ["rest","solar","recycle"])
		var zombie_eater: Plant012GraveBuster = _use(lower, ["memory","rich","cleanup"])
		await _wait(2.5)
		_check(is_instance_valid(plant_eater) and is_instance_valid(plant_eater._eating_visual._digest_pose), "plant actual art captured")
		_check(is_instance_valid(victim) and is_zero_approx(victim.body.modulate.a), "original plant hidden during absorption")
		await _wait(1.35)
		_check(is_instance_valid(zombie_eater) and is_instance_valid(zombie_eater._eating_visual._digest_pose), "zombie actual art captured")
		_check(is_instance_valid(zombie) and is_zero_approx(zombie.hp_component.modulate.a), "zombie health bar not detached")
		await _wait(2.15)
	await _reset()

func _summons_demo() -> void:
	_title("03 / 大变活人 · 大变死人", "上方：10星随机四转植物       下方：随机五阶魅惑僵尸")
	var upper: PlantCell = _at(1, 3)
	var lower: PlantCell = _at(3, 6)
	upper.create_tombstone(PVZ2)
	lower.create_tombstone(DUKE)
	await _wait(0.9)
	_use(upper, ["rest","solar","recycle","living"])
	_use(lower, ["rest","rich","cleanup","dead"])
	await _wait(6.0)

func _cancel_demo() -> void:
	for row: ZombieRow in _game.zombie_manager.all_zombie_rows:
		for node: Node in row.get_children():
			if node is Zombie000Base and node.is_hypno:
				node.retire_from_battle()
	await _reset()
	_title("04 / 吞噬中断", "铲除吞噬者：目标保留，吸入演出复原，不产出收益")
	var cell: PlantCell = _at(2, 4)
	var victim: Plant000Base = cell.create_plant(PEASHOOTER)
	await _wait(0.45)
	var eater: Plant012GraveBuster = _use(cell, ["rest","solar","recycle"])
	await _wait(2.65)
	if is_instance_valid(eater):
		eater.be_shovel_kill()
	await _wait(1.4)
	_check(is_instance_valid(victim) and is_instance_valid(victim.body) and victim.body.modulate.a > 0.99, "cancel restores real art")
