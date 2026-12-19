## 同一生产棋盘逐级提高敌人数；纯索敌同步微基准，不是整场 FPS。
extends "res://tests/adventure/test_plant_target_scope.gd"

func _run() -> void:
	seed(20261206)
	if not await _open():
		get_tree().quit(2)
		return
	var weapons: Array[DetectComponent] = []
	for col: int in range(8,17):
		for row: int in range(5):
			var cell: PlantCell=_game.board.cell_at(Vector2i(row,col))
			if cell==null or weapons.size()>=20:
				continue
			var surface:=cell.get_parent() as BoardSurface
			surface.move_to(surface.definition.origin,0.0)
			var plant: Plant000Base=_plant(14,cell.row_col,_profile(14,["promotion_scaredy_day_patience","promotion_scaredy_decay_hunger"]))
			if not is_instance_valid(plant):
				continue
			var weapon:=plant.get_node("AttackComponent") as AttackComponentBulletBase
			weapon.bullet_attack_cd_timer.manual_paused=true
			weapons.append(weapon.detect_component)
	for batch: int in range(3):
		# 每批复用同一个狭窄身后区域，避免改变角域分布。
		for i: int in range(120):
			_spawn(1,i%5,150.0+float(i/5)*7.0)
		await _steps(12)
		get_tree().paused=true
		measure(weapons,120*(batch+1))
		get_tree().paused=false
	print("TARGET_DENSITY_RESULT failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

func measure(weapons: Array[DetectComponent], expected: int) -> void:
	var actual: int=_game.plant_target_query.field_targets(_game,1).size()
	var nonempty: int=0
	for weapon: DetectComponent in weapons:
		nonempty+=int(is_instance_valid(weapon.first_active_target()))
	_check(weapons.size()==20 and actual==expected and nonempty==0,"density exact fixture "+str(expected))
	var native: Array[float]=[]
	var total: Array[float]=[]
	for i: int in range(15):
		var start: int=Time.get_ticks_usec()
		for weapon: DetectComponent in weapons:
			weapon.active_candidates(true)
		native.append(float(Time.get_ticks_usec()-start)/1000.0)
		start=Time.get_ticks_usec()
		for weapon: DetectComponent in weapons:
			weapon.first_active_target()
		total.append(float(Time.get_ticks_usec()-start)/1000.0)
	native.sort()
	total.sort()
	print("DENSITY_REPORT ",JSON.stringify({"weapons":weapons.size(),"enemies":actual,"native_median":native[7],"native_max":native[-1],"extended_median":total[7],"extended_max":total[-1]}))
