## 裂荚射手实战矩阵与边界回归。
extends "res://tests/adventure/split_pea_audit_board.gd"

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("split-audit"),"isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	_check(Global.character_registry.get_plant_info(SPLIT,CharacterRegistry.PlantInfoAttribute.SunCost)==150,"base sun")
	_check(is_equal_approx(Global.character_registry.get_plant_info(SPLIT,CharacterRegistry.PlantInfoAttribute.CoolTime),11.25),"base cooldown")
	if await _open_board():
		_game.bullets.child_entered_tree.connect(_shot)
		await _directions()
		for mask: int in range(16):
			await _matrix(mask)
		await _edges()
		await _target_loss()
		await _rift_channels()
	print("SPLIT_RESULT=", "PASS" if _failures==0 else "FAIL"," failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

func _directions() -> void:
	for mask: int in range(4):
		var plant: Plant029SplitPea=_make(-1,0)
		if not _check(is_instance_valid(plant),"base plant"):
			return
		if mask & 1:
			_target(2,7)
		if mask & 2:
			_target(2,1)
		_target(1,7)
		_target(2,6,true)
		await _ticks(8)
		var result: Vector2i=await _cycle(plant)
		var expected:=Vector2i(1 if mask&1 else 0,2 if mask&2 else 0)
		_check(result==expected,"directions %d got %s expected %s"%[mask,result,expected])
		_check_damage(plant, expected, expected)
		print("DIRECTION ",mask," ",result," ",shots)
		await _reset()

func _matrix(mask: int) -> void:
	var plant: Plant029SplitPea=_make(mask)
	if not _check(is_instance_valid(plant),"matrix plant"):
		return
	var front: Zombie000Base=_target(2,7)
	var rear: Zombie000Base=_target(2,1)
	await _ticks(8)
	var expected:=Vector2i(1,2)
	var bonus: float=0.0
	for tier: int in range(4):
		if mask & (1<<tier):
			expected.y+=[1,2,2,3][tier]
			bonus+=0.1 if tier>0 else 0.0
		else:
			expected.x+=[1,1,1,2][tier]
			bonus+=0.2 if tier>0 else 0.0
	var attack: AttackComponentBulletSplitPea=plant.attack_component
	_check(is_equal_approx(attack.bullet_attack_cd_timer.speed_scale,1.0+bonus),"speed %d: %s"%[mask,attack.bullet_attack_cd_timer.speed_scale])
	var result: Vector2i=await _cycle(plant,55)
	_check(result==expected,"matrix %d got %s expected %s"%[mask,result,expected])
	_check_damage(plant, expected, Vector2i(1, 2))
	print("MATRIX ",mask," count=",result," expect=",expected," speed=",attack.bullet_attack_cd_timer.speed_scale," shots=",shots)
	attack.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	await _ticks(65)
	_check(front.hp_component.curr_hp<50000 and rear.hp_component.curr_hp<50000,"both directions hit mask %d"%mask)
	await _reset()

## 真实入树弹：验证每头原生弹数量和额外弹倍率，不依赖发射顺序。
func _check_damage(plant: Plant029SplitPea, expected: Vector2i, native: Vector2i) -> void:
	var full: Vector2i = Vector2i.ZERO
	var extra: Vector2i = Vector2i.ZERO
	var base: float = plant.battle_damage_multiplier
	for sample: Vector3 in damage_samples:
		var side: int = int(sample.x)
		if is_equal_approx(sample.y, base):
			full[side] += 1
		elif is_equal_approx(sample.y, base * 0.7):
			extra[side] += 1
		else:
			_check(false, "unexpected projectile multiplier %s" % sample.y)
		_check(int(sample.z) == roundi(20.0 * sample.y), "actual projectile damage %s" % sample)
	_check(full == native and extra == expected - native, "native/extra damage counts %s / %s" % [full, extra])


func _edges() -> void:
	var plant: Plant029SplitPea=_make(15)
	if not is_instance_valid(plant):
		return
	_target(2,7)
	_target(2,1)
	await _ticks(8)
	var attack: AttackComponentBulletSplitPea=plant.attack_component
	attack.set_attack_rate_source(plant.get_instance_id(),2.0)
	var fast: Vector2i=await _cycle(plant,22)
	_check(fast==Vector2i(1,10),"extreme speed count %s"%fast)
	print("FAST ",fast," ",shots)
	attack.set_attack_rate_source(plant.get_instance_id(),0.0)
	attack.set_cancel_attack()
	attack.bullet_attack_cd_timer.stop()
	attack._rear_only_phase=false
	shots.clear()
	_track=true
	attack.bullet_attack_cd_timer.start_scaled(0.02)
	for i: int in range(40):
		await get_tree().process_frame
		if not shots.is_empty():
			break
	_check(not shots.is_empty(),"freeze starts after first bullet")
	plant.update_speed_factor(0.0,Character000Base.E_Influence_Speed_Factor.IceFreezeSpeed)
	var before: int=shots.size()
	await _ticks(24)
	_check(shots.size()==before,"no freeze leakage")
	plant.update_speed_factor(1.0,Character000Base.E_Influence_Speed_Factor.IceFreezeSpeed)
	await _ticks(25)
	_check(shots.size()>before,"thaw resumes")
	plant.be_shovel_kill()
	var end: int=shots.size()
	await _ticks(40)
	_check(shots.size()==end,"no shots after death")
	_track=false
	await _reset()


func _target_loss() -> void:
	var plant: Plant029SplitPea=_make(15)
	var rear: Zombie000Base=_target(2,1)
	await _ticks(8)
	var attack: AttackComponentBulletSplitPea=plant.attack_component
	attack.set_cancel_attack()
	attack.bullet_attack_cd_timer.stop()
	attack._rear_only_phase=false
	shots.clear()
	_track=true
	attack.bullet_attack_cd_timer.start_scaled(0.05)
	for i: int in range(30):
		await get_tree().process_frame
		if not shots.is_empty():
			break
	rear.retire_from_battle()
	await _ticks(30)
	_check(_count()==Vector2i(0,5),"rear dies between batches %s"%_count())
	print("TARGET_LOSS ",_count())
	attack.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	var count: int=shots.size()
	await _ticks(90)
	_check(shots.size()==count,"no shots while disabled")
	_track=false
	await _reset()


## 离树时按配方武器的时序安装真实调度器，记录原生动画离手。
class ChannelProbe extends PlantSpawnModifier:
	## 已观察到的前头 0 和后头 1。
	var channels: Array[int] = []

	## 给 [param plant] 装配测试观察者；[param _snapshot] 由正式占格事务校验。
	func apply(plant: Plant000Base, _snapshot: Dictionary) -> bool:
		var attack := plant.get_node(^"AttackComponent") as AttackComponentBulletSplitPea # 离树配置的双头武器。
		attack.cadence = RiftFireScheduler.new(attack.attack_cd, attack)
		attack.shoot_override = _observe.bind(attack)
		return true

	## 从 [param attack] 的真实回调读取通道；首个有效刻点确认本次调度请求。
	func _observe(attack: AttackComponentBulletSplitPea) -> void:
		var scheduler := attack.cadence as RiftFireScheduler # 其余同组刻点无须再次取得资格。
		scheduler.take_release(attack.bullet_attack_cd_timer)
		channels.append(attack.payload_release_channel)


## 无目标请求不得单开后头；任一方向出现真实敌人后，配方调度器驱动完整攻击组。
func _rift_channels() -> void:
	for column: int in [7, 1]: # 单独验证仅前方、仅后方有合格目标。
		var probe := ChannelProbe.new() # 每株独立接收离手刻点。
		var profile := PlantSpawnProfile.create({"plant_type": SPLIT}, probe) # 走正式离树配置与占格。
		var plant := _at(2, 4).create_plant(SPLIT, false, false, false, false, profile) as Plant029SplitPea # 已正常出战的裂荚。
		if not _check(is_instance_valid(plant), "rift plant placed"):
			return
		var attack: AttackComponentBulletSplitPea = plant.attack_component # 真实索敌器和动画树。
		_check(is_equal_approx(float(attack.animation_tree.get("parameters/RearMode/blend_amount")), 1.0), "rift rear graph preserved")
		_target(1, 7)
		_target(2, 6, true)
		await _ticks(8)
		attack.request_attack_animation()
		await _ticks(65)
		_check(probe.channels.is_empty(), "rift rejected group fired %s" % str(probe.channels))
		probe.channels.clear()
		var enemy: Zombie000Base = _target(2, column) # 只通过真实索敌启动调度器。
		if not _check(is_instance_valid(enemy), "rift live target spawned"):
			await _reset()
			continue
		await _ticks(85)
		_check(probe.channels.count(0) == 1 and probe.channels.count(1) == 2, "rift accepted callbacks %s" % str(probe.channels))
		print("RIFT_CHANNELS column=", column, " callbacks=", probe.channels)
		enemy.retire_from_battle()
		await _ticks(120)
		_check(probe.channels.size() == 3, "rift stale release after target retired")
		await _reset()
