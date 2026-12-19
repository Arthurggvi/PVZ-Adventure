## 晨星原生/数据碰撞、真实派生数量、跨行、租约清理和三线词条对照。
extends "res://tests/adventure/test_school_compact_pea.gd"

const Payload=preload("res://scripts/bullet/repeater_star_payload.gd")
const Rules=preload("res://scripts/bullet/three_pea_impact_rules.gd")
const Snapshot=preload("res://scripts/bullet/three_pea_impact_snapshot.gd")
var _source: Plant000Base
var _shot: RepeaterShotContext

func _run() -> void:
	var path: String=OS.get_user_data_dir().replace("\\","/").to_lower()
	if not _check(path.contains("/_review/school_phase_20261205/"),"isolated data"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String="school-star-"+str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(),"isolated profile"):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(1)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"school_star_equivalence")
	_runtime.remaining=60
	_runtime.request_switch()
	if not _check(await _wait_settle(Runtime.Phase.FILM),"film active"):
		get_tree().quit(1)
		return
	_runtime.remaining=60
	_source=_game.board.cell_at(Vector2i(5,0)).create_plant(CharacterRegistry.PlantType.P008PeaShooterDouble,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
	_shot=RepeaterShotContext.from_plant(_source)
	if not _check(_shot!=null and _shot.is_active(),"actual source snapshot"):
		get_tree().quit(1)
		return
	await _compare_stars()
	await _forks()
	await _compare_three()
	await _freeze()
	print("SCHOOL_STAR_RESULT failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

func _data(point: Vector2,direction: Vector2,generation: int,damage: int,birth: int=0) -> Payload:
	var data:=Payload.new()
	data.shot=_shot
	data.damage=damage
	data.generation=generation
	data.birth_target_id=birth
	data.color_index=2
	data.parameters={Param.BulletLane:5,Param.Position:_game.bullets.to_local(point),Param.Direction:direction,
		Param.IsActivateLane:false,Param.CanAttackZombieState:1,Param.DamageMultiplier:1.0,Param.AttackContext:_shot.attack_context}
	return data

func _compare_stars() -> void:
	var stars=_runtime.star_runtime
	for reverse: bool in [false,true]:
		# 跨行弹没有行限制；邻行受击区可重叠，故同一真实目标串行对照。
		var target: Zombie000Base=_cone(0 if not reverse else 3)
		await _frames(3)
		var dir: Vector2=Vector2.LEFT if reverse else Vector2.RIGHT
		var point: Vector2=target.hurt_box_component.hurt_box_real.global_position-dir*80
		var initial: Vector2i=_hp(target)
		var native: Bullet000NormBase=_data(point,dir,2,20).instantiate_native()
		native.call("attach_to_battle")
		await _frames(35)
		var native_loss: Vector2i=initial-_hp(target)
		_check(not is_instance_valid(native) or native.is_queued_for_deletion(),"native star consumed")
		var before: Vector2i=_hp(target)
		var hits: int=stars.hit_count
		_check(stars.submit(_data(point,dir,2,20)),"cross-row star accepted")
		await _frames(35)
		var data_loss: Vector2i=before-_hp(target)
		print("STAR_ARMOR_DIAG reverse=",reverse," native=",native_loss," data=",data_loss," hit_delta=",stars.hit_count-hits)
		_check(native_loss==data_loss and data_loss==Vector2i(0,20) and stars.hit_count==hits+1,"native and data star armor damage match")
		var excluded: Vector2i=_hp(target)
		_check(stars.submit(_data(target.hurt_box_component.hurt_box_real.global_position,dir,2,20,target.get_instance_id())),"birth-exclusion star")
		await _frames(16)
		_check(_hp(target)==excluded,"birth target excluded despite actual overlap")
		stars.clear()
		await _frames(2)

func _forks() -> void:
	var stars=_runtime.star_runtime
	var admitted: int=stars.admitted
	var point: Vector2=_game.board.cell_at(Vector2i(5,0)).get_spawn_global_position()+Vector2(0,-40)
	var parent: Payload=_data(point,Vector2.RIGHT,1,80)
	seed(7754)
	RepeaterStarFork.split_snapshot(parent.parameters,80,null,null,_shot,0,point)
	_check(stars._pending.size()==5,"root hit emits five frozen payloads")
	var angles: Array[float]=[]
	for data: Payload in stars._pending:
		_check(data.generation==1 and data.damage==32,"first-generation damage exact")
		angles.append(fposmod((data.parameters[Param.Direction] as Vector2).angle(),TAU))
	angles.sort()
	var min_gap: float=TAU
	for i: int in range(angles.size()):
		min_gap=minf(min_gap,fposmod(angles[(i+1)%angles.size()]-angles[i],TAU))
	_check(min_gap>=RepeaterStarFork.MIN_GAP-0.0001,"random angular gap preserved")
	await _frames(3)
	_check(stars.admitted-admitted==5,"five real server areas published")
	stars.clear()
	await _frames(2)
	var target: Zombie000Base=_cone(4)
	await _frames(3)
	var pos: Vector2=target.hurt_box_component.hurt_box_real.global_position
	var initial: Vector2i=_hp(target)
	admitted=stars.admitted
	var hits: int=stars.hit_count
	_check(stars.submit(_data(pos-Vector2(75,0),Vector2.RIGHT,1,20)),"first generation native contact")
	await _frames(30)
	_check(stars.admitted-admitted==4 and stars.hit_count==hits+1 and initial-_hp(target)==Vector2i(0,20),"one actual hit generates exactly three second-generation stars")
	for flight in stars._live:
		_check(flight.payload.generation==2 and flight.payload.damage==9 and flight.payload.birth_target_id==target.get_instance_id(),"second generation exact damage and birth identity")
	stars.clear()
	await _frames(2)

func _compare_three() -> void:
	var a: Zombie000Base=_spawn(0,9)
	var b: Zombie000Base=_spawn(1,9)
	await _frames(3)
	a.move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsDisable)
	b.move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsDisable)
	a.hp_component.max_hp=10000
	a.hp_component.curr_hp=10000
	b.hp_component.max_hp=10000
	b.hp_component.curr_hp=10000
	var rules:=Rules.new()
	rules.configure({"kind":"threepeater_siege","degradation":0.30})
	var snap:=Snapshot.new()
	snap.configure(rules,_shot,1.0)
	var a_params: Dictionary[Bullet000NormBase.E_InitParasAttr,Variant]=_params(a,Vector2.RIGHT)
	var b_params: Dictionary[Bullet000NormBase.E_InitParasAttr,Variant]=_params(b,Vector2.RIGHT)
	for p: Dictionary in [a_params,b_params]:
		p[Param.AttackValidity]=Snapshot.source_active.bind(_shot)
		p[Param.ImpactEffect]=Snapshot.apply_bound.bind(snap)
	var native:=PeaScene.instantiate() as BulletLinear000Base
	native.init_bullet(a_params)
	_game.bullets.add_child(native)
	var compact=_runtime.payload_buffer.compact
	var payload: PhaseAttackPayload=_payload(b_params)
	payload.entry_y=b.hurt_box_component.hurt_box_real.global_position.y
	var point: Vector2=_game.bullets.to_global(payload.parameters[Param.Position])+Vector2(-70,35)
	payload.parameters[Param.Position]=_game.bullets.to_local(point)
	_check(compact.admit(payload),"known threepeater callback plus entry curve accepted")
	await _frames(10)
	var row: Array=compact._rows[1]
	_check(not row.is_empty() and row[0].entry_elapsed>0 and row[0].entry_elapsed<0.3,"real entry curve progresses")
	await _frames(30)
	_check(a.hp_component.curr_hp==b.hp_component.curr_hp and a.hp_component.curr_hp<10000,"native and compact threepeater body damage match")
	_check(is_equal_approx(a.hp_component.total_degradation_fraction(),0.3) and is_equal_approx(b.hp_component.total_degradation_fraction(),0.3),"native and compact impact status match")

func _freeze() -> void:
	var stars=_runtime.star_runtime
	var point: Vector2=_game.board.cell_at(Vector2i(5,0)).get_spawn_global_position()+Vector2(0,-40)
	_check(stars.submit(_data(point,Vector2.LEFT,2,20)),"free-flight star accepted")
	await _frames(5)
	if not _check(not stars._live.is_empty(),"live star before phase switch"):
		return
	var flight=stars._live[0]
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.MONOCHROME),"star freeze")
	var pos: Vector2=flight.position
	var age: float=flight.age
	var trail_age: float=flight.trail._age
	_check(PhysicsServer2D.area_get_collision_mask(flight.area)==0,"real collision mask suspended")
	await _frames(20)
	_check(flight.position==pos and flight.age==age and flight.trail._age==trail_age,"star movement and visuals freeze exactly")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.FILM),"star resume")
	await _frames(3)
	_check(flight.age>age and flight.position.x<pos.x and PhysicsServer2D.area_get_collision_mask(flight.area)==513,"same area resumes")
	stars.clear()
	await _frames(2)
	_check(stars.count()==0 and not flight.area.is_valid(),"all raw collision handles retired")
