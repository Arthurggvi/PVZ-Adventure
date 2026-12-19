## 三倍速实弹回归：低帧率、多个同时命中、跨行过滤、火炬优先、退役以及啃咬唤醒。
extends "res://tests/adventure/test_torchwood_original.gd"

const SHOTS: int = 24
var _hits: int = 0
var _exits: int = 0
var _retired_ticks: int = 0

func _run() -> void:
	if not _check(OS.get_user_data_dir().to_lower().contains("speed-collision"),"isolated profile"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String="speed-collision-"+str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(),"profile setup"):
		get_tree().quit(2)
		return
	seed(20261206)
	if await _open_board():
		var args: PackedStringArray=OS.get_cmdline_user_args()
		var fast: bool=args.has("--fast")
		if fast:
			_check(_game._toggle_battle_speed(),"native threefold toggle")
			Engine.max_fps=10
		await _batch()
		await _torch_batch()
		await _bite_wakeup()
		_game._reset_battle_speed()
		Engine.max_fps=60
	print("SPEED_COLLISION_RESULT ", "PASS" if _failures==0 else "FAIL", " failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

func _ticks(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame

func _batch() -> void:
	var target: Zombie000Base=_zombie(NORM,0,5)
	var off_lane: Zombie000Base=_zombie(NORM,1,5)
	await _ticks(12)
	var center: Vector2=target.hurt_box_component.hurt_box_real.global_position
	# Force real geometry overlap across logical lanes, to verify lane eligibility.
	off_lane.global_position+=center-off_lane.hurt_box_component.hurt_box_real.global_position
	await _ticks(10)
	_hits=0
	_exits=0
	var before: int=target.hp_component.get_all_hp()
	var other_hp: int=off_lane.hp_component.get_all_hp()
	target.hp_component.received_attack.connect(func(_amount: int): _hits+=1)
	for index: int in SHOTS:
		var bullet: Bullet000NormBase=_shot(GREEN,center-Vector2(120.0+float(index)*2.0,0.0),target.lane)
		bullet.projectile_exited.connect(_on_exit)
	# A terminal bullet must immediately leave physics scheduling, even before free().
	var terminal: Bullet000NormBase=_shot(GREEN,center-Vector2(200.0,0.0),target.lane)
	terminal._finish_projectile(Bullet000NormBase.ExitCause.RANGE)
	_check(terminal.is_queued_for_deletion() and not terminal.is_physics_processing(),"terminal immediately stops physical callbacks")
	await _ticks(100)
	var damage: int=before-target.hp_component.get_all_hp()
	_check(damage==SHOTS*20 and _hits==SHOTS and _exits==SHOTS,"exact damage and single terminal event per shot "+str([damage,_hits,_exits]))
	_check(off_lane.hp_component.get_all_hp()==other_hp,"overlapping wrong-lane target unaffected")
	print("SPEED_COLLISION_BATCH ",JSON.stringify({"speed":Engine.time_scale,"hits":_hits,"damage":damage,"exits":_exits,"wrong_lane_loss":other_hp-off_lane.hp_component.get_all_hp()}))
	await _clear()
	await _remove_shots()

func _on_exit(cause: Bullet000NormBase.ExitCause,_point: Vector2) -> void:
	if cause==Bullet000NormBase.ExitCause.IMPACT:
		_exits+=1

func _torch_batch() -> void:
	var torch: Plant023TorchWood=_torch(0,4)
	var zombie: Zombie000Base=_zombie(NORM,0,4)
	await _ticks(12)
	var zone: Vector2=torch.global_position+Vector2(0,-37.5)
	zombie.global_position+=zone+Vector2(-35,0)-zombie.hurt_box_component.hurt_box_real.global_position
	await _ticks(10)
	var old_hp: int=zombie.hp_component.get_all_hp()
	for index: int in 12:
		_shot(GREEN,zone+Vector2(-85.0-float(index)*3.0,0),torch.lane)
	await _ticks(100)
	var loss: int=old_hp-zombie.hp_component.get_all_hp()
	_check(loss==12*40,"torchwood precedes overlapping zombie for every projectile "+str(loss))
	print("SPEED_COLLISION_TORCH ",JSON.stringify({"speed":Engine.time_scale,"damage":loss}))
	await _clear()
	await _remove_shots()

func _bite_wakeup() -> void:
	var zombie: Zombie000Base=_zombie(NORM,0,5)
	var attack: AttackComponentZombieNorm=zombie.attack_component
	attack.enable_component(ComponentNormBase.E_IsEnableFactor.Character)
	await _ticks(12)
	_check(not attack.is_attack_res and not attack.is_physics_processing(),"idle zombie does not poll")
	var plant: Plant000Base=_at(0,4).create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)
	# Move the real attacker into the plant's normal contact region.
	zombie.global_position.x=plant.global_position.x+20.0
	await _ticks(35)
	_check(attack.is_attack_res and attack.is_physics_processing(),"target acquisition wakes bite clock")
	var hp: int=plant.hp_component.curr_hp
	await _ticks(60)
	_check(plant.hp_component.curr_hp<hp,"real bite after wake")
	zombie.global_position.x+=300.0
	await _ticks(30)
	_check(not attack.is_attack_res and not attack.is_physics_processing(),"target loss stops bite clock")
	var held: float=attack.frame_counter
	await _ticks(30)
	_check(attack.frame_counter==held,"idle bite phase remains unchanged")
	print("SPEED_BITE_WAKEUP ",JSON.stringify({"speed":Engine.time_scale,"failures":_failures}))
	await _clear()
