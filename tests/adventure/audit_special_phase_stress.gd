## 学校五类特殊载荷的真实满阵压力审计；不强制发射、不人为注入弹药。
extends "res://tests/adventure/audit_phase_payload_lifetime.gd"

## 本次进入战场的真实弹体数量，按物理步记录，包含合法派生。
var _births: Dictionary[int,int] = {}
## 物理步采样耗时，单位毫秒；固定步长下仅用于本次无图形压力诊断。
var _samples: Array[float] = []
## 执行凭证每步消费峰值；不等于所有派生弹体数量。
var _peak_tasks: int = 0
## 战场登记弹体与全树节点峰值。
var _peak_live: int = 0
var _peak_nodes: int = 0

func _run() -> void:
	seed(20261207)
	if not OS.get_user_data_dir().contains("school_phase_20261205"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String="phase-stress-"+str(Time.get_ticks_usec())
	if not (Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user()):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(2)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"special_phase_stress")
	_runtime.remaining=60.0
	# 六行五列真实四转阵容，海神位于靠敌侧。
	var kinds: Array[String]=["star","cactus","boomerang","dandelion","poseidon"]
	var plants: int=0
	var enemies: Array[Zombie000Base]=[]
	for row: int in range(6):
		for col: int in range(kinds.size()):
			var cfg: Array=_case(kinds[col])
			var profile: PlantSpawnProfile=_profile(int(cfg[0]),cfg[1])
			if not _check(profile!=null,"legal full chain"):
				get_tree().quit(2)
				return
			var cell: PlantCell=_game.board.cell_at(Vector2i(row,col))
			var plant: Plant000Base=cell.create_plant(int(cfg[0]),false,false,false,false,profile,PlantCell.PlacementOrigin.LevelSetup)
			if not _check(is_instance_valid(plant),"natural deployment"):
				get_tree().quit(2)
				return
			plants+=1
		for col: int in range(6,9):
			enemies.append(_fixed_enemy(row,col))
	_game.bullets.child_entered_tree.connect(func(child: Node):
		if child is Bullet000NormBase:
			var frame: int=Engine.get_physics_frames()
			_births[frame]=_births.get(frame,0)+1
	)
	await _sample_steps(480)
	var queued: int=_runtime.combat_queue.pending_count()+_runtime.payload_buffer.pending_count()
	_check(queued>0,"natural stored full array attacks")
	_check(_births.is_empty(),"no actual projectile nodes produced in mist")
	_check(_health(enemies)==enemies.size()*100000,"no monochrome damage")
	_report("mist")
	_runtime.request_switch()
	if not await _wait_settle(Runtime.Phase.FILM):
		get_tree().quit(2)
		return
	_runtime.remaining=60.0
	await _sample_steps(480)
	_report("film")
	var remaining: int=_runtime.combat_queue.pending_count()+_runtime.payload_buffer.pending_count()
	_check(remaining==0,"all stored attacks consumed")
	_check(_peak_tasks<=8,"per-step credential budget")
	var damage: int=enemies.size()*100000-_health(enemies)
	for row: int in range(6):
		var row_damage: int=0
		for enemy: Zombie000Base in enemies:
			if enemy.lane==row:
				row_damage+=100000-enemy.hp_component.curr_hp
		_check(row_damage>0,"row "+str(row)+" took real damage")
	var peak_birth: int=0
	for count: int in _births.values():
		peak_birth=maxi(peak_birth,count)
	_runtime.request_switch()
	if not await _wait_settle(Runtime.Phase.MONOCHROME):
		get_tree().quit(2)
		return
	_runtime.remaining=60.0
	var frozen: int=_health(enemies)
	await _frames(90)
	_check(_health(enemies)==frozen,"no residual mist damage")
	print("SPECIAL_STRESS_RESULT plants=",plants," enemies=",enemies.size()," queued=",queued," remaining=",remaining," damage=",damage," peak_tasks=",_peak_tasks," peak_birth=",peak_birth," peak_live=",_peak_live," peak_nodes=",_peak_nodes," failures=",_failures)
	get_tree().quit(int(_failures>0))

## [param steps] 为固定逻辑步数；每步记录真实耗时与峰值，正式游戏无额外采样。
func _sample_steps(steps: int) -> void:
	for i: int in range(steps):
		var begin: int=Time.get_ticks_usec()
		var before: int=_runtime.combat_queue.released_count
		await _frames(1)
		_samples.append(float(Time.get_ticks_usec()-begin)/1000.0)
		_peak_tasks=maxi(_peak_tasks,_runtime.combat_queue.released_count-before)
		_peak_live=maxi(_peak_live,_runtime._projectiles.count())
		_peak_nodes=maxi(_peak_nodes,get_tree().get_node_count())

func _report(label: String) -> void:
	_samples.sort()
	var n: int=_samples.size()
	print("SPECIAL_STRESS_METRIC ",label," p50_ms=",_samples[ceili(n*0.5)-1]," p95_ms=",_samples[ceili(n*0.95)-1]," p99_ms=",_samples[ceili(n*0.99)-1])
	_samples.clear()

func _health(enemies: Array[Zombie000Base]) -> int:
	var total: int=0
	for enemy: Zombie000Base in enemies:
		if is_instance_valid(enemy):
			total+=enemy.hp_component.curr_hp
	return total
