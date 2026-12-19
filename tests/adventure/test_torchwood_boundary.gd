## 密集发射、继承及换轮回归；只在隔离测试存档的真实战斗运行。
extends "res://tests/adventure/test_torchwood_special_projectiles.gd"

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("torchwood-audit"), "isolated test directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if await _open_board():
		await _split_inheritance()
		await _stress()
		await _stale_round()
	print("TORCHWOOD_BOUNDARY_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _split_inheritance() -> void:
	var torch: Plant023TorchWood = _promoted_torch(0, 3, ["electrocute", "venom", "devour", "world_end"])
	await _frames(3)
	var rules: Array[Dictionary] = []
	var shot: ElectricPeaShotContext = ElectricPeaShotContext.capture(torch, ElectricPeaPromotions.new(rules))
	shot.promotions.split_count = 3
	shot.promotions.split_damage = 0.5
	var ball := ElectricPeaProjectile.new()
	ball.shot = shot
	ball.torchwood_infusion = torch.capture_infusion()
	ball.position = _game.bullets.to_local(torch.global_position + Vector2(15, -37.5))
	_game.bullets.add_child(ball)
	var mark: RefCounted = ball.torchwood_infusion
	_check(is_equal_approx(ball._damage_multiplier, 1.39), "parent amplified once")
	ball._split(0)
	var count: int = 0
	for entry: Node in _game.bullets.get_children():
		if entry is ElectricPeaProjectile and entry != ball:
			count += 1
			_check(entry.torchwood_infusion == mark and is_equal_approx(entry._damage_multiplier, 0.695), "child preserves mark and split multiplier")
			entry.queue_free()
	_check(count == 3, "exactly three children")
	ball.queue_free()
	await _clear()

## 240枚真实弹体同时过两列四转树桩；每枚应只有一次强化，不消耗第二株技能。
func _stress() -> void:
	var first: Plant023TorchWood = _promoted_torch(0, 3, ["scorch", "detonate", "devour", "world_end"])
	var second: Plant023TorchWood = _promoted_torch(0, 5, ["electrocute", "venom", "shock", "world_end"])
	await _frames(3)
	var start: int = Time.get_ticks_usec()
	var count: int = 240
	for i: int in range(count):
		_shot(GREEN, first.global_position + Vector2(-55 - (i % 6) * 2.0, -37.5), first.lane, 1.0)
	await _frames(55)
	var live: int = 0
	var good: int = 0
	for node: Node in _game.bullets.get_children():
		if node is Bullet000NormBase and not node.is_queued_for_deletion():
			live += 1
			if node.bullet_type == FIRE and node.attack_value == 36 and node.torchwood_infusion == first.capture_infusion():
				good += 1
	_check(live == count and good == count, "240 native fire transformations, no drops or repeat buffs")
	print("TORCHWOOD_STRESS spawned=", count, " live=", live, " correct=",good," elapsed_ms=",float(Time.get_ticks_usec()-start)/1000.0)
	await _remove_shots()
	await _clear()

func _stale_round() -> void:
	var torch: Plant023TorchWood = _promoted_torch(0, 3, ["scorch", "detonate"])
	await _frames(3)
	var bullet: Bullet000NormBase = _shot(GREEN, torch.global_position + Vector2(-15, -37.5), torch.lane)
	torch.capture_infusion().grant(bullet)
	var old_round: int = _game.curr_game_round
	_game.curr_game_round += 1
	_check(not bullet.is_attack_active(), "old round invalidates infused bullet")
	_game.curr_game_round = old_round
	await _remove_shots()
	await _clear()
