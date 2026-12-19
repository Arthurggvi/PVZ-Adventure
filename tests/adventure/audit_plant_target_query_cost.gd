## 严审专用微基准：真实飞艇20株散射胆小菇、120个身后目标。
## 暂停战斗只测同步查询；不代表完整渲染帧或安卓性能。
extends "res://tests/adventure/test_plant_target_scope.gd"

func _run() -> void:
	seed(20261206)
	if not await _open():
		get_tree().quit(2)
		return
	var cells: Array[PlantCell] = []
	for col: int in range(8,17):
		for row: int in range(5):
			var cell: PlantCell = _game.board.cell_at(Vector2i(row,col))
			if is_instance_valid(cell):
				cells.append(cell)
				var surface := cell.get_parent() as BoardSurface
				surface.move_to(surface.definition.origin,0.0)
	var weapons: Array[DetectComponent] = []
	for cell: PlantCell in cells:
		if weapons.size()>=20:
			break
		var plant: Plant000Base = _plant(14,cell.row_col,_profile(14,["promotion_scaredy_day_patience","promotion_scaredy_decay_hunger"]))
		if not is_instance_valid(plant):
			continue
		var attack := plant.get_node("AttackComponent") as AttackComponentBulletBase
		attack.bullet_attack_cd_timer.manual_paused=true
		weapons.append(attack.detect_component)
	for i: int in 120:
		_spawn(1,i%5,150.0+float(i/5)*7.0)
	await _steps(12)
	get_tree().paused=true
	var eligible: int = _game.plant_target_query.field_targets(_game,1).size()
	var native_nonempty: int = 0
	var extra_nonempty: int = 0
	for weapon: DetectComponent in weapons:
		native_nonempty+=int(not weapon.active_candidates(true).is_empty())
		extra_nonempty+=int(is_instance_valid(weapon.first_active_target()))
	print("QUERY_COST_FIXTURE weapons=",weapons.size()," eligible=",eligible," native_nonempty=",native_nonempty," extra_nonempty=",extra_nonempty)
	if weapons.size()!=20 or eligible!=120 or native_nonempty!=0 or extra_nonempty!=0:
		get_tree().quit(2)
		return
	# 同一物理步、不推进僵尸；两种查询交替执行，排除首次索引构建。
	var native: Array[float] = []
	var extended: Array[float] = []
	for batch: int in 15:
		var start: int = Time.get_ticks_usec()
		for weapon: DetectComponent in weapons:
			weapon.active_candidates(true)
		native.append(float(Time.get_ticks_usec()-start)/1000.0)
		start=Time.get_ticks_usec()
		for weapon: DetectComponent in weapons:
			weapon.first_active_target()
		extended.append(float(Time.get_ticks_usec()-start)/1000.0)
	native.sort()
	extended.sort()
	print("QUERY_COST_REPORT ",JSON.stringify({"weapons":weapons.size(),"eligible":eligible,"batches":15,
		"native_20_p50_ms":native[7],"native_20_max_ms":native[-1],"extended_20_p50_ms":extended[7],"extended_20_max_ms":extended[-1],
		"native_20_samples":native,"extended_20_samples":extended}))
	get_tree().paused=false
	get_tree().quit(0)
