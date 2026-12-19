## Isolated real gameplay recording. Does not alter stage resources, official player saves, or combat logic.
extends Node

const MUSHROOM := CharacterRegistry.ZombieType.Z043Mushroom
const BODY := CharacterRegistry.ZombieType.Z044FungalBody
var _caption: Label
var _game: MainGameManager
var _manager: ZombieManager
var _formal: bool

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(100.0,true,false,true).timeout.connect(func():
		push_error("Mushroom showcase timeout")
		get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("mushroom-showcase-user"))
	var art_path: String = "res://assets/adventure/zombies/mushroom/"
	var formal: bool = ResourceLoader.exists(art_path+"living.tres") and ResourceLoader.exists(art_path+"body.tres") and ResourceLoader.exists(art_path+"spore_back.tres") and ResourceLoader.exists(art_path+"spore_front.tres")
	if not formal and not "--allow-placeholder" in OS.get_cmdline_user_args():
		push_error("Formal mushroom atlases not installed. Recording aborted.")
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var username: String = "mushroom-test-%s" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	AdventureStageCatalog.mark_cleared(state,&"wonderland.garden_airship",StagePhaseDefinition.Kind.NORMAL)
	var selected: Array[String] = []
	for snapshot: Dictionary in Global.adventure_inventory.list_cards():
		selected.append(str(snapshot["uid"]))
	assert(Global.adventure_inventory.set_deck(selected))
	assert(AdventureSession.enter_stage(AdventureStageRegistry.MUSHROOM_FOREST),AdventureSession.error_message)
	while not is_instance_valid(Global.main_game):
		await get_tree().process_frame
	var battle: MainGameManager = Global.main_game
	while battle.main_game_progress!=MainGameManager.E_MainGameProgress.CHOOSE_CARD or not battle.card_manager.is_norm_appeared:
		await get_tree().process_frame
	var chooser: CardSlotNorm = battle.card_manager.card_slot_norm
	for uid: String in state.selected_card_uids:
		var candidate: CardCandidateContainer = chooser.card_slot_candidate.get_adventure_candidate(uid)
		assert(candidate!=null)
		candidate.card._on_button_pressed()
	chooser._on_texture_button_pressed()
	while battle.main_game_progress!=MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	if TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.CharacterSkillTutorial):
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.CharacterSkillTutorial)
	var manager: ZombieManager = battle.zombie_manager
	_game = battle
	_manager = manager
	_formal = formal
	battle.zombie_manager.zombie_wave_manager.suspend_advancement(&"mushroom_showcase")
	Global.config_service.display_zombie_HP_label = true
	Global.config_service.display_plant_HP_label = true
	_create_caption()
	await _showcase()

func _create_caption() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var strip := ColorRect.new()
	strip.color = Color(0.055,0.09,0.06,0.84)
	strip.position = Vector2(12,540)
	strip.size = Vector2(1042,51)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(strip)
	_caption = Label.new()
	_caption.position = Vector2(24,545)
	_caption.size = Vector2(1010,41)
	_caption.add_theme_font_size_override("font_size",16)
	_caption.add_theme_color_override("font_color",Color(0.90,0.96,0.84))
	layer.add_child(_caption)

func _title(line: String) -> void:
	_caption.text = ("REAL GAME / FINAL ASSETS" if _formal else "REAL GAME / TEMPORARY FUNGUS ART") + "\n" + line
	print("SHOWCASE: "+line)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,false).timeout

func _plant(row: int,col: int) -> Plant000Base:
	var cell: PlantCell = _game.board.cell_at(Vector2i(row,col))
	assert(cell!=null)
	var plant: Plant000Base = cell.create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)
	assert(plant!=null)
	return plant

func _spawn(kind: CharacterRegistry.ZombieType,row: int,col: int) -> Zombie000Base:
	var cell: PlantCell = _game.board.cell_at(Vector2i(row,col))
	assert(cell!=null)
	var unit: Zombie000Base = _manager.create_skill_zombie(kind,row,cell.get_spawn_global_position().x)
	assert(unit!=null)
	return unit

