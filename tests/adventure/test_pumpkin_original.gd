extends "res://tests/adventure/test_squash_promotions.gd"
## Native pumpkin regression on the real lawn and pool, without player save data.
const P = CharacterRegistry.PlantType
const SLOT = CharacterRegistry.PlacePlantInCell
const RULES = preload("res://scripts/resources/plant_condition/pumpkin_placement_rules.gd")

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("pumpkin-audit"), "isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if await _open_board():
		await _damage_and_layers()
		await _terrain_and_species()
		await _cob_cannon()
	print("PUMPKIN_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

## Both planting orders must preserve two independent entities and hit paths.
func _damage_and_layers() -> void:
	var cell := _at(0, 2)
	var shell := cell.create_plant(P.P031Pumpkin, false, false) as Plant031Pumpkin
	if not _check(is_instance_valid(shell), "standalone shell"):
		return
	var host := cell.create_plant(P.P004WallNut, false, false)
	if not _check(is_instance_valid(host), "host can enter shell"):
		return
	_check(cell.create_plant(P.P031Pumpkin, false, false) == null, "duplicate shell rejected")
	_check(shell.hp_component.max_hp == 4000, "base HP")
	_check(shell.hp_stage_change_component.boundary_value_hp == [2666, 1333, 0], "native thresholds")
	_check(BulletLinear000Base.first_plant_in_cell(host) == shell, "linear shot to shell")
	_check(BulletLinear000Base.first_plant_in_cell(shell, false) == host, "lob shot bypass")
	_check(cell.get_bungi_target() == host and cell.get_plant_ladder() == shell, "bungee and ladder priority")
	_check(cell.return_plant_null_res(SLOT.Shell) == shell and cell.return_plant_null_res(SLOT.Norm) == host, "separate shovel targets")
	var zombie := _spawn(_at(0, 5), 5000)
	var attack := zombie.attack_component as AttackComponentZombieNorm
	var old_hp: int = host.hp_component.curr_hp
	var front: Sprite2D = shell.get_node("Body/BodyCorrect/Pumpkin_front")
	var targets: Array[int] = [2667, 2666, 1334, 1333]
	var stages: Array[int] = [-1, 0, 0, 1]
	var textures: Array[String] = ["pumpkin_front.png", "pumpkin_damage1.png", "pumpkin_damage1.png", "pumpkin_damage3.png"]
	for i: int in targets.size():
		var target := attack.detect_component.get_first_be_hit_plant_in_cell(host, true)
		_check(target == shell, "bite targets shell " + str(i))
		attack._apply_bite(target, shell.hp_component.curr_hp - targets[i])
		_check(shell.hp_component.curr_hp == targets[i] and host.hp_component.curr_hp == old_hp, "independent damage " + str(i))
		_check(shell.hp_stage_change_component.curr_hp_stage == stages[i] and front.texture.resource_path.to_lower().ends_with(textures[i]), "crack texture " + str(i))
	attack._apply_bite(shell, 100000)
	await _frames(3)
	_check(is_instance_valid(host) and host.hp_component.curr_hp == old_hp, "excess bite does not spill")
	_check(attack.detect_component.get_first_be_hit_plant_in_cell(host, true) == host, "host becomes next bite target")
	shell = cell.create_plant(P.P031Pumpkin, false, false) as Plant031Pumpkin
	if _check(is_instance_valid(shell), "host first then shell"):
		host.be_shovel_kill()
		await _frames(3)
		_check(is_instance_valid(shell) and not shell.is_death and cell.get_bungi_target() == shell, "host removed, shell remains")
	await _clear()

## Real water supports and explicit mutual exclusion, including terrain extensions.
func _terrain_and_species() -> void:
	var land := _at(0, 2)
	var water := _at(2, 2)
	_check(water.create_plant(P.P031Pumpkin, false, false) == null, "bare water cannot hold shell")
	for species: CharacterRegistry.PlantType in [P.P025SeaShroom, P.P020TangleKelp]:
		var aquatic := water.create_plant(species, false, false)
		if _check(is_instance_valid(aquatic), "native aquatic placement " + str(species)):
			_check(not RULES.allows(water, P.P031Pumpkin, SLOT.Shell), "unsupported aquatic host")
			_check(water.create_plant(P.P031Pumpkin, false, false) == null, "aquatic shell rejected")
			aquatic.be_shovel_kill()
			await _frames(3)
	var support := water.create_plant(P.P017LilyPad, false, false)
	if _check(is_instance_valid(support), "lily pad"):
		var shell := water.create_plant(P.P031Pumpkin, false, false)
		_check(is_instance_valid(shell), "shell on lily pad")
		_check(is_instance_valid(water.create_plant(P.P004WallNut, false, false)), "supported normal host")
	var land_shell := land.create_plant(P.P031Pumpkin, false, false)
	if _check(is_instance_valid(land_shell), "land shell"):
		for species: CharacterRegistry.PlantType in [P.P025SeaShroom, P.P020TangleKelp, P.P012GraveBuster, P.P048CobCannon]:
			_check(not RULES.allows(land, species, SLOT.Norm), "reverse restriction " + str(species))
	await _clear()

## Preserve existing two-tile upgrade rules and prove both planting directions.
func _cob_cannon() -> void:
	var first := _at(0, 2)
	var second := _at(0, 3)
	_check(is_instance_valid(first.create_plant(P.P035CornPult, false, false)), "first kernel")
	_check(is_instance_valid(second.create_plant(P.P035CornPult, false, false)), "second kernel")
	var shell := second.create_plant(P.P031Pumpkin, false, false)
	if not _check(is_instance_valid(shell), "shell on second kernel"):
		return
	_check(first.create_plant(P.P048CobCannon, false, false) == null, "upgrade cannot consume covered kernel")
	shell.be_shovel_kill()
	await _frames(3)
	var cannon := first.create_plant(P.P048CobCannon, false, false)
	if _check(is_instance_valid(cannon), "valid two-tile cannon"):
		_check(first.create_plant(P.P031Pumpkin, false, false) == null, "cannon first tile blocked")
		_check(second.create_plant(P.P031Pumpkin, false, false) == null, "cannon second tile blocked")
	await _clear()
