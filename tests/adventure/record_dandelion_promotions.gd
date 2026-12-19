## 录制真实草坪上的四组蒲公英转职表现；不改正式地图和出怪。
extends "res://tests/adventure/test_dandelion_promotions.gd"

var _caption: Label
var _sub: Label

func _run() -> void:
	if not OS.get_user_data_dir().contains("dandelion-audit"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if not await _open_board():
		get_tree().quit(1)
		return
	Global.config_service.display_zombie_HP_label=true
	_caption_layer()
	await _show_skyline()
	await _show_air()
	await _show_split_dust()
	await _show_wind()
	print("DANDELION_RECORD_DONE failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

func _caption_layer() -> void:
	var layer := CanvasLayer.new()
	layer.layer=100
	add_child(layer)
	var strip := ColorRect.new()
	strip.color=Color(0.07,0.12,0.085,0.90)
	strip.position=Vector2(290,10)
	strip.size=Vector2(620,58)
	layer.add_child(strip)
	_caption=Label.new()
	_caption.position=Vector2(302,13)
	_caption.add_theme_font_size_override("font_size",21)
	_caption.add_theme_color_override("font_color",Color("fff0bc"))
	layer.add_child(_caption)
	_sub=Label.new()
	_sub.position=Vector2(303,40)
	_sub.add_theme_font_size_override("font_size",14)
	_sub.add_theme_color_override("font_color",Color("d7e9cc"))
	layer.add_child(_sub)

func _title(title: String, sub: String) -> void:
	_caption.text=title
	_sub.text=sub
	print("DANDELION_RECORD ",title)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,false).timeout

func _show_skyline() -> void:
	_title("01 / 伊始之风 · 扫春 · 映霞 · 天际","四重索敌 / 四段连发 / 暖金灼烧与3×3溅射")
	var plant: PlantScript = _dandelion(2,2,0)
	for row: int in [1,2,3]:
		_enemy(row,5)
		_enemy(row,6)
	await _wait(8.0)
	await _clear()

func _show_air() -> void:
	_title("02 / 岚外岚 · 落英 · 映霞 · 天际","跨全行索敌 / 青色漂移种子 / 对空穿透")
	var plant: PlantScript = _dandelion(2,2,3)
	for row: int in [0,1,3,4]:
		_enemy(row,4,row==0 or row==4)
		_enemy(row,6)
	await _wait(8.0)
	await _clear()

func _show_split_dust() -> void:
	_title("03 / 伊始之风 · 落英 · 灯火 · 尘埃","紫色穿透种子 / 每次命中分裂 / 实际眩晕")
	var plant: PlantScript = _dandelion(2,1,14)
	for col: int in range(3,9):
		_enemy(2,col)
	for row: int in [1,3]:
		_enemy(row,5)
		_enemy(row,7)
	await _wait(10.0)
	await _clear()

func _show_wind() -> void:
	_title("04 / 三叶草联动","吹散12颗小种子 / 绒球再生 / 恢复正常攻击")
	var plant: PlantScript = _dandelion(2,2,0)
	for row: int in [1,2,3]:
		_enemy(row,5)
	await _wait(0.5)
	var clover: Plant000Base = _at(3,1).create_plant(BLOVER,false,false,false,false)
	_check(is_instance_valid(clover),"record actual blover")
	await _wait(12.0)
	await _clear()