func _body(hp: int) -> Zombie000Base:
	for unit: Zombie000Base in _manager.all_zombies_1d:
		if is_instance_valid(unit) and unit.zombie_type==BODY and not unit.is_death and unit.hp_component.max_hp==hp:
			return unit
	return null

func _showcase() -> void:
	# A real wall-nut provides a native attack target. Nothing here animates a fake sprite or simulates a health value.
	var wall: Plant000Base = _plant(2,3)
	var host: Zombie000Base = _spawn(MUSHROOM,2,6)
	_title("01  Mushroom zombie | 1500 HP / full-health movement")
	await _wait(2.2)
	host.hp_component.Hp_loss(750,BulletRegistry.AttackMode.Norm,false,false)
	assert(is_equal_approx(host.move_component.ori_speed,25.0))
	_title("02  750 HP | naturally reduced movement speed")
	await _wait(2.6)
	host.hp_component.heal(600)
	_title("03  Healing restores speed; native bite when reaching the wall-nut")
	await _wait(3.7)
	# Keep the host in the real action long enough to obtain an actual bite sequence.
	if not host.is_attack:
		var pos: Vector2 = _game.board.cell_at(Vector2i(2,4)).get_spawn_global_position()
		host.global_position.x = pos.x - 18.0
		await _wait(1.4)
	host.hp_component.apply_unblocked_loss(99999)
	_title("04  Host death -> 5000 HP stationary fungus")
	await _wait(1.8)
	var full: Zombie000Base = _body(5000)
	assert(full!=null)
	var origin: PlantCell = _game.board.cell_at_ground_point(full.global_position,full.lane)
	if origin==null:
		origin = BoardQueries.nearest(_game.board,full.global_position,full.lane)
	assert(origin!=null)
	var col: int = origin.row_col.y
	# Three real species, each on a different lane; their native move and attack logic remain active.
	var a: Zombie000Base = _spawn(CharacterRegistry.ZombieType.Z001Norm,1,col+1)
	var b: Zombie000Base = _spawn(CharacterRegistry.ZombieType.Z005Bucket,2,col+1)
	var c: Zombie000Base = _spawn(CharacterRegistry.ZombieType.Z006Paper,3,col+1)
	var hosts: Array[Zombie000Base] = [a,b,c]
	for unit: Zombie000Base in hosts:
		unit.hp_component.apply_body_loss(80)
	_title("05  Radial spores: normal / buckethead / newspaper")
	# Wait on the original 3-second pulse, not a synthetic mutation call.
	await _wait(2.8)
	for unit: Zombie000Base in hosts:
		assert(is_instance_valid(unit) and unit.has_node("FungalMutation"),"Native spore pulse did not infect "+str(unit.zombie_type))
	_title("06  Three infected species: persistent green mycelial marks")
	await _wait(2.4)
	var types: Array[String] = ["Normal","Buckethead","Newspaper"]
	for i: int in range(hosts.size()):
		var victim: Zombie000Base = hosts[i]
		assert(is_instance_valid(victim) and victim.has_node("FungalMutation"))
		var before: Vector2 = victim.global_position
		victim.hp_component.apply_unblocked_loss(99999)
		_title("07  "+types[i]+" | death -> weak fungus, 2000 HP")
		await _wait(1.35)
		var found: bool = false
		for unit: Zombie000Base in _manager.all_zombies_1d:
			if is_instance_valid(unit) and unit.zombie_type==BODY and unit.hp_component.max_hp==2000 and unit.global_position.distance_to(before)<2.0:
				found = true
		assert(found,"Weak fungus not at victim's death location")
	_title("08  Secondary fungal bodies produce their own radial spores")
	await _wait(3.2)
	var weak: Zombie000Base = _body(2000)
	assert(weak!=null)
	weak.hp_component.apply_unblocked_loss(99999)
	_title("09  Weak fungus destroyed; wind dispersal and final heap")
	await _wait(3.1)
	full.hp_component.apply_unblocked_loss(99999)
	_title("10  Full fungus destroyed; no further replacement")
	await _wait(2.9)
	print("SHOWCASE PASS: original engine, three different infected species and actual death conversions")
	get_tree().quit(0)
