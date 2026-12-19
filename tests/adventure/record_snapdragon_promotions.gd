## 正式草坪内录制五种火焰颜色、处决、火浪和连发；不写正式存档。
extends "res://tests/adventure/test_snapdragon_promotions.gd"

var _title: Label
var _sub: Label

func _run() -> void:
	if not OS.get_user_data_dir().contains("snapdragon-audit"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if not await _open_board():
		get_tree().quit(1)
		return
	Global.config_service.display_zombie_HP_label=true
	_make_caption()
	await _show("01 / 烈焰 · 煞星","四格攻击 / 紫色火焰 / 双倍防具目标伤害",0,2,4.3)
	await _show("02 / 屠龙 · 破军","连续喷火 / 暗红色 / 灼烧与引爆",3,2,5.4)
	await _show("03 / 血炎 · 斩戈","猩红火焰 / 无视防具 / 低血量焚化",0,4,4.5)
	await _show("04 / 冥炎 · 火浪","六格推进 / 黑红白冥炎 / 连锁火浪",14,4,6.0)
	print("SNAPDRAGON_RECORD_DONE failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

func _make_caption() -> void:
	var layer:=CanvasLayer.new()
	layer.layer=100
	add_child(layer)
	var strip:=ColorRect.new()
	strip.color=Color(0.08,0.06,0.06,0.9)
	strip.position=Vector2(245,9)
	strip.size=Vector2(570,62)
	layer.add_child(strip)
	_title=Label.new()
	_title.position=Vector2(258,12)
	_title.add_theme_font_size_override("font_size",23)
	_title.add_theme_color_override("font_color",Color("ffe7c7"))
	layer.add_child(_title)
	_sub=Label.new()
	_sub.position=Vector2(259,43)
	_sub.add_theme_font_size_override("font_size",15)
	_sub.add_theme_color_override("font_color",Color("f0beb4"))
	layer.add_child(_sub)

func _show(title: String, subtitle: String, route: int, tiers: int, seconds: float) -> void:
	_title.text=title
	_sub.text=subtitle
	var plant: Dragon=_dragon(2,1,route,tiers)
	var columns: int=Rules.columns(plant._rules)
	for row: int in [1,2,3]:
		for col: int in range(2,mini(8,columns+2)):
			var hp: int=2400
			if title.begins_with("03") and col==2:
				hp=10000
			elif title.begins_with("04") and col<=4:
				hp=100 if col==2 else 450
			var enemy: Zombie000Base=_enemy(row,col,hp)
			if title.begins_with("03") and col==2:
				enemy.hp_component.curr_hp=1700
			if title.begins_with("01") and col==3:
				var health:=enemy.hp_component as HpComponentZombie
				health.max_hp_armor1=1000
				health.curr_hp_armor1=1000
	plant._cooldown=0.15
	plant.set_physics_process(true)
	await get_tree().create_timer(seconds,false).timeout
	await _clear()
