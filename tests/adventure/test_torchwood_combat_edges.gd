## 火炬过火实际战斗回归，验证转职命中和防火临界状态。
extends "res://tests/adventure/test_torchwood_original.gd"

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("torchwood-audit"), "isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if await _open_board():
		await _promotion_hits()
		await _resistance_edges()
		await _backward_and_exclusion()
		await _entry_and_splash_cap()
	print("TORCHWOOD_EDGE_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

## 使用正式四转卡片和同一原生发射入口，母株离场后继续三段贯穿。
func _promotion_hits() -> void:
	var torch: Plant023TorchWood = _torch(0, 4)
	var record := PlantCardInstance.new()
	record.uid = "PC000992"
	record.plant_type = PEA
	record.stars = 10
	var ids: Array[String] = ["photosynthesis", "piercing", "hot_blood", "splash"]
	for i: int in range(ids.size()):
		record.set_promotion(i + 1, "promotion_peashooter_" + ids[i])
	var profile: PlantSpawnProfile = PlantSpawnProfile.create(record.to_dict(), AdventureResearchBattleEffects.new())
	var plant: Plant000Base = _at(0, 2).create_plant(PEA, false, false, false, false, profile)
	if not _check(is_instance_valid(plant) and is_instance_valid(torch), "promotion combat fixture"):
		return
	await _frames(3)
	# 确保使用非空的原生命中上下文，验证传递的是对象身份而非重新捕获。
	plant.battle_armored_target_multiplier = 1.2
	var attack: AttackComponentBulletBase = plant.get_node("AttackComponent")
	var runtime := AdventurePeaPromotionRuntime.new()
	runtime._base_pea_damage = 20
	var rules: Dictionary = {}
	for effect: Dictionary in AdventurePromotionCatalog.effects(record).events:
		rules[effect.kind] = effect
	runtime._fire_once(attack, false, 1.7, rules)
	runtime.free()
	var raw: Bullet000NormBase = _find_shot()
	if not _check(raw != null, "promotion source fired"):
		return
	var source_value: int = raw.attack_value
	var context: PlantAttackContext = raw.attack_context
	_check(context != null, "nonempty source context captured")
	plant.be_shovel_kill()
	await _frames(42)
	var fire: Bullet000NormBase = _find_shot()
	if not _check(fire != null and fire.bullet_type == FIRE and fire.attack_context == context, "source death does not erase firing context"):
		await _remove_shots()
		await _clear()
		return
	# 手动调用正式命中入口，只隔离自动碰撞和运动；不模拟扣血。
	fire.set_physics_process(false)
	fire.area_2d_attack.set_deferred("monitoring", false)
	var expected: Array[int] = []
	var actual: Array[int] = []
	for index: int in range(3):
		var target: Zombie000Base = _zombie(NORM, 0, 2 + index * 2)
		var neighbor: Zombie000Base = _zombie(NORM, 1, 2 + index * 2)
		var native_neighbor: Zombie000Base = _zombie(NORM, 0, 2 + index * 2)
		await _frames(2)
		var center: Vector2 = target.hurt_box_component.hurt_box_real.global_position
		fire.global_position = center - Vector2(10, 0)
		neighbor.global_position += center + Vector2(0, 45) - neighbor.hurt_box_component.hurt_box_real.global_position
		native_neighbor.global_position += center + Vector2(40, 0) - native_neighbor.hurt_box_component.hurt_box_real.global_position
		await _frames(3)
		var damage: int = roundi(float(roundi(source_value * 1.4)) * fire.promotion_hit_factors[index])
		var before: int = target.hp_component.get_all_hp()
		var neighbor_before: int = neighbor.hp_component.get_all_hp()
		var native_before: int = native_neighbor.hp_component.get_all_hp()
		fire.attack_once(target)
		var loss: int = before - target.hp_component.get_all_hp()
		var secondary: int = neighbor_before - neighbor.hp_component.get_all_hp()
		var native_loss: int = native_before - native_neighbor.hp_component.get_all_hp()
		var skill: int = roundi(damage * 0.25)
		expected.append(damage)
		actual.append(loss)
		_check(loss == damage, "direct hit phase %d" % (index + 1))
		_check(secondary == skill, "promotion splash phase %d" % (index + 1))
		_check(native_loss == skill + damage / 6, "native and promotion splash phase %d" % (index + 1))
		print("PROMOTION_HIT phase=", index + 1, " direct=", loss, " skill_splash=", secondary, " combined_splash=", native_loss)
		_check(fire.is_queued_for_deletion() == (index == 2), "piercing termination phase %d" % (index + 1))
		target.retire_from_battle()
		neighbor.retire_from_battle()
		native_neighbor.retire_from_battle()
		if index < 2:
			await _frames(3)
	print("PROMOTION_HIT_EXPECTED=", expected, " ACTUAL=", actual)
	await _remove_shots()
	await _clear()

## 四种原生防火资格和破盾当击的实际血池变化；解冻只作用非防火直击。
func _resistance_edges() -> void:
	for kind: int in [CharacterRegistry.ZombieType.Z013Zamboni, CharacterRegistry.ZombieType.Z023Catapult, CharacterRegistry.ZombieType.Z022Ladder, DOOR]:
		var direct: Zombie000Base = _zombie(kind, 0, 4)
		var other: Zombie000Base = _zombie(NORM, 0, 4)
		await _frames(3)
		_check(Bullet006PeaFire.is_fire_resistant(direct), "fire resistant species %d" % kind)
		var center: Vector2 = direct.hurt_box_component.hurt_box_real.global_position
		other.global_position += center + Vector2(43, 0) - other.hurt_box_component.hurt_box_real.global_position
		if kind == DOOR or kind == CharacterRegistry.ZombieType.Z022Ladder:
			direct.hp_component.curr_hp_armor2 = 20
		var before: int = direct.hp_component.get_all_hp()
		var second_before: int = other.hp_component.get_all_hp()
		var fire: Bullet000NormBase = _shot(FIRE, center + Vector2(-70, 0), direct.lane)
		fire.set_physics_process(false)
		fire.area_2d_attack.set_deferred("monitoring", false)
		fire.global_position = center - Vector2(10, 0)
		await _frames(3)
		fire.attack_once(direct)
		_check(before - direct.hp_component.get_all_hp() == 40, "resistant direct damage %d" % kind)
		_check(second_before == other.hp_component.get_all_hp(), "resistant prevents ignition %d" % kind)
		if kind == DOOR or kind == CharacterRegistry.ZombieType.Z022Ladder:
			_check(not Bullet006PeaFire.is_fire_resistant(direct), "broken shield loses resistance %d" % kind)
		print("RESISTANCE species=", kind, " direct=", before-direct.hp_component.get_all_hp(), " splash=", second_before-other.hp_component.get_all_hp())
		await _remove_shots()
		await _clear()
	var target: Zombie000Base = _zombie(NORM, 0, 4)
	var near: Zombie000Base = _zombie(NORM, 0, 4)
	await _frames(3)
	var center: Vector2 = target.hurt_box_component.hurt_box_real.global_position
	near.global_position += center + Vector2(43, 0) - near.hurt_box_component.hurt_box_real.global_position
	target.be_ice_decelerate(10.0)
	near.be_ice_decelerate(10.0)
	_check(target.is_cold_slowed() and near.is_cold_slowed(), "chilled fixtures")
	_shot(FIRE, center + Vector2(-70, 0), target.lane)
	await _frames(35)
	_check(not target.is_cold_slowed() and near.is_cold_slowed(), "direct thaw only")
	await _remove_shots()
	await _clear()

## 反向豌豆也能过火，已经明确不允许变换的派生弹不会丢失专属实现。
func _backward_and_exclusion() -> void:
	var torch: Plant023TorchWood = _torch(0, 4)
	await _frames(3)
	var point: Vector2 = torch.global_position + Vector2(65, -37.5)
	var bullet: Bullet000NormBase = _shot(GREEN, point, torch.lane, 1.5)
	bullet.direction = Vector2.LEFT
	await _frames(20)
	var fire: Bullet000NormBase = _find_shot()
	_check(fire != null and fire.bullet_type == FIRE and fire.attack_value == 42 and fire.direction == Vector2.LEFT, "backward pea inherits power")
	await _remove_shots()
	bullet = _shot(GREEN, point, torch.lane, 1.5)
	bullet.direction = Vector2.LEFT
	bullet.is_can_up = false
	await _frames(20)
	fire = _find_shot()
	_check(fire == bullet and fire.attack_value == 42 and fire.torchwood_base_boosted, "no-morph projectile retains implementation and receives base ignition")
	await _remove_shots()
	await _clear()

## 支路仍在缓出入行时经过火炬，不能停在两条攻击行之间；并检查多人溅射总量。
func _entry_and_splash_cap() -> void:
	var torch: Plant023TorchWood = _torch(0, 4)
	await _frames(3)
	var zone: Vector2 = torch.global_position + Vector2(0, -37.5)
	var shot: BulletLinear000Base = _shot(GREEN, zone + Vector2(-37, -20), torch.lane) as BulletLinear000Base
	shot.change_y(zone.y + 22.0)
	await _frames(25)
	var fire: Bullet000NormBase = _find_shot()
	_check(fire != null and fire.bullet_type == FIRE and absf(fire.global_position.y - zone.y - 22.0) < 0.1, "native side-entry tween preserved")
	await _remove_shots()
	await _clear()
	var direct: Zombie000Base = _zombie(NORM, 0, 4)
	var targets: Array[Zombie000Base] = []
	for i: int in range(4):
		targets.append(_zombie(NORM, 0, 4))
	await _frames(3)
	var center: Vector2 = direct.hurt_box_component.hurt_box_real.global_position
	for i: int in range(targets.size()):
		targets[i].global_position += center + Vector2(42 + 2 * i, 0) - targets[i].hurt_box_component.hurt_box_real.global_position
	_shot(FIRE, center + Vector2(-70, 0), direct.lane)
	await _frames(35)
	var total: int = 0
	for target: Zombie000Base in targets:
		var loss: int = 10000 - target.hp_component.curr_hp
		_check(loss == 10, "four-way original splash divides to ten")
		total += loss
	print("NATIVE_CAP 4 targets total=", total)
	await _remove_shots()
	# 同一真实受击群组，火炬生成的火豆保留直击但采用独立溅射分摊；天然火豆仍为40/13。
	var generated := _shot(FIRE, center + Vector2(-70, 0), direct.lane) as Bullet006PeaFire
	generated.torchwood_generated_splash = true
	var old_values: Array[int] = [] # 逐目标验证实际血池，排除第一次原生溅射。
	for target: Zombie000Base in targets:
		old_values.append(target.hp_component.curr_hp)
	await _frames(35)
	var scoped_total: int = 0
	for i: int in range(targets.size()):
		var loss: int = old_values[i] - targets[i].hp_component.curr_hp
		_check(loss == 3, "torch splash limited to total one third over four targets")
		scoped_total += loss
	_check(scoped_total <= 40 / 3, "torch generated splash stays within aggregate budget")
	await _remove_shots()
	await _clear()
