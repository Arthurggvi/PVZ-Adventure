## 原生草坪战斗：验证矿工的出土与死亡交界，保留实际动画树和回收路径。
extends "res://tests/adventure/test_magnet_original.gd"

const MINER := CharacterRegistry.ZombieType.Z018Digger
const P := Zombie018Digger.Phase

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("digger-death-audit"), "isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	seed(181206)
	if await _open_board():
		for speed: float in [1.0, 3.0]:
			if speed == 3.0:
				_check(_game._toggle_battle_speed() and Engine.time_scale == 3.0 and Global.time_scale == 3.0, "production fast-forward entry")
			await _matrix(speed)
			await _magnet_integration(speed)
			await _shared_grave_rise(speed)
		_game._reset_battle_speed()
	print("DIGGER_DEATH_RESULT failures=", _failures)
	get_tree().quit(int(_failures > 0))

## 保留原生死亡信号，仅停用水平位移和随机金币。
func _spawn_miner(row: int, tier: StringName = &"") -> Zombie018Digger:
	var cell: PlantCell = _at(row, 7)
	var manager: ZombieManager = _game.zombie_manager
	var modifier: ZombieSpawnModifier = AdventureZombieTierBinding.new(tier) if not tier.is_empty() else null
	var z := manager.create_norm_zombie(MINER, manager.all_zombie_rows[row], {
		Zombie000Base.E_ZInitAttr.Lane: row,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType: cell.get_spawn_terrain_type(),
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: false,
	}, cell.get_spawn_global_position(), Callable(), modifier) as Zombie018Digger
	z.move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsDisable)
	z.drop_item_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	return z

func _until_phase(z: Zombie018Digger, target: int) -> bool:
	for i: int in range(500):
		if not is_instance_valid(z):
			return false
		if z.phase == target:
			return true
		await get_tree().process_frame
	return false

func _snapshot(z: Zombie018Digger) -> String:
	if not is_instance_valid(z):
		return "freed"
	var tree: AnimationTree = z.anim_component.animation_tree
	var playback: AnimationNodeStateMachinePlayback = tree.get("parameters/StateMachine/playback")
	return str([z.phase, z.is_death, z.is_body_up_from_ground, playback.get_current_node(), playback.get_current_play_position(), tree.get("parameters/TimeScale/scale"), z.body.pose_position])

func _matrix(speed: float) -> void:
	var victims: Array[WeakRef] = []
	var labels: Array[String] = []
	for spec: Array in [[P.Digging, false, 0], [P.LostPickaxe, false, 0], [P.RisingFront, false, 0], [P.RisingFront, false, 4], [P.LandingFront, false, 0], [P.LandingFront, false, 5], [P.RisingRear, true, 0], [P.RisingRear, true, 4], [P.Dizzy, true, 0], [P.WalkingFront, false, 0], [P.WalkingRear, true, 0]]:
		var z: Zombie018Digger = _spawn_miner(victims.size() % 5)
		var target: int = spec[0]
		var rear: bool = spec[1]
		var label: String = str([speed, target, rear, spec[2]])
		if target != P.Digging:
			if rear:
				z.digger_target_pos_x = z.global_position.x + 10.0
			else:
				z.loss_iron_item()
		_check(await _until_phase(z, target), "phase " + label)
		for i: int in range(int(spec[2])):
			await get_tree().process_frame
		print("BEFORE ", label, " ", _snapshot(z))
		z.be_attack_to_death(false)
		_check(z.is_death and z.phase == P.Dead, "death terminal " + label)
		_check(not z.is_body_up_from_ground and is_zero_approx(z.body.pose_position.y), "rise ownership released " + label)
		victims.append(weakref(z))
		labels.append(label)
	# 回收不允许依赖下一波或关卡退出；正常死亡表现有足够的动作时间。
	for i: int in range(600):
		await get_tree().process_frame
	for i: int in range(victims.size()):
		var z: Zombie018Digger = victims[i].get_ref()
		print("AFTER ", labels[i], " ", _snapshot(z))
		_check(not is_instance_valid(z), "natural corpse release " + labels[i])
		if is_instance_valid(z):
			z.queue_free()

## A real magnet removes the pickaxe; tier five must still complete its death presentation.
func _magnet_integration(speed: float) -> void:
	var z: Zombie018Digger = _spawn_miner(2, &"tier5")
	var plant: Plant032MagnetShroom = _magnet(2, 6)
	if not _check(is_instance_valid(plant), "magnet fixture"):
		return
	if not _check(await _until_phase(z, P.RisingFront), "real magnet forced rise"):
		return
	_check(z.iron_type == Zombie000Base.IronType.Null, "actual pickaxe removal")
	_check(z.adventure_tier_id == &"tier5" and z.instant_rear_walk, "actual tier five ability installed")
	_check(await _until_phase(z, P.WalkingFront), "tier5 landing completion")
	var deaths: Array[int] = [0]
	z.signal_character_death.connect(func(): deaths[0] += 1)
	var reference: WeakRef = weakref(z)
	z.be_attacked_bullet(1000000, BulletRegistry.AttackMode.Norm, true, false)
	_check(z.is_death and z.phase == P.Dead and deaths[0] == 1, "actual damage death")
	z.be_attack_to_death(false)
	_check(deaths[0] == 1, "death exactly once")
	for i: int in range(360):
		await get_tree().process_frame
		if reference.get_ref() == null:
			break
	_check(reference.get_ref() == null, "tier5 magnet victim naturally released")
	print("MAGNET_INTEGRATION ", speed, " released=", reference.get_ref() == null, " deaths=", deaths[0])
	await _clear()

## Shared body operation: ordinary grave spawn still restores the original pose and clears admission.
func _shared_grave_rise(speed: float) -> void:
	var grave: TombStone = _at(0, 4).create_tombstone()
	if not _check(is_instance_valid(grave), "native grave created"):
		return
	var z: Zombie000Base = grave.spawn_from_grave(CharacterRegistry.ZombieType.Z001Norm, null, 1.0, Callable(), false)
	if not _check(is_instance_valid(z) and z.is_body_up_from_ground, "actual grave emergence"):
		grave.tombstone_death()
		return
	z.move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsDisable)
	_check(await _until(func(): return not z.is_body_up_from_ground, 300), "grave normal emergence finished")
	_check(is_zero_approx(z.body.pose_position.y) and z.body.material == null and grave.new_zombie == null, "grave pose and ownership released")
	print("GRAVE_INTEGRATION ", speed, " released=", not z.is_body_up_from_ground)
	z.retire_from_battle()
	grave.tombstone_death()
	await _frames(3)
