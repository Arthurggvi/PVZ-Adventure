## 验收用：同一真实战场中验证回调、命中预算、抗火逐击状态及退场时序。
extends "res://tests/adventure/test_torchwood_original.gd"

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("torchwood-audit"), "isolated"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if await _open_board():
		await _budget()
		await _revoked()
		await _fire_reentry()
		await _detached_layer()
		await _stale_identity()
		await _pending_reuse()
		await _permission_reentry()
	print("EXTRA_PROJECTILE_RESULT failures=", _failures)
	get_tree().quit(int(_failures > 0))

## 第一次即耗尽命中额度，信号重入不得继续修改计数。
func _budget() -> void:
	var outer := _zombie(NORM, 0, 5)
	var inner := _zombie(NORM, 1, 6)
	await _frames(3)
	var shot := _shot(GREEN, _at(0, 1).global_position, 0)
	shot.set_physics_process(false)
	shot.max_attack_num = 1
	var initial: int = inner.hp_component.get_all_hp()
	var count: Array[int] = [0]
	shot.combat_hit_resolved.connect(func(_r: Dictionary, _p: Vector2, _id: int):
		count[0] += 1
		shot.attack_once(inner))
	shot.attack_once(outer)
	print("EDGE_BUDGET contacts=",shot.curr_attack_num," receipts=",count[0]," inner_loss=",initial-inner.hp_component.get_all_hp())
	_check(shot.curr_attack_num == 1 and count[0] == 1 and inner.hp_component.get_all_hp() == initial, "last-hit reentry cannot consume another contact")
	await _frames(3)
	await _clear()

## 未知资格回调同步撤销真实已发攻击，不得继续扣血。
func _revoked() -> void:
	var plant := _at(0,1).create_plant(PEA,false,false)
	var enemy := _zombie(NORM,0,6)
	await _frames(3)
	var shot := _shot(GREEN,_at(0,0).global_position,0)
	shot.set_physics_process(false)
	shot.attack_source = RepeaterShotContext.from_plant(plant)
	var hp: int = enemy.hp_component.get_all_hp()
	shot.attack_validity = func() -> bool:
		shot.queue_free()
		return true
	shot.attack_once(enemy)
	print("EDGE_REVOKED contacts=",shot.curr_attack_num," damage=",hp-enemy.hp_component.get_all_hp())
	_check(shot.curr_attack_num == 0 and hp == enemy.hp_component.get_all_hp(), "retired during permission must not hit")
	await _frames(3)
	await _clear()

## 防火的逐击视觉门禁不能污染同颗弹的第二次同步正常命中。
func _fire_reentry() -> void:
	var outer := _zombie(DOOR,0,5)
	var inner := _zombie(NORM,1,6)
	await _frames(3)
	var shot := _shot(FIRE,_at(0,1).global_position,0) as Bullet006PeaFire
	shot.set_physics_process(false)
	shot.max_attack_num = 2
	shot.promotion_hit_factors = PackedFloat32Array([1.0,1.0])
	var visible: Array[bool] = []
	var inner_id := inner.get_instance_id()
	shot.combat_hit_resolved.connect(func(_r: Dictionary,_p: Vector2,id: int):
		if id == inner_id:
			visible.append(shot.has_bullet_effect())
		else:
			shot.attack_once(inner))
	shot.attack_once(outer)
	print("EDGE_FIRE ordinary_visual=",visible," contacts=",shot.curr_attack_num)
	_check(visible == [true], "ordinary nested fire contact retains fire feedback")
	await _frames(3)
	await _clear()

## 延迟资格中撤下父层但保留对象；不能发布到已经离树的战场。
func _detached_layer() -> void:
	var layer := ProjectileRuntime.new()
	add_child(layer)
	var old := Node2D.new()
	layer.add_child(old)
	var pending := Node2D.new()
	var result: Array[bool] = []
	var allow := func() -> bool:
		remove_child(layer)
		return true
	var ready := func(node: Node) -> void:
		result.append(node.is_node_ready())
	ProjectileRuntime.replace_deferred(layer,old,pending,allow,ready)
	await get_tree().process_frame
	print("EDGE_DETACH published=",is_instance_valid(pending)," callbacks=",result)
	_check(not is_instance_valid(pending) and result.is_empty(), "detached layer must cancel deferred publication")
	layer.free()

## 已被替换的旧执行实体不得再抢走同一次发射的观察身份。
func _stale_identity() -> void:
	var layer := ProjectileRuntime.new()
	add_child(layer)
	var old := Node2D.new()
	var next := Node2D.new()
	var rogue := Node2D.new()
	layer.add_child(old)
	var handle := ProjectileRuntime.track(layer,old)
	ProjectileRuntime.inherit_identity(old,next)
	layer.add_child(next)
	ProjectileRuntime.inherit_identity(old,rogue)
	layer.add_child(rogue)
	print("EDGE_STALE kept_current=",handle.current()==next)
	_check(handle.current()==next, "stale source cannot rebind an already transferred identity")
	layer.free()

## 两次换形不得抢占同一个待发布节点。
func _pending_reuse() -> void:
	var layer := ProjectileRuntime.new()
	add_child(layer)
	var first := Node2D.new()
	var second := Node2D.new()
	var pending := Node2D.new()
	layer.add_child(first)
	layer.add_child(second)
	var allow := func() -> bool: return true
	var accepted := ProjectileRuntime.replace_deferred(layer, first, pending, allow)
	var duplicate := ProjectileRuntime.replace_deferred(layer, second, pending, allow)
	await get_tree().process_frame
	var published: bool = is_instance_valid(pending) and pending.get_parent() == layer
	print("EDGE_PENDING first=",accepted," duplicate=",duplicate," published=",published," second=",is_instance_valid(second))
	_check(accepted and not duplicate and published and is_instance_valid(second), "pending replacement has exactly one owner")
	layer.free()

## 资格函数是判断而非攻击入口；同弹不能在读取资格时重入消耗接触。
func _permission_reentry() -> void:
	var plant := _at(0,1).create_plant(PEA,false,false)
	var enemy := _zombie(NORM,0,6)
	await _frames(3)
	var shot := _shot(GREEN,_at(0,0).global_position,0)
	shot.set_physics_process(false)
	shot.attack_source = RepeaterShotContext.from_plant(plant)
	var hp: int = enemy.hp_component.get_all_hp()
	var calls: Array[int] = [0]
	shot.attack_validity = func() -> bool:
		calls[0] += 1
		if calls[0] == 1:
			shot.attack_once(enemy)
		return true
	var active: bool = shot.is_attack_active()
	print("EDGE_PERMISSION active=",active," calls=",calls[0]," damage=",hp-enemy.hp_component.get_all_hp())
	_check(active and calls[0] == 1 and hp == enemy.hp_component.get_all_hp() and shot.curr_attack_num == 0, "eligibility is not reentrant contact")
	await _frames(3)
	await _clear()
