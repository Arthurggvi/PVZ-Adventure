## Isolated end-to-end daily trial entrance; the production transition and encounter remain authoritative.
extends Node

const TRANSITION := preload("res://scenes/ui/transitions/SceneTransition.tscn")
const DUKE_TRIAL := preload("res://resources/daily_trial/sky_duke.tres")
const Gate := preload("res://scripts/persistence/local_writer_gate.gd")

var _arrival := false
var _registered := false
var _started := false
var _cue := false
var _finished := false
var _opening := false
var _spawn_count := 0
var _stage_name := ""
var _samples: Array[Dictionary] = []
var _last_usec := 0
var _clock: NativeModeBattleClock

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	get_tree().create_timer(90.0, true, false, true).timeout.connect(func():
		push_error("Daily trial Sky Duke entrance timeout")
		get_tree().quit(1))
	_run.call_deferred()

func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	if _last_usec != 0:
		_samples.append({"time": _clock.elapsed_seconds, "frame_ms": float(now - _last_usec) / 1000.0,
			"stage": _stage_name, "zombies": _spawn_count})
	_last_usec = now

func _on_boss(member: ZB000Base) -> void:
	var duke := member as ZB007SkyDuke
	assert(duke != null and not _registered)
	_registered = true
	_stage_name = "registered"
	var cache = duke.get_node("Body/SkyDukeVisual").get("_pages")
	assert(cache.get("_entry_reserve").size() == 6, "Real registration did not consume the transition handoff")
	duke.action_started.connect(func(action: StringName):
		_stage_name = "start:" + str(action)
		if action == &"teleport_in":
			_started = true)
	duke.action_cue.connect(func(action: StringName):
		_stage_name = "cue:" + str(action)
		if action == &"teleport_in":
			_cue = true)
	duke.action_finished.connect(func(action: StringName):
		_stage_name = "end:" + str(action)
		if action == &"teleport_in":
			_finished = true
		# The original opening command and all actual registered reinforcements must survive.
		if action == &"command":
			_opening = true)

func _run() -> void:
	assert(OS.get_user_data_dir().contains("sky-duke-entry-test-profile"))
	if not Gate.held():
		push_warning("SKY_DUKE_TRIAL_TEST_BLOCKED: cannot acquire isolated profile, check the test directory")
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var username: String = "duke-trial-test-%s" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	var repository := DailyTrialRepository.new(Global.global_game_state, Global.adventure_inventory,
		Global.save_service.is_current_profile_loaded, func(): return true)
	var data: Dictionary = repository.ensure_offer({"sky_duke": DUKE_TRIAL})
	assert(not data.is_empty() and data.offer.boss == "sky_duke", "Could not freeze test trial")
	# This observer remains outside the source scene and survives the real transition.
	var host := Node.new()
	get_tree().root.add_child(host)
	get_tree().current_scene = host
	var transition: Node = TRANSITION.instantiate()
	transition.set("reveal_on_ready", false)
	host.add_child(transition)
	assert(DailyTrialEntry.open_trial(transition, repository, data, DUKE_TRIAL), "Trial entry rejected")
	while not is_instance_valid(Global.main_game):
		await get_tree().process_frame
	var game: MainGameManager = Global.main_game
	var presentation: Node = game.get_node("SkyDukePresentation")
	while game.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD or not game.card_manager.is_norm_appeared:
		await get_tree().process_frame
	# The existing scene transition has already handed off all six pages.
	assert(presentation.get("_entry_pages").size() == 6)
	var chooser: CardSlotNorm = game.card_manager.card_slot_norm
	var snapshots: Array[Dictionary] = Global.adventure_inventory.list_cards()
	var selected := 0
	for snapshot: Dictionary in snapshots:
		var candidate: CardCandidateContainer = chooser.card_slot_candidate.get_adventure_candidate(str(snapshot["uid"]))
		if candidate != null and selected < 3:
			candidate.card._on_button_pressed()
			selected += 1
	assert(selected > 0)
	chooser._on_texture_button_pressed()
	while game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	if TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.CharacterSkillTutorial):
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.CharacterSkillTutorial)
	var runtime: DailyTrialBattleRuntime = game.get_node("DailyTrialRuntime")
	_clock = runtime._clock
	var manager: ZombieManager = game.zombie_manager
	manager.boss_member_registered.connect(_on_boss)
	manager.signal_zombie_created.connect(func(_unit: Zombie000Base): _spawn_count += 1)
	while _clock.elapsed_seconds < 1.0:
		await get_tree().process_frame
	assert(manager.get_living_bosses().is_empty() and not runtime.admits_enemy())
	assert(presentation.get("_entry_pages").size() == 6)
	assert(presentation.get("_effects") != null and not presentation.is_processing())
	# Only shorten the idle test duration; the real clock crosses its unmodified 30-second deadline.
	_clock.elapsed_seconds = 29.8
	_stage_name = "preparation"
	set_process(true)
	while _clock.elapsed_seconds < 37.0:
		await get_tree().process_frame
	set_process(false)
	assert(_registered and _started and _cue and _finished and _opening, "Real entrance sequence incomplete")
	assert(manager.get_living_bosses().size() == 1 and _spawn_count > 0)
	assert(presentation.get("_entry_pages").is_empty())
	var duke := manager.get_living_bosses()[0] as ZB007SkyDuke
	assert(duke.hp_component.max_hp == 230000)
	var cache = duke.get_node("Body/SkyDukeVisual").get("_pages")
	assert(cache.get("_entry_reserve").is_empty())
	_samples.sort_custom(func(a: Dictionary, b: Dictionary): return a.frame_ms > b.frame_ms)
	print("DUKE_TRIAL_FRAME_TOP=", JSON.stringify(_samples.slice(0, 12)))
	print("DUKE_TRIAL_ARRIVAL_PASS enemies=", _spawn_count, " samples=", _samples.size())
	get_tree().quit(0)
