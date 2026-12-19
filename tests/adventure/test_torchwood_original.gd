## 原版火炬回归：真实草坪、真实植物和子弹，存档目录隔离。
extends "res://tests/adventure/test_squash_promotions.gd"

const TORCH := CharacterRegistry.PlantType.P023TorchWood
const PEA := CharacterRegistry.PlantType.P001PeaShooterSingle
const GREEN := BulletRegistry.BulletType.Bullet001Pea
const SNOW := BulletRegistry.BulletType.Bullet002PeaSnow
const FIRE := BulletRegistry.BulletType.Bullet006PeaFire
const NORM := CharacterRegistry.ZombieType.Z001Norm
const DOOR := CharacterRegistry.ZombieType.Z007ScreenDoor

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("torchwood-audit"), "isolated user directory"):
		print("USER_DIR=", OS.get_user_data_dir())
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if await _open_board():
		await _conversion()
		await _promotion()
		await _splash(false)
		await _splash(true)
		await _torch_priority()
	print("TORCHWOOD_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _torch(row: int, col: int) -> Plant023TorchWood:
	return _at(row, col).create_plant(TORCH, false, false) as Plant023TorchWood

func _shot(kind: int, at: Vector2, row: int, multiplier: float = 1.0) -> Bullet000NormBase:
	var bullet: Bullet000NormBase = Global.bullet_registry.get_bullet_scenes(kind).instantiate() as Bullet000NormBase
	bullet.init_bullet({
		Bullet000NormBase.E_InitParasAttr.Position: _game.bullets.to_local(at),
		Bullet000NormBase.E_InitParasAttr.BulletLane: row,
		Bullet000NormBase.E_InitParasAttr.DamageMultiplier: multiplier,
	})
	_game.bullets.add_child(bullet)
	return bullet

func _find_shot() -> Bullet000NormBase:
	for entry: Node in _game.bullets.get_children():
		if entry is Bullet000NormBase and not entry.is_queued_for_deletion():
			return entry
	return null

func _remove_shots() -> void:
	for entry: Node in _game.bullets.get_children():
		if entry is Bullet000NormBase:
			entry.queue_free()
	await _frames(3)

func _conversion() -> void:
	var torch: Plant023TorchWood = _torch(0, 3)
	var second: Plant023TorchWood = _torch(0, 5)
	if not _check(torch != null and second != null, "two torchwoods created"):
		return
	await _frames(3)
	var point: Vector2 = torch.global_position + Vector2(-65, -37.5)
	var old: Bullet000NormBase = _shot(SNOW, point, torch.lane, 2.0)
	var origin: Vector2 = old.start_world_position
	await _frames(20)
	var bullet: Bullet000NormBase = _find_shot()
	if _check(bullet != null, "snow pea survives first torch"):
		_check(bullet.bullet_type == GREEN and bullet.attack_value == 40, "snow -> pea, preserves doubled source")
		_check(bullet.last_torchwood_column == 3, "same torch cannot relight")
		_check(bullet.start_world_position == origin, "range origin unchanged")
	await _frames(34)
	bullet = _find_shot()
	if _check(bullet != null, "pea survives second torch"):
		_check(bullet.bullet_type == FIRE and bullet.attack_value == 56, "second torch increases actual attack by forty percent")
		_check(bullet.last_torchwood_column == 5, "next torch registered")
		var splash: SpatterComponent = bullet.get_node_or_null("SpatterComponent")
		_check(splash != null and splash.sum_attack_value == 56, "native splash inherits actual fire damage")
	await _remove_shots()
	# 人工制造跨行物理重叠，原版逻辑行必须阻止转化。
	_shot(GREEN, point, torch.lane + 1)
	await _frames(20)
	bullet = _find_shot()
	_check(bullet != null and bullet.bullet_type == GREEN, "other row never ignites")
	await _remove_shots()
	await _clear()

func _promotion() -> void:
	var torch: Plant023TorchWood = _torch(0, 4)
	var record := PlantCardInstance.new()
	record.uid = "PC000991"
	record.plant_type = PEA
	record.stars = 10
	var ids: Array[String] = ["photosynthesis", "piercing", "hot_blood", "splash"]
	for i: int in range(ids.size()):
		record.set_promotion(i + 1, "promotion_peashooter_" + ids[i])
	var profile: PlantSpawnProfile = PlantSpawnProfile.create(record.to_dict(), AdventureResearchBattleEffects.new())
	var plant: Plant000Base = _at(0, 2).create_plant(PEA, false, false, false, false, profile)
	if not _check(is_instance_valid(plant) and is_instance_valid(torch), "promoted ten-star pea and torch"):
		return
	await _frames(3)
	var attack: AttackComponentBulletBase = plant.get_node("AttackComponent")
	var runtime := AdventurePeaPromotionRuntime.new()
	runtime._base_pea_damage = 20
	var rules: Dictionary = {}
	for effect: Dictionary in AdventurePromotionCatalog.effects(record).events:
		rules[effect.kind] = effect
	runtime._fire_once(attack, false, 1.7, rules)
	var raw: Bullet000NormBase = _find_shot()
	if not _check(raw != null, "real promotion emission"):
		runtime.free()
		return
	var before: int = raw.attack_value
	var multiplier: float = raw.source_damage_multiplier
	var factors: PackedFloat32Array = raw.promotion_hit_factors.duplicate()
	var context: PlantAttackContext = raw.attack_context
	_check(multiplier > 1.0 and before > 34 and factors.size() == 3, "actual star, heat and piercing loaded")
	print("PROMOTION_SOURCE attack=", before, " star_multiplier=", multiplier, " pierce=", factors)
	await _frames(42)
	var fire: Bullet000NormBase = _find_shot()
	if _check(fire != null and fire.bullet_type == FIRE, "real promotion shot ignites"):
		_check(fire.attack_value == roundi(before * 1.4), "increases already scaled actual damage once")
		_check(fire.source_damage_multiplier == multiplier and fire.attack_context == context, "frozen star and attack context")
		_check(fire.max_attack_num == 3 and fire.promotion_hit_factors == factors, "piercing retained")
		_check(fire.payload_impact_effect.is_valid(), "promotion splash callback follows current bullet")
		_check((fire.get_node("SpatterComponent") as SpatterComponent).sum_attack_value == roundi(before * 1.4), "native splash inherits stars and heat")
		print("PROMOTION_FIRE attack=", fire.attack_value, " hit_factors=", fire.promotion_hit_factors)
	runtime.free()
	await _remove_shots()
	await _clear()

func _zombie(kind: int, row: int, col: int) -> Zombie000Base:
	var cell: PlantCell = _at(row, col)
	var manager: ZombieManager = _game.zombie_manager
	var zombie: Zombie000Base = manager.create_norm_zombie(kind, manager.all_zombie_rows[cell.combat_lane], {
		Zombie000Base.E_ZInitAttr.Lane: cell.combat_lane,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType: cell.get_spawn_terrain_type(),
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: false,
	}, cell.get_spawn_global_position())
	if is_instance_valid(zombie):
		zombie.move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsDisable)
		zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		zombie.drop_item_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
		zombie.hp_component.max_hp = 10000
		zombie.hp_component.curr_hp = 10000
	return zombie

