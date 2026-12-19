extends "res://tests/adventure/test_squash_promotions.gd"

var failed := false
func check(value: bool, message: String) -> void:
	if not value:
		failed = true
		push_error("URBAN TEST: " + message)

func _run() -> void:
	Global.save_service.stop_autosave()
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 50000
	level.prechosen_cards = [ResourceCardReference.create(ResourceCardReference.CardType.Plant, CharacterRegistry.PlantType.P004WallNut)]
	Global.game_para = level
	assert(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn") == OK)
	for frame: int in range(600):
		await get_tree().physics_frame
		if is_instance_valid(Global.main_game) and Global.main_game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			break
	var battle: MainGameManager = Global.main_game
	var manager: ZombieManager = battle.zombie_manager
	assert(manager.is_game_running())
	print("URBAN BATTLE READY")
	var leader := manager.create_skill_zombie(CharacterRegistry.ZombieType.Z046UrbanJackson, 2, 800.0)
	var dancer := manager.create_skill_zombie(CharacterRegistry.ZombieType.Z047UrbanDancer, 1, 780.0)
	var pole := manager.create_skill_zombie(CharacterRegistry.ZombieType.Z048UrbanPole, 3, 790.0)
	var paper := manager.create_skill_zombie(CharacterRegistry.ZombieType.Z049UrbanPaper, 4, 830.0)
	var balloon := manager.create_skill_zombie(CharacterRegistry.ZombieType.Z050UrbanBalloon, 0, 810.0)
	var giant := manager.create_skill_zombie(CharacterRegistry.ZombieType.Z051UrbanGargantuar, 2, 850.0)
	assert(leader != null and dancer != null and pole != null and paper != null and balloon != null and giant != null)
	check(paper.hp_component.damage_block.value == 50, "paper initial block")
	check((balloon.hp_component as HpComponentZombie).curr_hp_armor1 == 5, "balloon fixed hit count")
	dancer.hp_component.Hp_loss(dancer.hp_component.max_hp + 500, BulletRegistry.AttackMode.Norm, false, false)
	check(dancer.hp_component.curr_hp == 1 and not dancer.is_death, "first lethal hit locks health")
	check(dancer.hp_component.is_damage_immune(), "down immunity")
	check(dancer.state_machine._visual_override == &"urban/recovery", "dedicated recovery clip")
	var original_body_scale: Vector2 = dancer.body.scale
	var knee: Sprite2D = dancer.get_node("Body/BodyCorrect/Zombie_Jackson_outerleg_lower")
	var standing_knee: float = knee.rotation
	dancer.hp_component.Hp_loss(500, BulletRegistry.AttackMode.Norm, false, false)
	check(dancer.hp_component.curr_hp == 1, "down remains alive")
	leader._summon_entourage()
	check(leader._entourage.size() == 4, "four urban dancers")
	check(pole.has_node("UrbanDanceStatus") and paper.has_node("UrbanDanceStatus"), "global dance")
	var initial_lane := paper.lane
	paper.hp_component.Hp_loss(1000, BulletRegistry.AttackMode.Norm, false, false)
	check(paper.hp_component.is_damage_immune(), "paper broken: immune")
	check(paper.hp_component.damage_block.value == 0, "paper broken: no block")
	for i: int in range(4):
		balloon.hp_component.Hp_loss(100, BulletRegistry.AttackMode.Norm, false, false)
	check((balloon.hp_component as HpComponentZombie).curr_hp_armor1 == 1, "four hits")
	balloon.hp_component.Hp_loss(100, BulletRegistry.AttackMode.Norm, false, false)
	check(balloon.is_pop and balloon._gliding, "fifth hit starts glide")
	check(balloon.hp_component.resolve_damage(100) == 20, "glide DR 80 percent")
	pole.hp_component.Hp_loss(ceil(pole.hp_component.max_hp * 0.5), BulletRegistry.AttackMode.Norm, false, false)
	check(not pole._has_pole, "half health consumes pole")
	await get_tree().create_timer(3.2).timeout
	check(not paper.hp_component.is_damage_immune() and paper._rush, "paper rush after three seconds")
	check(is_equal_approx(dancer.body.scale.y, original_body_scale.y), "recovery preserves body scale")
	check(absf(knee.rotation - standing_knee) > 0.15, "recovery articulates knee")
	check(dancer.state_machine._visual_override == &"urban/recovery", "native manager did not overwrite recovery")
	check(not balloon._gliding and balloon.hp_component.resolve_damage(100) == 100, "glide expiry")
	check(paper.lane != initial_lane, "two second lane shift")
	await get_tree().create_timer(2.1).timeout
	check(dancer.hp_component.curr_hp == dancer.hp_component.max_hp and not dancer._down, "five second full revival")
	check(dancer.state_machine._visual_override.is_empty(), "native pose ownership restored")
	dancer.hp_component.Hp_loss(dancer.hp_component.max_hp + 500, BulletRegistry.AttackMode.Norm, false, false)
	check(dancer.is_death, "second lethal hit is death")
	print("URBAN BATTLE ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)
