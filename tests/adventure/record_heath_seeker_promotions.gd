## 正式草坪录制石楠实际出手与四种路线表现。
extends "res://tests/adventure/test_heath_seeker_promotions.gd"

var _title: Label
var _sub: Label

func _run() -> void:
	if not OS.get_user_data_dir().contains("heath-audit"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if not await _open_board():
		get_tree().quit(1)
		return
	Global.config_service.display_zombie_HP_label=true
	_caption()
	await _show("01 / 茂盛 · 折锐 · 凝冰 · 交响","26枚跨行飞镖 / 有防具目标增伤 / 深寒与脆弱",0)
	await _show("02 / 流转 · 碎花 · 凝冰 · 交响","20枚主弹 / 击杀后分裂小弹 / 来源卡冷却返还",3)
	await _show("03 / 茂盛 · 碎花 · 引爆 · 交响","26枚主弹 / 实际击杀引爆 / 小弹继续制导",6)
	await _show("04 / 茂盛 · 碎花 · 引爆 · 华彩","13枚主弹 / 每枚正常退场时爆裂",14)
	print("HEATH_RECORD_DONE failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

func _caption() -> void:
	var layer:=CanvasLayer.new()
	layer.layer=100
	add_child(layer)
	var strip:=ColorRect.new()
	strip.color=Color(0.055,0.09,0.08,0.91)
	strip.position=Vector2(232,9)
	strip.size=Vector2(610,64)
	layer.add_child(strip)
	_title=Label.new()
	_title.position=Vector2(246,12)
	_title.add_theme_font_size_override("font_size",23)
	_title.add_theme_color_override("font_color",Color("fff1c3"))
	layer.add_child(_title)
	_sub=Label.new()
	_sub.position=Vector2(248,45)
	_sub.add_theme_font_size_override("font_size",15)
	_sub.add_theme_color_override("font_color",Color("b6dfd0"))
	layer.add_child(_sub)

func _show(title: String, subtitle: String, route: int) -> void:
	_title.text=title
	_sub.text=subtitle
	for row: int in range(5):
		for col: int in [4,6,8]:
			var hp: int=4000 if route==0 else (220 if col==4 else (1200 if col==6 else 3000))
			var enemy: Zombie000Base=_spawn(_at(row,col),hp)
			if route==0 and col==4:
				var health:=enemy.hp_component as HpComponentZombie
				health.max_hp_armor1=1800
				health.curr_hp_armor1=1800
	await _frames(18)
	_heath(route,4,true)
	await get_tree().create_timer(5.0,false).timeout
	await _clear()