## 使用真实重叠区域和直击入口：后方目标在原版矩形内，邻行和防火目标不得分摊。
func _splash(resistant: bool) -> void:
	var direct: Zombie000Base = _zombie(DOOR if resistant else NORM, 0, 4)
	var near: Zombie000Base = _zombie(NORM, 0, 4)
	var door: Zombie000Base = _zombie(DOOR, 0, 4)
	var other_row: Zombie000Base = _zombie(NORM, 1, 4)
	if not _check(is_instance_valid(direct) and is_instance_valid(near) and is_instance_valid(door) and is_instance_valid(other_row), "splash fixtures"):
		return
	await _frames(3)
	var center: Vector2 = direct.hurt_box_component.hurt_box_real.global_position
	near.global_position += center + Vector2(43, 0) - near.hurt_box_component.hurt_box_real.global_position
	door.global_position += center + Vector2(50, 0) - door.hurt_box_component.hurt_box_real.global_position
	other_row.global_position += center + Vector2(47, 0) - other_row.hurt_box_component.hurt_box_real.global_position
	var direct_before: int = direct.hp_component.get_all_hp()
	var near_before: int = near.hp_component.get_all_hp()
	var door_before: int = door.hp_component.get_all_hp()
	var row_before: int = other_row.hp_component.get_all_hp()
	var shot: Bullet000NormBase = _shot(FIRE, center + Vector2(-70, 0), direct.lane)
	await _frames(35)
	var direct_loss: int = direct_before - direct.hp_component.get_all_hp()
	var near_loss: int = near_before - near.hp_component.get_all_hp()
	print("SPLASH resistant=", resistant, " direct=", direct_loss, " near=", near_loss, " door=", door_before - door.hp_component.get_all_hp(), " other_row=", row_before - other_row.hp_component.get_all_hp())
	_check(direct_loss == 40, "native direct hit 40")
	_check(near_loss == (0 if resistant else 13), "native splash conditional 13")
	_check(door_before == door.hp_component.get_all_hp(), "door excludes splash")
	_check(row_before == other_row.hp_component.get_all_hp(), "cross-row splash forbidden")
	await _remove_shots()
	await _clear()

func _torch_priority() -> void:
	var torch: Plant023TorchWood = _torch(0, 4)
	var zombie: Zombie000Base = _zombie(NORM, 0, 4)
	if not _check(is_instance_valid(torch) and is_instance_valid(zombie), "torch priority fixture"):
		return
	await _frames(3)
	var zone: Vector2 = torch.global_position + Vector2(0, -37.5)
	zombie.global_position += zone + Vector2(-35, 0) - zombie.hurt_box_component.hurt_box_real.global_position
	var old_hp: int = zombie.hp_component.get_all_hp()
	_shot(GREEN, zone + Vector2(-85, 0), torch.lane)
	await _frames(40)
	print("TORCH_PRIORITY loss=", old_hp - zombie.hp_component.get_all_hp())
	_check(old_hp - zombie.hp_component.get_all_hp() == 28, "overlapping zombie gets ignited hit")
	await _remove_shots()
	await _clear()
