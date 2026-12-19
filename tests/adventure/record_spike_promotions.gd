## 真正战斗录像，测试卡和定点敌人用于展示所有关键视觉，不修改正式关卡。
extends "res://tests/adventure/test_spike_promotions.gd"

var _caption: Label
var _sub: Label

func _run()->void:
	if not OS.get_user_data_dir().contains("spike-audit"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if not await _open_board():
		get_tree().quit(1)
		return
	Global.config_service.display_zombie_HP_label=true
	Global.config_service.display_plant_HP_label=true
	_create_caption()
	await _show_frost_earth()
	await _show_voltage()
	await _show_defense()
	print("SPIKE_RECORD_DONE failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

func _create_caption()->void:
	var layer:=CanvasLayer.new()
	layer.layer=100
	add_child(layer)
	var strip:=ColorRect.new()
	strip.color=Color(0.055,0.095,0.065,0.86)
	strip.position=Vector2(290,127)
	strip.size=Vector2(620,58)
	layer.add_child(strip)
	_caption=Label.new()
	_caption.position=Vector2(302,131)
	_caption.add_theme_font_size_override("font_size",21)
	_caption.add_theme_color_override("font_color",Color("e9f5cb"))
	layer.add_child(_caption)
	_sub=Label.new()
	_sub.position=Vector2(303,158)
	_sub.add_theme_font_size_override("font_size",14)
	_sub.add_theme_color_override("font_color",Color("c5dfba"))
	layer.add_child(_sub)

func _title(title: String,sub: String)->void:
	_caption.text=title
	_sub.text=sub
	print("SPIKE_RECORD ",title)

func _wait(seconds: float)->void:
	await get_tree().create_timer(seconds,false).timeout

## 第一只敌人单独站在地刺右侧，随后加入拥挤目标。
func _show_frost_earth()->void:
	_title("01 / 荆棘之路 · 冻结之刺 · 大地之棘","双倍攻速 / 冰晶棘刺 / 多目标伤害")
	var plant: Plant022Caltrop=await _promoted(_at(2,4),["thorn_road","frost","execution","earth"])
	var a: Zombie000Base=_enemy(NORM,_at(2,4),12000)
	a.global_position.x+=28
	await _wait(2.0)
	_check(a.hp_component.curr_hp<12000,"record frost actually hits")
	for i: int in range(4):
		var z: Zombie000Base=_enemy(NORM,_at(2,4),8000)
		z.global_position.x+=18+float(i)*6.0
		z.global_position.y+=float(i)*2.0
	await _wait(3.0)
	await _clear()

func _show_voltage()->void:
	_title("02 / 道阻且长 · 电压棘刺","真实击退与感电链 / 金色地棘随目标数生长")
	var plant: Plant022Caltrop=await _promoted(_at(2,4),["thorn_road","long_road","voltage","earth"])
	var target: Zombie000Base=_enemy(NORM,_at(2,4),7000)
	target.global_position.x+=8
	var neighbor: Zombie000Base=_enemy(NORM,_at(2,5),7000)
	var extra: Zombie000Base=_enemy(NORM,_at(1,5),7000)
	await _wait(2.0)
	for i: int in range(3):
		var next: Zombie000Base=_enemy(NORM,_at(2,4),5500)
		next.global_position.x+=12.0+float(i)*7.0
	await _wait(2.5)
	_check(is_instance_valid(_game.bullets.get_node_or_null(^"CactusBattleEffects")),"record shared voltage")
	await _clear()

func _show_defense()->void:
	_title("03 / 冕 · 意志","车辆扎刺 / 每次消耗40%最大生命 / 剩余耐久可见")
	var plant: Plant022Caltrop=await _promoted(_at(2,4),["crown","frost","execution","will"])
	var hp: int=plant.hp_component.max_hp
	await _wait(0.7)
	for i: int in range(3):
		var car: Zombie000Base=_enemy(CAT if i==1 else ICE,_at(2,4))
		await _wait(1.6)
		var expected: int=maxi(1,hp-floori(hp*0.4)*(i+1))
		_check(is_instance_valid(plant) and not plant.is_death and plant.hp_component.curr_hp==expected,"record crush %d HP %d" % [i+1,expected])
		_check(is_instance_valid(car) and car.is_death,"record vehicle pop")
		print("SPIKE_RECORD CRUSH ",i+1," HP=",plant.hp_component.curr_hp)
	_title("04 / 意志 · 锁血","1 HP · 金白棘芒与真实倒计时 · 时间到后死亡")
	var runtime: Node=plant.get_node(^"SpikePromotionEffects")
	_check(bool(runtime.get("_will_active")),"record will active")
	await _wait(1.0)
	var target: Zombie000Base=_enemy(NORM,_at(2,4),10000)
	target.global_position.x+=28
	await _wait(10.0)
	_check(not is_instance_valid(plant) or plant.is_death,"record will actually expires")
	await _wait(0.65)
