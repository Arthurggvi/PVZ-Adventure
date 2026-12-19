## 使用真实战斗棋盘录制转职火炬，实际植物发射和碰撞，不使用模拟演出。
extends "res://tests/adventure/test_torchwood_promotions.gd"

var _caption: Label
var _sub: Label

func _run() -> void:
	if not OS.get_user_data_dir().contains("torchwood-audit"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if not await _open_board():
		get_tree().quit(1)
		return
	Global.config_service.display_zombie_HP_label = true
	_create_caption()
	await _element_routes()
	await _chaos()
	print("TORCHWOOD_RECORD_DONE failures=",_failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _create_caption() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var strip := ColorRect.new()
	strip.color = Color(0.06, 0.045, 0.10, 0.91)
	strip.position = Vector2(405, 0)
	strip.size = Vector2(550, 48)
	layer.add_child(strip)
	_caption = Label.new()
	_caption.position = Vector2(416,2)
	_caption.add_theme_font_size_override("font_size",20)
	_caption.add_theme_color_override("font_color",Color("fff0c5"))
	layer.add_child(_caption)
	_sub = Label.new()
	_sub.position = Vector2(417,28)
	_sub.add_theme_font_size_override("font_size",14)
	_sub.add_theme_color_override("font_color",Color("d4d8f0"))
	layer.add_child(_sub)

func _title(title: String, subtitle: String) -> void:
	_caption.text = title
	_sub.text = subtitle
	print("TORCHWOOD_RECORD ",title)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,false).timeout

func _pea(row: int, col: int) -> void:
	_at(row,col).create_plant(PEA,false,false)

func _targets(row: int) -> void:
	for col: int in [6,7,8]:
		var enemy: Zombie000Base = _zombie(NORM,row,col)
		enemy.hp_component.max_hp = 30000
		enemy.hp_component.curr_hp = 30000

func _element_routes() -> void:
	_title("01 / 灼火 · 感电 · 灭世","上：灼烧 / 引爆 / 震撼    下：感电 / 淬毒 / 吞没")
	for row: int in [0,1,4,5]:
		_pea(row,0)
		_pea(row,1)
		_targets(row)
	_promoted_torch(0,3,["scorch","detonate","shock","world_end"])
	_promoted_torch(1,3,["electrocute","venom","devour"])
	_promoted_torch(4,3,["electrocute","venom","shock","world_end"])
	_promoted_torch(5,3,["scorch","detonate","devour"])
	_promoted_torch(4,5,["scorch","detonate","devour","world_end"])
	await _wait(7.0)
	await _remove_shots()
	await _clear()

func _chaos() -> void:
	_title("02 / 洛基","原生弹药换形 · 晨星派生 · 真正的加农炮落弹")
	for row: int in [0,1,4,5]:
		_pea(row,0)
		_pea(row,1)
		_targets(row)
		_promoted_torch(row,3,["scorch","detonate","devour","loki"])
	# 这发确定性抽签仅用于覆盖罕见炮弹；仍通过正式洛基工厂与真实爆炸路径。
	var torch: Plant023TorchWood = _at(1,3).plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm] as Plant023TorchWood
	await _wait(1.2)
	var cannon_source: Bullet000NormBase = _shot(GREEN,torch.global_position+Vector2(5,-37.5),torch.lane)
	torch.capture_infusion().grant(cannon_source)
	Loki.morph(cannon_source,16)
	await _wait(7.0)
