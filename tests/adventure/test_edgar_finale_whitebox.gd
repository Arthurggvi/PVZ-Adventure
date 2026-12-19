## Headless integration smoke test. Run with a disposable profile.
extends Node

const Route = preload("res://scripts/adventure/finale/finale_route.gd")
var _tree: SceneTree
var _deadline: int
var _errors: Array[String] = []
var _policy: EdgarFinalePolicy
var _plant_hp: int
var _plant_species: int
var _sun: int = 12345

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_tree = get_tree()
	_run.call_deferred()

func _run() -> void:
	# This test driver survives the normal scene changes. No game nodes are reparented.
	_tree.current_scene = null
	if _tree.change_scene_to_file(Route.SUMMIT) != OK:
		_fail("opening scene unavailable")
		return
	for index: int in Route.STAGES.size():
		_deadline = Time.get_ticks_msec() + 30000
		var game: MainGameManager
		var doctor: ZB001Doctor
		while Time.get_ticks_msec() < _deadline:
			await _tree.process_frame
			game = Global.main_game
			if is_instance_valid(game):
				var opening := game.canvas_layer_ui.get_node_or_null("CrazyDave") as CrazyDave # 开幕先走原生进退场。
				if is_instance_valid(opening) and opening.dave_dialog_mouse_press_panel.visible:
					opening.dave_dialog_mouse_press_panel.request_advance()
				var conversation: Node = game.get_node_or_null("FinaleFirstAct/FinaleActScreen/FinaleDialogue/NativeConversation") # 半血对白。
				if not is_instance_valid(conversation):
					conversation = game.get_node_or_null("FinaleLawnCombat/FinaleLawnArrival/FinaleDialogue/NativeConversation")
				if is_instance_valid(conversation) and not conversation.closing:
					conversation.request_advance()
			if not is_instance_valid(game) or not game.is_inside_tree() or game.game_para == null:
				continue
			var policy := game.game_para.battle_policy as EdgarFinalePolicy
			if policy == null or policy._index != index or game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
				continue
			var cards: Array[Card] = game.card_manager.card_slot_battle.curr_cards
			if _tree.paused or cards.is_empty() or cards[0].card_context != Card.CardContext.Battle:
				continue
			for member: ZB000Base in game.zombie_manager.get_living_bosses():
				if member is ZB001Doctor and member.is_node_ready():
					doctor = member
					break
			if is_instance_valid(doctor):
				break
		if not is_instance_valid(game) or not is_instance_valid(doctor):
			_fail("timeout at stage %d" % index)
			return
		if index == 0:
			_policy = game.game_para.battle_policy as EdgarFinalePolicy
			var card: Card = game.card_manager.card_slot_battle.curr_cards[0]
			var cell: PlantCell = game.board.cell_at(Vector2i(0,0))
			var plant := cell.create_plant(CharacterRegistry.PlantType.P002SunFlower, false, false, false, false, card.plant_spawn_profile)
			if plant == null:
				_fail("fixture could not plant sunflower")
				return
			_plant_species = int(plant.plant_type)
			_plant_hp = plant.hp_component.curr_hp
			game.card_manager.card_slot_battle.sun_value = _sun
			card.add_cooldown_penalty(50.0)
		elif game.game_para.battle_policy != _policy:
			_errors.append("policy identity changed at %d" % index)
		if doctor.hp_component.max_hp != Route.MAX_HP or doctor.hp_component.curr_hp != Route.opening_hp(index):
			_errors.append("HP mismatch at %d: %d/%d" % [index, doctor.hp_component.curr_hp, doctor.hp_component.max_hp])
		if index > 0 and int(game.card_manager.card_slot_battle.sun_value) < _sun:
			_errors.append("sun balance lost at %d" % index)
		if index == 1:
			var cell: PlantCell = game.board.cell_at(Vector2i(0,0))
			var matched: bool = false
			for plant: Plant000Base in cell.living_plants(true):
				if int(plant.plant_type) == _plant_species and plant.hp_component.curr_hp == _plant_hp:
					matched = true
			if not matched:
				_errors.append("first plant not carried to lawn")
		print("FINALE_TEST_STAGE ", index, " hp=", doctor.hp_component.curr_hp, " floor=", doctor.hp_component.combat_minimum_hp, " scene=", game.scene_file_path)
		if index < Route.STAGES.size() - 1:
			# School's monochrome interval legitimately rejects hits. Wait for film.
			_deadline = Time.get_ticks_msec() + 30000
			while not doctor.phase_allows_forced_loss() and Time.get_ticks_msec() < _deadline:
				await _tree.process_frame
			if not doctor.phase_allows_forced_loss():
				_fail("damage window did not open at stage %d" % index)
				return
			doctor.hp_component.apply_unblocked_loss(doctor.hp_component.curr_hp - Route.threshold(index), BulletRegistry.AttackMode.Norm, false, false, false)
		else:
			doctor.hp_component.apply_unblocked_loss(doctor.hp_component.curr_hp, BulletRegistry.AttackMode.Norm, false, false, false)
			await _tree.process_frame
			await _tree.process_frame
			if _policy._result != 1:
				_errors.append("terminal death not accepted")
	print("FINALE_TEST_DONE errors=", _errors)
	_tree.quit(0 if _errors.is_empty() else 1)

func _fail(message: String) -> void:
	push_error("FINALE_TEST_FAILED: " + message)
	_tree.quit(1)
