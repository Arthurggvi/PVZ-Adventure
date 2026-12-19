## 石楠真实战场边界：固定伤害、击杀归属、正常消失与异常清场。
extends "res://tests/adventure/test_heath_seeker_promotions.gd"

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("heath-audit"), "isolated"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if await _open_board():
		await _blast_cases()
		await _boss_burst_case()
		await _flow_case()
		await _live_flight()
	print("HEATH_EDGES=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _blast_cases() -> void:
	var plant: Heath = _heath(4,3)
	plant.set_physics_process(false)
	var victim: Zombie000Base = _spawn(_at(2,5),90)
	var near: Zombie000Base = _spawn(_at(2,5),10000)
	var far: Zombie000Base = _spawn(_at(2,8),10000)
	await _frames(6)
	var dart: HeathSeekerDart = _fire(plant,victim)
	dart._on_area_2d_attack_area_entered(victim.hurt_box_component.hurt_box_real)
	dart.queue_free() # Exclude subsequent direct piercing from the blast-only assertion.
	await _frames(3)
	_check(near.hp_component.curr_hp==9400,"kill burst 600")
	_check(far.hp_component.curr_hp==10000,"kill burst bounded")
	await _clear()

	plant = _heath(8)
	plant.set_physics_process(false)
	near = _spawn(_at(2,5),10000)
	far = _spawn(_at(2,8),10000)
	await _frames(6)
	dart = _fire(plant,near)
	dart._finish_projectile(Bullet000NormBase.ExitCause.RANGE)
	dart._finish_projectile(Bullet000NormBase.ExitCause.RANGE)
	await _frames(3)
	_check(near.hp_component.curr_hp==8800,"fanfare once 1200")
	_check(far.hp_component.curr_hp==10000,"fanfare bounded")
	dart = _fire(plant,near)
	dart.queue_free()
	await _frames(3)
	_check(near.hp_component.curr_hp==8800,"cleanup no fanfare")
	dart = _fire(plant,near)
	dart._shot.round_index -= 1
	dart._finish_projectile(Bullet000NormBase.ExitCause.RANGE)
	await _frames(3)
	_check(near.hp_component.curr_hp==8800,"old round no fanfare")
	await _clear()

func _flow_case() -> void:
	var plant: Heath = _heath(1,1,true)
	if not is_instance_valid(plant):
		return
	plant.set_physics_process(false)
	var victims: Array[Zombie000Base] = []
	for i: int in range(25):
		victims.append(_spawn(_at(i%5,5+i%3),90))
	await _frames(6)
	var initial: float = _card._cool_timer
	for zombie: Zombie000Base in victims:
		var dart: HeathSeekerDart = _fire(plant,zombie)
		dart._on_area_2d_attack_area_entered(zombie.hurt_box_component.hurt_box_real)
		dart.queue_free()
	_check(plant._volley._credited.size()==25,"25 real kills")
	_check(plant._volley._refunds==20,"refund capped 20")
	_check(is_equal_approx(initial-_card._cool_timer,20.0),"actual card cooldown refunded 20")
	var old: float = _card._cool_timer
	plant._volley.credit(victims[0])
	_check(is_equal_approx(old,_card._cool_timer),"duplicate death no refund")
	await _clear()

	plant = _heath(1,1,true)
	plant.set_physics_process(false)
	var next: Zombie000Base = _spawn(_at(2,5),90)
	await _frames(6)
	var dart: HeathSeekerDart = _fire(plant,next)
	_card.complete_placement()
	old = _card._cool_timer
	dart._on_area_2d_attack_area_entered(next.hurt_box_component.hurt_box_real)
	_check(is_equal_approx(old,_card._cool_timer),"old volley cannot refund new use")
	await _clear()

func _live_flight() -> void:
	var enemy: Zombie000Base = _spawn(_at(0,7),100000)
	var ally: Zombie000Base = _spawn(_at(1,5),100000,true)
	await _frames(6)
	var plant: Heath = _heath(0)
	await _frames(310)
	_check(enemy.hp_component.curr_hp<100000,"actual cross lane homing")
	_check(ally.hp_component.curr_hp==100000,"hypno excluded")
	_check(not is_instance_valid(plant) or plant.is_death,"mother removed")
	print("HEATH_FLIGHT loss=",100000-enemy.hp_component.curr_hp)
	await _clear()

## 使用真实黑将军的受击入口核对引爆的 Boss 减半系数。
func _boss_burst_case() -> void:
	var plant: Heath = _heath(4,3) # 仅使用引爆路线，排除折锐目标修正。
	plant.set_physics_process(false)
	var boss: ZB002BlackGeneral = await _boss(_at(2,6)) # 真正生成的 Boss，不使用模拟血池。
	if not is_instance_valid(boss):
		await _clear()
		return
	await _frames(6)
	plant._volley.begin(RepeaterShotContext.from_plant(plant))
	var point: Vector2 = AdventureJalapenoFootprint.hit_center(boss) # 真实受击区域中心。
	var row: int = _game.zombie_manager.get_boss_lane_at_y(point.y) # 命中行用于计算真实格距。
	var before: int = boss.hp_component.curr_hp # 减半测试前的血量。
	preload("res://scripts/adventure/research/heath_seeker_volley.gd")._blast(plant._volley,point,row,600,true)
	var half_loss: int = before - boss.hp_component.curr_hp # 原生 Boss 结算后的实际损失。
	before = boss.hp_component.curr_hp
	preload("res://scripts/adventure/research/heath_seeker_volley.gd")._blast(plant._volley,point,row,600,false)
	var full_loss: int = before - boss.hp_component.curr_hp # 相同位置、相同基础伤害的对照组。
	print("HEATH_BOSS half=",half_loss," full=",full_loss)
	_check(half_loss>0 and absi(half_loss*2-full_loss)<=1,"boss kill burst half damage")
	await _clear()
