## 在真实草坪用同一颗双段贯穿弹同步再入，核对逐击回执、首次状态与实际击杀阳光。
extends "res://tests/adventure/test_torchwood_original.gd"

## 每次处理两名实际敌人，旧实现会让内层回执或击杀资格覆盖外层。
func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("torchwood-audit"), "isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if await _open_board():
		await _reenter_at_receipt()
	print("PROJECTILE_HIT_TRANSACTION failures=", _failures)
	get_tree().quit(int(_failures > 0))

## 站在不同格的两名僵尸用独立血池结算。发第一击回执时，同步递归向第二个目标发起命中。
func _reenter_at_receipt() -> void:
	var plant: Plant000Base = _at(0, 1).create_plant(PEA, false, false) # 正式在场的光能来源。
	var outer: Zombie000Base = _zombie(NORM, 1, 5) # 外层碰撞目标。
	var inner: Zombie000Base = _zombie(NORM, 1, 6) # 嵌套碰撞目标。
	if not _check(is_instance_valid(plant) and is_instance_valid(outer) and is_instance_valid(inner), "battle fixture"):
		return
	await _frames(3)
	var context: PlantAttackContext = PlantAttackContext.capture(plant, false, 1.0, true) # 两击共享来源和奖励账本。
	if not _check(context != null and context.is_active(), "active solar source"):
		return
	var shot: Bullet000NormBase = _shot(GREEN, _at(0, 0).global_position, outer.lane) # 绕过寻路，只调用原生命中入口。
	shot.set_physics_process(false)
	shot.attack_context = context
	shot.max_attack_num = 2
	shot.unique_target_hits = true
	shot.promotion_hit_factors = PackedFloat32Array([1.0, 0.5])
	shot.attack_value = 50000 # 从完整的普通僵尸血池一次致死，避免设置残血时提前触发原生断头死亡。
	_check(not outer.is_death and not inner.is_death, "both targets alive before contact")
	var events: Array[String] = [] # 验证同步嵌套先返回，再完成外层的效果回调。
	var outer_id: int = outer.get_instance_id() # 在可能同步死亡的回调前留存原接触身份。
	var inner_id: int = inner.get_instance_id() # 验证实际承伤者及第二次接触顺序。
	var initial_sun: int = _sun_value() # 仅观察实物掉落，普通僵尸已禁用随机掉落。
	shot.combat_hit_resolved.connect(func(receipt: Dictionary, _at_point: Vector2, identity: int) -> void:
		if identity == outer_id:
			events.append("outer receipt")
			shot.attack_once(inner)
			_check(receipt.get("recipient") == outer, "nested hit preserves outer receipt recipient")
			_check(shot.last_impact_casualty == outer, "outer casualty restored")
			_check(int(receipt.get("actual_loss", 0)) > 0, "real primary health loss")
			events.append("outer resume")
		else:
			_check(identity == inner_id and receipt.get("recipient") == inner, "inner recipient")
			events.append("inner receipt"))
	shot._impact_effect = func(target: Character000Base, first: bool, armored: bool) -> void:
		_check(first == (target == outer) and not armored, "first impact frozen")
		_check(shot.impact_ordinal() == (1 if target == outer else 2), "per-contact ordinal survives nesting")
		events.append("outer effect" if target == outer else "inner effect")
	shot.payload_impact_effect = func(target: Character000Base, _point: Vector2, _projectile: Bullet000NormBase) -> void:
		events.append("outer payload" if target == outer else "inner payload")
	shot.impact_resolved.connect(func(target: Character000Base, _point: Vector2) -> void:
		events.append("outer impact" if target == outer else "inner impact"))
	shot.projectile_exited.connect(func(_cause: int, _point: Vector2) -> void:
		events.append("exit")
		if events.count("exit") == 1:
			shot._finish_projectile(Bullet000NormBase.ExitCause.RANGE)
			shot.attack_once(null))
	shot.attack_once(outer)
	var expected := ["outer receipt", "inner receipt", "inner effect", "inner payload", "inner impact", "exit",
		"outer resume", "outer effect", "outer payload", "outer impact"] # 原同步信号先内后外，退出仅一次。
	_check(events == expected, "event order " + str(events))
	_check(shot.curr_attack_num == 2 and outer.is_death and inner.is_death, "two independently lethal hits")
	_check(_sun_value() - initial_sun == 2 * PlantAttackContext.KILL_SUN_VALUE, "both synchronous casualties reward their own sun")
	shot.attack_once(outer)
	_check(shot.curr_attack_num == 2 and events == expected, "retired projectile cannot reenter")
	await _frames(3)
	await _clear()
