## 录制真实战斗。字幕只标记技能；所有弹道、伤害、抛飞均由正式运行时代码执行。
extends "res://tests/adventure/test_umbrella_promotions.gd"

var _title: Label
var _detail: Label

func _run() -> void:
	if not OS.get_user_data_dir().contains("umbrella-audit"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if not await _open_board():
		get_tree().quit(1)
		return
	Global.config_service.display_zombie_HP_label=true
	Global.config_service.display_plant_HP_label=true
	_overlay()
	await _reflect_scene()
	await _protection_scene()
	await _repel_scene()
	print("UMBRELLA_RECORD_DONE failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

func _overlay() -> void:
	var layer:=CanvasLayer.new()
	layer.layer=100
	add_child(layer)
	var strip:=ColorRect.new()
	strip.color=Color(0.055,0.105,0.075,0.92)
	strip.position=Vector2(202,488)
	strip.size=Vector2(660,62)
	layer.add_child(strip)
	_title=Label.new()
	_title.position=Vector2(216,491)
	_title.add_theme_font_size_override("font_size",22)
	_title.add_theme_color_override("font_color",Color("e3ffc3"))
	layer.add_child(_title)
	_detail=Label.new()
	_detail.position=Vector2(218,524)
	_detail.add_theme_font_size_override("font_size",14)
	_detail.add_theme_color_override("font_color",Color("c8e6b0"))
	layer.add_child(_detail)

func _caption(title: String,detail: String) -> void:
	_title.text=title
	_detail.text=detail
	print("UMBRELLA_RECORD ",title)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,false).timeout

func _reflect_scene() -> void:
	_caption("01 / 反弹 · 魔弹","裂荚后头自动索敌 · 星弹追踪 · 豌豆贯穿 · 敌方篮球消耗耐久")
	var a:=_promoted(0,2,["reflect","commander","flower_guard","magic"])
	var b:=_promoted(1,2,["reflect","commander","flower_guard","magic"])
	_at(0,4).create_plant(P.P029SplitPea,false,false)
	_at(1,4).create_plant(P.P030StarFruit,false,false)
	for row: int in [0,1]:
		for col: int in [6,7,8]:
			_spawn(_at(row,col),10000)
	await _wait(0.6)
	if a==null or b==null:
		_check(false,"record reflection guards")
		return
	var p: Vector2=Reflect.bounds(a).get_center()
	for i: int in range(4):
		_shot(Pea,p+Vector2(95,0),Vector2.LEFT,a.lane)
		_shot(Star,Reflect.bounds(b).get_center()+Vector2(85,0),Vector2.LEFT,b.lane)
		if i==1 or i==3:
			_ball(a,false)
		await _wait(0.65)
	await _wait(1.2)
	await _clean_shots()
	await _clear()

func _protection_scene() -> void:
	_caption("02 / 只手遮天 · 是，长官！ · 护花使者","5×5 原生防护 / 3×3 爆炸吸收 / 3×3 攻速提升")
	var guard:=_promoted(0,3,["canopy","commander","flower_guard"])
	var near:=_at(1,4).create_plant(P.P001PeaShooterSingle,false,false)
	var outer:=_at(0,5).create_plant(P.P001PeaShooterSingle,false,false)
	_spawn(_at(0,8),10000)
	_spawn(_at(1,8),10000)
	await _wait(0.65)
	if guard==null or near==null or outer==null:
		_check(false,"record protection plants")
		return
	for i: int in range(2):
		var scope:=CombatHitScope.for_plant_attack(null,CombatHitScope.PlantImpact.EXPLOSION)
		near.be_attacked_bullet(80,BulletRegistry.AttackMode.Norm,false,false,0,-1,null,scope)
		outer.be_attacked_bullet(80,BulletRegistry.AttackMode.Norm,false,false,0,-1,null,scope)
		_ball(outer,false)
		await _wait(1.05)
	await _clean_shots()
	await _clear()

func _repel_scene() -> void:
	_caption("03 / 禁止入内 · 退后！ · 陷死","原生抛飞续接 · 覆盖内植物被咬触发 · 5×5 区域回击")
	var guard:=_promoted(0,3,["canopy","no_entry","back_off","trap"])
	var victim:=_at(0,5).create_plant(P.P004WallNut,false,false)
	var z:=_spawn(_at(0,5),5000)
	var near:=_spawn(_at(1,4),5000)
	var outer:=_spawn(_at(0,6),5000)
	await _wait(0.6)
	if guard==null or victim==null:
		_check(false,"record repel plants")
		return
	near.move_component.apply_forced_displacement(Vector2(-30,0),0.35,65.0)
	await _wait(0.9)
	var bite:=z.attack_component as AttackComponentZombieNorm
	bite._apply_bite(victim,10)
	await _wait(1.2)
	outer.move_component.apply_forced_displacement(Vector2(-100,0),0.6,75.0)
	await _wait(1.1)
	await _clear()
