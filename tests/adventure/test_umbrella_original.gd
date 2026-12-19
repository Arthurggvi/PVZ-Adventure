extends "res://tests/adventure/test_squash_promotions.gd"
## 原版叶子保护伞回归：在真实泳池棋盘验证覆盖、选择、弹道及蹦极时序。
const P = CharacterRegistry.PlantType
const Guard = Plant038UmbrellaLeaf.GuardState
const BALL = BulletRegistry.BulletType.Bullet013Basketball

func _run() -> void:
	print("UMBRELLA_PROFILE=", OS.get_user_data_dir())
	if not _check(OS.get_user_data_dir().contains("umbrella-audit"), "isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if await _open_board():
		await _coverage()
		await _balls()
		await _bungees()
	print("UMBRELLA_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _guard(row: int, col: int) -> Plant038UmbrellaLeaf:
	return _at(row,col).create_plant(P.P038UmbrellaLeaf,false,false) as Plant038UmbrellaLeaf

func _coverage() -> void:
	var first := _guard(0,3)
	var second := _guard(1,1)
	if not _check(first != null and second != null,"plant both umbrellas"):
		return
	_check(first.hp_component.max_hp == 300,"native HP")
	_check(Plant038UmbrellaLeaf.covering(_at(0,2)) == first,"first planted wins despite later board address")
	_check(Plant038UmbrellaLeaf.covering(_at(1,4)) == first,"diagonal coverage")
	_check(Plant038UmbrellaLeaf.covering(_at(0,3)) == first,"self coverage")
	_check(Plant038UmbrellaLeaf.covering(_at(0,5)) == null,"two columns excluded")
	_check(Plant038UmbrellaLeaf.covering(_at(2,4)) == null,"two rows excluded")
	first.be_shovel_kill()
	_check(Plant038UmbrellaLeaf.covering(_at(0,2)) == second,"dying first guard excluded immediately")
	await _clear()

## Instantiate the actual basketball scene, retaining its native attack and movement components.
func _ball(target: Plant000Base, manual: bool) -> Bullet000ParabolaBase:
	var bullet: Bullet000ParabolaBase = Global.bullet_registry.get_bullet_scenes(BALL).instantiate()
	var point: Vector2 = target.hurt_box_component.global_position
	bullet.init_bullet({
		Bullet000NormBase.E_InitParasAttr.Position:_game.bullets.to_local(point + Vector2(280,0)),
		Bullet000NormBase.E_InitParasAttr.BulletLane:target.lane,
		Bullet000NormBase.E_InitParasAttr.Enemy:target,
		Bullet000NormBase.E_InitParasAttr.EnemyGloPos:point,
	})
	_game.bullets.add_child(bullet)
	if manual:
		bullet.set_physics_process(false)
		bullet.area_2d_attack.set_deferred("monitoring",false)
	return bullet

func _has_bounced(reference: WeakRef) -> bool:
	var shot: Variant = reference.get_ref()
	return is_instance_valid(shot) and shot.is_bounce

func _balls() -> void:
	var target := _at(0,2).create_plant(P.P004WallNut,false,false)
	var first := _guard(0,3)
	var second := _guard(1,1)
	if not _check(target != null and first != null and second != null,"ball fixture"):
		return
	await _frames(3)
	var hp: int = target.hp_component.curr_hp
	var a := _ball(target,true)
	var b := _ball(target,true)
	a.attack_once(target)
	b.attack_once(target)
	_check(first.guard_state == Guard.TRIGGERED and second.guard_state == Guard.IDLE,"only first guard triggers")
	_check(not a.is_bounce and not b.is_bounce and target.hp_component.curr_hp == hp,"no immediate bounce or damage")
	a.set_physics_process(true)
	b.set_physics_process(true)
	var a_ref: WeakRef = weakref(a)
	var b_ref: WeakRef = weakref(b)
	_check(await _until(func(): return _has_bounced(a_ref) and _has_bounced(b_ref),20),"both balls bounce after opening")
	_check(target.hp_component.curr_hp == hp and first.hp_component.curr_hp == 300,"both blocked without HP loss")
	_check(await _until(func(): return first.guard_state == Guard.IDLE,100),"animation returns to idle")
	var c := _ball(target,false)
	var c_ref: WeakRef = weakref(c)
	_check(await _until(_has_bounced.bind(c_ref),180),"actual ballistic flight is deflected")
	_check(target.hp_component.curr_hp == hp,"physical flight blocked")
	for child: Node in _game.bullets.get_children():
		child.queue_free()
	await _frames(2)
	# Remove every guard during the original trigger delay; the held hit must resume once.
	first.activate_umbrella_once()
	second.be_shovel_kill()
	var d := _ball(target,true)
	d.attack_once(target)
	first.be_shovel_kill()
	d.set_physics_process(true)
	await _frames(5)
	_check(target.hp_component.curr_hp == hp-75,"no immunity after guard removed")
	var before: int = target.hp_component.curr_hp
	var e := _ball(target,false)
	_check(await _until(func(): return target.hp_component.curr_hp < before,180),"unprotected physical flight strikes target")
	_check(target.hp_component.curr_hp == before-75,"one unprotected basketball causes exactly 75 damage")
	if is_instance_valid(e):
		e.queue_free()
	await _clear()

func _bungee_reflected(reference: WeakRef) -> bool:
	var zombie: Variant = reference.get_ref()
	return is_instance_valid(zombie) and zombie.is_umbrella_raise

func _bungee_landed(reference: WeakRef) -> bool:
	var zombie: Variant = reference.get_ref()
	return is_instance_valid(zombie) and zombie._umbrella_landing_closed

func _bungees() -> void:
	var cell := _at(0,3)
	var target := cell.create_plant(P.P004WallNut,false,false)
	var guard := _guard(1,2)
	var bungee := _game.zombie_manager.create_skill_bungi(cell,null)
	if not _check(target != null and guard != null and bungee != null,"early bungee fixture"):
		return
	var early_ref: WeakRef = weakref(bungee)
	_check(await _until(_bungee_reflected.bind(early_ref),180),"diagonal guard repels real descent")
	_check(cell.get_bungi_target() == target,"protected plant remains")
	var bungee_ref: WeakRef = weakref(bungee)
	_check(await _until(func(): return bungee_ref.get_ref() == null,180),"repelled bungee retires")
	await _clear()
	target = cell.create_plant(P.P004WallNut,false,false)
	bungee = _game.zombie_manager.create_skill_bungi(cell,null)
	if not _check(bungee != null and target != null,"late fixture"):
		return
	var late_ref: WeakRef = weakref(bungee)
	_check(await _until(_bungee_landed.bind(late_ref),180),"bungee reaches ground without guard")
	guard = _guard(1,2)
	_check(guard != null,"plant umbrella after ground contact")
	_check(await _until(func(): return cell.get_bungi_target() == null,300),"late guard does not prevent theft")
	_check(guard.guard_state == Guard.IDLE,"late guard did not animate")
	await _clear()
