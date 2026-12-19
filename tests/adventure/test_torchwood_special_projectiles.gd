## 补充测试：真实炮弹落地、独立电球的连续扫掠与跨火炬去重。
extends "res://tests/adventure/test_torchwood_promotions.gd"

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("torchwood-audit"), "isolated test directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if await _open_board():
		await _cannon_landing()
		await _native_cannon_no_heat()
		await _electric_flight()
	print("TORCHWOOD_SPECIAL_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _cannon_landing() -> void:
	var torch: Plant023TorchWood = _promoted_torch(0, 3, ["scorch", "detonate", "devour", "loki"])
	var target: Zombie000Base = _zombie(NORM, 0, 6)
	await _frames(3)
	var infusion: RefCounted = torch.capture_infusion()
	var bullet: Bullet000NormBase = _shot(GREEN, torch.global_position + Vector2(15,-37.5), torch.lane, 2.0)
	infusion.grant(bullet)
	_check(Loki.morph(bullet, 16), "cannon actual morph")
	await _frames(3)
	var cannon: Bullet016CobCannon
	for entry: Node in _game.bullets.get_children():
		if entry is Bullet016CobCannon:
			cannon = entry
	if _check(is_instance_valid(cannon), "cannon flight exists"):
		var before: int = target.hp_component.get_all_hp()
		var cannon_ref: WeakRef = weakref(cannon)
		_check(await _until(func(): return cannon_ref.get_ref() == null, 330), "cannon completes real animation and explosion")
		var actual: int = before - target.hp_component.get_all_hp()
		print("LOKI_CANNON actual_damage=", actual)
		_check(actual == 4284, "real cannon explosion includes source star and infusion")
		_check(is_equal_approx(target.hp_component.total_degradation_fraction(), 0.1), "cannon degradation")
		_check(target.has_node("AdventureBurnEffect"), "cannon burn")
		var charge: AdventureDetonationChargeEffect = target.get_node_or_null("AdventureDetonationChargeEffect")
		_check(charge != null and is_equal_approx(charge._points, 0.125), "cannon area detonation value")
	await _clear()

## 原生炮弹从火焰中实际升空；不能被点燃、附魔或洛基改写，仍使用完整落地伤害。
func _native_cannon_no_heat() -> void:
	var torch: Plant023TorchWood = _promoted_torch(0, 3, ["electrocute", "detonate", "devour", "loki"])
	var target: Zombie000Base = _zombie(NORM, 0, 6)
	await _frames(3)
	var cannon: Bullet016CobCannon = Global.bullet_registry.get_bullet_scenes(
		BulletRegistry.BulletType.Bullet016CobCannon).instantiate() as Bullet016CobCannon # 真正的炮弹场景。
	cannon.position = _game.bullets.to_local(torch.global_position + Vector2(0, -37.5))
	cannon.init_cannon(target.global_position)
	cannon.lane = torch.lane
	_game.bullets.add_child(cannon)
	cannon.apply_torchwood_base()
	torch.capture_infusion().grant(cannon)
	_check(not cannon.can_receive_native_torchwood() and not cannon.torchwood_base_boosted
		and cannon.torchwood_infusion == null, "native cannon rejects both grant APIs")
	await _frames(30)
	if _check(is_instance_valid(cannon) and cannon.torchwood_infusion == null and not cannon.torchwood_base_boosted,
			"cannon ascends through flame without conversion"):
		var before: int = target.hp_component.get_all_hp()
		var identity: WeakRef = weakref(cannon)
		_check(await _until(func(): return identity.get_ref() == null, 330), "native cannon completes flight")
		_check(before - target.hp_component.get_all_hp() == 1800, "native cannon retains unmodified explosion")
		_check(target.hp_component.total_degradation_fraction() == 0.0
			and not target.has_node("AdventureDetonationChargeEffect"), "native cannon has no torch status")
	await _clear()

func _electric_flight() -> void:
	var first: Plant023TorchWood = _promoted_torch(0, 3, ["scorch", "detonate", "devour", "world_end"])
	var second: Plant023TorchWood = _promoted_torch(0, 5, ["electrocute", "venom", "shock", "world_end"])
	var target: Zombie000Base = _zombie(NORM, 0, 7)
	await _frames(3)
	var empty_rules: Array[Dictionary] = []
	var shot: ElectricPeaShotContext = ElectricPeaShotContext.capture(first, ElectricPeaPromotions.new(empty_rules))
	var ball := ElectricPeaProjectile.new()
	ball.shot = shot
	ball.position = _game.bullets.to_local(first.global_position + Vector2(-65,-37.5))
	ball.flight_direction = Vector2.RIGHT
	_game.bullets.add_child(ball)
	await _frames(30)
	if _check(is_instance_valid(ball) and ball.torchwood_infusion != null, "swept electric ball actually crosses first torch"):
		var mark: RefCounted = ball.torchwood_infusion
		_check(is_equal_approx(ball._damage_multiplier, 1.79), "electric ball independent factor")
		await _frames(65)
		_check(is_instance_valid(ball) and ball.torchwood_infusion == mark and is_equal_approx(ball._damage_multiplier, 1.79), "second torch cannot amplify electric ball")
		await _frames(55)
		_check(is_equal_approx(target.hp_component.total_degradation_fraction(), 0.1), "electric damage/arc actual effect")
		_check(not target.has_node("AdventurePoisonEffect"), "electric ball second torch poison excluded")
		if is_instance_valid(ball):
			ball.queue_free()
	await _clear()
