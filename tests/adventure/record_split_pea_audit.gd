## 实机录制：正式草坪、真实卡片与两侧敌人，不修改正式关卡或存档。
extends "res://tests/adventure/split_pea_audit_board.gd"

var _title: Label
var _sub: Label

func _run() -> void:
	if not OS.get_user_data_dir().contains("split-audit"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if not await _open_board():
		get_tree().quit(1)
		return
	_create_header()
	print("SPLIT_VIDEO_START ",Engine.get_process_frames())
	await _show(-1,"BASE / 独立索敌","前方 1 发 · 后方 2 发 · 150 阳光")
	await _show(0,"K K K K / 正向火力","前方 6 发 · 后方 2 发 · 攻速 +60%")
	await _show(15,"2 2 2 2 / 逆向火力","前方 1 发 · 后方 10 发 · 攻速 +30%")
	print("SPLIT_VIDEO_DONE ",Engine.get_process_frames())
	get_tree().quit(0)

func _create_header() -> void:
	var layer:=CanvasLayer.new()
	layer.layer=100
	add_child(layer)
	var strip:=ColorRect.new()
	strip.position=Vector2(230,112)
	strip.size=Vector2(606,62)
	strip.color=Color(0.035,0.07,0.04,0.91)
	layer.add_child(strip)
	_title=Label.new()
	_title.position=Vector2(246,116)
	_title.add_theme_font_size_override("font_size",23)
	_title.add_theme_color_override("font_color",Color("eef9d6"))
	layer.add_child(_title)
	_sub=Label.new()
	_sub.position=Vector2(247,145)
	_sub.add_theme_font_size_override("font_size",16)
	_sub.add_theme_color_override("font_color",Color("b8eab7"))
	layer.add_child(_sub)

func _show(mask: int,title: String,sub: String) -> void:
	_title.text=title
	_sub.text=sub
	var plant: Plant029SplitPea=_make(mask,0 if mask<0 else 10)
	if not is_instance_valid(plant):
		return
	_target(2,7)
	_target(2,1)
	await _ticks(8)
	plant.attack_component.set_cancel_attack()
	plant.attack_component.bullet_attack_cd_timer.stop()
	plant.attack_component._rear_only_phase=false
	plant.attack_component.bullet_attack_cd_timer.start_scaled(0.05)
	await _ticks(155)
	await _reset()
