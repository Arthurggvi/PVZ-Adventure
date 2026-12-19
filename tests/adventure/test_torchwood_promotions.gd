## 真实火炬转职、无重复过火和洛基全弹种回归。
extends "res://tests/adventure/test_torchwood_original.gd"

const Loki = preload("res://scripts/adventure/research/torchwood_loki_payload.gd")
const Infusion = preload("res://scripts/adventure/research/torchwood_infusion.gd")
const SUFFIXES := [["scorch","electrocute"],["detonate","venom"],["shock","devour"],["loki","world_end"]]

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("torchwood-audit"), "isolated test save"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	_catalog_torch()
	if await _open_board():
		await _stacking()
		await _electric_poison()
		await _torch_shock_priority()
		await _periodic_priority()
		await _knockback_resilience()
		await _detonation()
		await _loki_pool()
	print("TORCHWOOD_PROMOTION_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _catalog_torch() -> void:
	var card := PlantCardInstance.new()
	card.uid = "PC000993"
	card.plant_type = TORCH
	card.stars = 10
	for tier: int in range(1, 5):
		var expected: Array[String] = []
		for suffix: String in SUFFIXES[tier - 1]:
			expected.append("promotion_torchwood_" + suffix)
		var actual: Array[String] = []
		for book: Dictionary in AdventurePromotionCatalog.options(card):
			if ItemRegistry.has_item(book.id):
				actual.append(book.id)
		_check(actual == expected and LibraryRules.pool(tier, TORCH) == expected, "catalog and library tier %d" % tier)
		card.set_promotion(tier, expected[0])
	_check(AdventurePromotionCatalog.is_valid_chain(card), "four-tier chain")

func _promoted_torch(row: int, col: int, suffixes: Array[String]) -> Plant023TorchWood:
	var record := PlantCardInstance.new()
	record.uid = "PC000994"
	record.plant_type = TORCH
	record.stars = 10
	for index: int in range(suffixes.size()):
		record.set_promotion(index + 1, "promotion_torchwood_" + suffixes[index])
	var profile: PlantSpawnProfile = PlantSpawnProfile.create(record.to_dict(), AdventureResearchBattleEffects.new())
	return _at(row, col).create_plant(TORCH, false, false, false, false, profile) as Plant023TorchWood

func _stacking() -> void:
	var first: Plant023TorchWood = _promoted_torch(0, 3, ["scorch", "detonate", "devour", "world_end"])
	var second: Plant023TorchWood = _promoted_torch(0, 5, ["electrocute", "venom", "shock", "world_end"])
	if not _check(is_instance_valid(first) and is_instance_valid(second), "two promoted torchwoods"):
		return
	await _frames(3)
	_shot(GREEN, first.global_position + Vector2(-65,-37.5), first.lane, 2.0)
	await _frames(20)
	var bullet: Bullet000NormBase = _find_shot()
	if not _check(bullet != null and bullet.bullet_type == FIRE and bullet.attack_value == 72 and bullet.torchwood_infusion != null, "2x source, additive forty percent ignition and thirty-nine percent infusion"):
		await _remove_shots()
		await _clear()
		return
	var mark: RefCounted = bullet.torchwood_infusion
	await _frames(34)
	bullet = _find_shot()
	_check(bullet != null and bullet.attack_value == 72 and bullet.torchwood_infusion == mark, "second torch does not amplify or replace rules")
	first.be_shovel_kill()
	var target: Zombie000Base = _zombie(NORM, 0, 7)
	await _frames(3)
	bullet.set_physics_process(false)
	bullet.area_2d_attack.set_deferred("monitoring", false)
	var before: int = target.hp_component.get_all_hp()
	bullet.attack_once(target)
	_check(before - target.hp_component.get_all_hp() == 72, "first hit unaffected by applied degradation")
	_check(is_equal_approx(target.hp_component.total_degradation_fraction(), 0.1), "degradation 10 percent")
	_check(target.has_node("AdventureBurnEffect"), "burn survives source death")
	var detonation: AdventureDetonationChargeEffect = target.get_node_or_null("AdventureDetonationChargeEffect")
	_check(detonation != null and is_equal_approx(detonation._points, 0.5), "only one half detonation point")
	_check(not target.has_node("AdventurePoisonEffect"), "second torch does not add poison")
	print("TORCH_STACK direct=", before-target.hp_component.get_all_hp(), " factor=", mark.factor)
	await _remove_shots()
	await _clear()

func _electric_poison() -> void:
	var torch: Plant023TorchWood = _promoted_torch(0, 3, ["electrocute", "venom", "shock"])
	var target: Zombie000Base = _zombie(NORM, 0, 5)
	await _frames(3)
	# 孢子不发生原生换形，也应获得火炬效果。
	var bullet: Bullet000NormBase = _shot(3, torch.global_position + Vector2(-42,-37.5), torch.lane)
	await _frames(14)
	if _check(is_instance_valid(bullet) and bullet.torchwood_infusion != null and bullet.attack_value == 30, "non-pea receives base ignition and nine percent boost"):
		bullet.set_physics_process(false)
		bullet.area_2d_attack.set_deferred("monitoring", false)
		bullet.attack_once(target)
		_check(target.has_node("AdventurePoisonEffect"), "native poison status")
		_check(_game.bullets.has_node("CactusBattleEffects"), "existing electric shock runtime")
	await _remove_shots()
	await _clear()

## 真实扣血驱动共用电链；火炬三跳10点、0.6秒间隔，原生感电优先且保留0.3秒。
func _torch_shock_priority() -> void:
	var torch: Plant023TorchWood = _promoted_torch(0, 1, ["electrocute"]) # 唯一火炬感电来源。
	var victims: Array[Zombie000Base] = [] # 触发者及四名相邻电链候选。
	for i: int in range(5):
		var target: Zombie000Base = _zombie(NORM, 0, 4)
		target.global_position.x += 34.0 * i
		victims.append(target)
	await _frames(4)
	var infusion: RefCounted = torch.capture_infusion() # 由正式转职快照授予火炬档。
	var origin: Zombie000Base = victims[0]
	infusion.after_hit(origin)
	var runtime: Node = _game.bullets.get_node(^"CactusBattleEffects") # 原生及弱化感电共用运行时。
	for _hit: int in range(4):
		origin.be_attacked_bullet(1, BulletRegistry.AttackMode.Norm, false, false)
	await _frames(15)
	_check(victims[1].hp_component.curr_hp == 9990 and victims[2].hp_component.curr_hp == 9990
		and victims[3].hp_component.curr_hp == 9990 and victims[4].hp_component.curr_hp == 10000,
		"torch shock makes exactly three ten-damage hops")
	origin.be_attacked_bullet(1, BulletRegistry.AttackMode.Norm, false, false)
	await _frames(18)
	_check(victims[1].hp_component.curr_hp == 9990, "torch shock cannot trigger within 0.6 seconds")
	await _frames(7)
	origin.be_attacked_bullet(1, BulletRegistry.AttackMode.Norm, false, false)
	await _frames(15)
	_check(victims[1].hp_component.curr_hp == 9980 and victims[2].hp_component.curr_hp == 9980,
		"torch shock re-arms after 0.6 seconds")
	_check(AdventurePlantNegativeEffects.apply(origin, AdventurePlantNegativeEffects.Kind.CACTUS_SHOCK,
		infusion.shot.source_id, 1.0, 0.0, {"cactus_runtime":runtime, "shot":infusion.shot}),
		"native shock profile upgrades the same target")
	infusion.after_hit(origin) # 再次经过火炬不能把同目标的原生感电降档。
	await _frames(6)
	origin.be_attacked_bullet(1, BulletRegistry.AttackMode.Norm, false, false)
	await _frames(15)
	_check(victims[1].hp_component.curr_hp == 9970 and victims[2].hp_component.curr_hp == 9970
		and victims[3].hp_component.curr_hp == 9970 and victims[4].hp_component.curr_hp == 10000,
		"native shock wins, three ten-damage hops with native cooldown")
	await _remove_shots()
	await _clear()

## 同一状态只有一个节拍，原生满伤不被火炬弱化或延长；到期后剩余火炬时限半伤结算。
func _periodic_priority() -> void:
	var torch: Plant023TorchWood = _promoted_torch(0, 2, ["scorch", "venom"]) # 同时授予两个独立状态。
	var burn_target: Zombie000Base = _zombie(NORM, 0, 5)
	var poison_target: Zombie000Base = _zombie(NORM, 1, 5)
	await _frames(3)
	var infusion: RefCounted = torch.capture_infusion()
	var source: Dictionary = infusion.PERIODIC_SOURCE # 正式火炬后备来源。
	AdventurePlantNegativeEffects.apply(burn_target, AdventurePlantNegativeEffects.Kind.BURN, 0, 1.0)
	AdventurePlantNegativeEffects.apply(burn_target, AdventurePlantNegativeEffects.Kind.BURN, torch.get_instance_id(), 2.0, 0.0, source)
	AdventurePlantNegativeEffects.apply(poison_target, AdventurePlantNegativeEffects.Kind.POISON, torch.get_instance_id(), 3.0, 0.0, source)
	AdventurePlantNegativeEffects.apply(poison_target, AdventurePlantNegativeEffects.Kind.POISON, 0, 1.0)
	await _frames(61)
	_check(burn_target.hp_component.curr_hp == 9920 and poison_target.hp_component.curr_hp == 9920,
		"native burn and poison keep two full forty-damage ticks")
	await _frames(60)
	_check(burn_target.hp_component.curr_hp == 9880 and poison_target.hp_component.curr_hp == 9880,
		"native expiry leaves only half-strength ticks")
	await _frames(60)
	_check(burn_target.hp_component.curr_hp == 9880 and poison_target.hp_component.curr_hp == 9840,
		"weak burn lasts two seconds and poison three seconds")
	await _clear()

## 两株火炬消耗同一目标的位移额度。目标固定不前进，单纯等待不能恢复距离。
func _knockback_resilience() -> void:
	var first: Plant023TorchWood = _promoted_torch(0, 2, ["electrocute", "detonate", "shock"])
	var second: Plant023TorchWood = _promoted_torch(0, 3, ["electrocute", "detonate", "shock"])
	var target: Zombie000Base = _zombie(NORM, 0, 5)
	await _frames(3)
	var origin: float = target.global_position.x # 只记录外力的累计距离。
	first.capture_infusion().after_hit(target)
	var capacity: float = target.control_resilience.push_capacity # 初次击退时按脚下的格宽确定。
	var expected: float = 12.0 # 基础等阶的首击距离。
	second.capture_infusion().after_hit(target)
	expected += 12.0 * (1.0 - expected / capacity)
	_check(is_equal_approx(target.global_position.x - origin, expected), "both simultaneous hits consume distance")
	await _frames(30)
	first.capture_infusion().after_hit(target)
	expected += 12.0 * (1.0 - expected / capacity)
	_check(is_equal_approx(target.global_position.x - origin, expected), "repeated knockback uses the remaining distance")
	await _frames(16)
	second.capture_infusion().after_hit(target)
	expected += 12.0 * (1.0 - expected / capacity)
	_check(is_equal_approx(target.global_position.x - origin, expected), "waiting without walking does not replenish distance")
	await _clear()

func _detonation() -> void:
	var torch: Plant023TorchWood = _promoted_torch(0, 3, ["scorch", "detonate"])
	var target: Zombie000Base = _zombie(NORM, 0, 6)
	await _frames(3)
	var infusion: RefCounted = Infusion.capture(torch, torch._promotion_rules)
	for index: int in range(20):
		var bullet: Bullet000NormBase = _shot(GREEN, Vector2(-500, -500), torch.lane)
		infusion.grant(bullet)
		bullet.attack_once(target)
	var detonation: AdventureDetonationChargeEffect = target.get_node_or_null("AdventureDetonationChargeEffect")
	_check(detonation != null and detonation._points == 0.0, "twenty real bullet hits detonate once")
	var before: int = target.hp_component.get_all_hp()
	await _frames(3)
	_check(before-target.hp_component.get_all_hp() >= 180, "existing detonation deals damage")
	await _remove_shots()
	await _clear()

func _loki_pool() -> void:
	var torch: Plant023TorchWood = _promoted_torch(0, 3, ["scorch", "detonate", "devour", "loki"])
	await _frames(3)
	var infusion: RefCounted = Infusion.capture(torch, torch._promotion_rules)
	_check(infusion != null and is_equal_approx(infusion.factor,1.19) and infusion.randomize_payload, "loki full chain factor")
	for kind: int in Loki.POOL:
		var bullet: Bullet000NormBase = _shot(GREEN, torch.global_position + Vector2(15,-37.5), torch.lane, 2.0)
		infusion.grant(bullet)
		_check(Loki.morph(bullet, kind), "loki builds kind %d" % kind)
		await _frames(3)
		if kind == 16:
			var cannon: Bullet016CobCannon
			for entry: Node in _game.bullets.get_children():
				if entry is Bullet016CobCannon:
					cannon = entry
			if _check(cannon != null, "real cob cannon spawned"):
				_check(cannon.bomb_component.resolved_damage() == 4284, "cannon native 1800 scaled by source and infusion")
				cannon.queue_free()
		else:
			var result: Bullet000NormBase = _find_shot()
			if _check(result != null, "loki result exists %d" % kind):
				_check(result.torchwood_infusion == infusion and not result.is_can_up, "loki stamp preserved %d" % kind)
				_check(result is RepeaterStarProjectile if kind == Loki.MORNING_STAR else int(result.bullet_type) == kind, "real projectile class %d" % kind)
				print("LOKI kind=",kind," damage=",result.attack_value)
		await _remove_shots()
	await _clear()
