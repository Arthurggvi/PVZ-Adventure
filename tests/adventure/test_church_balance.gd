extends Node

const NORMAL_FUSIONS := {10:[1,&"veteran"],20:[1,&"veteran"],25:[1,&"veteran"],30:[1,&"elite"],35:[1,&"veteran"],40:[1,&"elite"]}
const NIGHTMARE_FUSIONS := {5:[1,&"veteran"],10:[1,&"elite"],15:[1,&"veteran"],20:[1,&"elite"],25:[1,&"elite"],30:[2,&"elite"],35:[1,&"elite"],40:[2,&"elite"],45:[1,&"elite"],50:[2,&"elite"]}
const Limits = preload("res://scripts/manager/zombie_manager/stone_statue_spawn_limits.gd")

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(45.0, true, false, true).timeout.connect(func(): push_error("CHURCH BALANCE TIMEOUT"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	var stage: StageDefinition = AdventureStageCatalog.load_stage(102)
	assert(stage != null)
	var issues: PackedStringArray = stage.validate(AdventureStageCatalog.tier_ids(), AdventureStageCatalog.key_ids())
	assert(issues.is_empty(), str(issues))
	assert(AdventureBattleEnvironmentAdapter.validate_terrain(stage).is_empty())
	var normal: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NORMAL)
	var nightmare: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NIGHTMARE)
	assert(_check_profile(normal, stage.environment.zombie_power_multiplier, false))
	assert(_check_profile(nightmare, stage.environment.zombie_power_multiplier, true))
	assert(normal.boss_encounters.is_empty() and nightmare.boss_encounters.size() == 1)
	var encounter: BossEncounterDefinition = nightmare.boss_encounters[0]
	assert(encounter.wave == 50 and encounter.resolve_max_health(120000,true) == 120000)
	assert(encounter.summon_interval_seconds == 22.0 and encounter.max_alive_periodic_summons == 12)
	assert(encounter.resolve_periodic_summon_count(1,true) == 6 and encounter.resolve_periodic_summon_count(2,true) == 6)
	assert(encounter.summon_tier_weights == {&"veteran":1})
	assert(OS.get_user_data_dir().contains("church-balance-audit"))
	var nm: bool = "--nightmare" in OS.get_cmdline_user_args()
	Global.save_service.stop_autosave()
	var username: String = "church-balance-%s" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	var selected: Array[String] = []
	for snapshot: Dictionary in Global.adventure_inventory.list_cards(): selected.append(str(snapshot.uid))
	assert(Global.adventure_inventory.set_deck(selected))
	assert(AdventureSession._start_battle_attempt(102,stage,nightmare if nm else normal))
	while not is_instance_valid(Global.main_game): await get_tree().process_frame
	var game: MainGameManager = Global.main_game
	while game.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD or not game.card_manager.is_norm_appeared: await get_tree().process_frame
	var chooser: CardSlotNorm = game.card_manager.card_slot_norm
	for uid: String in selected:
		var candidate: CardCandidateContainer = chooser.card_slot_candidate.get_adventure_candidate(uid)
		assert(candidate != null)
		candidate.card._on_button_pressed()
	chooser._on_texture_button_pressed()
	while game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME: await get_tree().process_frame
	if TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.CharacterSkillTutorial): TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.CharacterSkillTutorial)
	var manager: ZombieManager = game.zombie_manager
	var waves: ZombieWaveManager = manager.zombie_wave_manager
	var runtime: AdventureBattleRuntime = game.adventure_runtime
	assert(game.board.extent == Vector2i(5,10))
	# Invoke the real relight trigger, without waiting on wall-clock animation.
	game.get_node("ChurchLighting").set_process(false)
	assert(waves.curr_wave == -1)
	runtime.on_lights_restored()
	assert(_statues(manager).is_empty(), "Opening protection")
	waves.curr_wave = 0
	runtime.on_lights_restored()
	assert(_statues(manager).size() == 1)
	# 用最后一面旗帜开波前的波次检查复光出怪上限。
	waves.curr_wave = runtime.phase.wave_profile.wave_count - 2
	var cap: int = 7 if nm else 5
	for i: int in range(8): runtime.on_lights_restored()
	var statues: Array[ZombieStoneStatue] = _statues(manager)
	assert(statues.size() == cap, "Actual live cap: %d" % statues.size())
	var lanes: Dictionary = {}
	for z: ZombieStoneStatue in statues:
		assert(z.hp_component.max_hp == 3000 and z.adventure_tier_id == (&"elite" if nm else &"veteran"))
		assert(not z.participates_natural_refresh)
		lanes[z.lane] = lanes.get(z.lane,0)+1
		assert(lanes[z.lane] <= 2)
	# Unlimited legacy calls do not acquire new restrictions.
	var unrestricted = Limits.new(manager.all_zombies_1d,0,0)
	assert(not unrestricted.is_full())
	for lane: int in range(5): assert(unrestricted.allows_lane(lane))
	# Removing one statue immediately releases its capacity.
	statues[0].retire_from_battle(false)
	runtime.on_lights_restored()
	assert(_statues(manager).size() == cap)
	print("CHURCH_STATUES_PASS ", "nightmare" if nm else "normal", " cap=", cap, " lanes=", lanes)
	if nm:
		# Invoke the actual encounter controller and its periodic summons, keeping the full native boss.
		var boss_runtime := AdventureBossEncounter.new()
		add_child(boss_runtime)
		assert(boss_runtime.begin(encounter,waves,manager,AdventureStageCatalog.tier_ids(),false))
		assert(boss_runtime.boss.hp_component.max_hp == 120000)
		boss_runtime._on_summon_tick()
		assert(boss_runtime._summons.size() == 6)
		boss_runtime._on_summon_tick()
		assert(boss_runtime._summons.size() == 12)
		boss_runtime._on_summon_tick()
		assert(boss_runtime._summons.size() == 12)
		for reference: WeakRef in boss_runtime._summons.values():
			var unit: Zombie000Base = reference.get_ref()
			assert(is_instance_valid(unit) and unit.zombie_type == 1 and unit.adventure_tier_id == &"veteran")
		print("CHURCH_BOSS_PASS hp=120000 periodic=6 cap=12 tier=2")
	print("CHURCH_BALANCE_PASS")
	get_tree().quit(0)

func _statues(manager: ZombieManager) -> Array[ZombieStoneStatue]:
	var result: Array[ZombieStoneStatue] = []
	for zombie: Zombie000Base in manager.all_zombies_1d:
		if is_instance_valid(zombie) and zombie is ZombieStoneStatue and not zombie.is_death and not zombie.is_queued_for_deletion():
			result.append(zombie)
	return result

func _check_profile(phase: StagePhaseDefinition, multiplier: int, nm: bool) -> bool:
	var profile: WaveProfile = phase.wave_profile
	assert(profile.wave_count == (50 if nm else 40))
	assert(profile.use_classic_spawn_timing and profile.classic_opening_seconds == (30.0 if nm else 35.0))
	assert(is_equal_approx(profile.wave_interval_multiplier, 1.2 if nm else 1.3))
	var tiers: Dictionary = AdventureStageCatalog.tier_threat_costs()
	var errors: PackedStringArray = AdventureWavePlanner.validate_affordability(profile,multiplier,tiers)
	assert(errors.is_empty(),str(errors))
	var expected: Dictionary = NIGHTMARE_FUSIONS if nm else NORMAL_FUSIONS
	var rng := RandomNumberGenerator.new()
	rng.seed = 102
	var total: int = 0
	var fusion: int = 0
	var samples: int = 128
	for wave: int in range(1,profile.wave_count+1):
		var band: WaveBandDefinition = AdventureWavePlanner.find_band(profile,wave)
		assert(band != null)
		var budget: int = AdventureWavePlanner.wave_budget(profile,wave,multiplier)
		for sample: int in range(samples):
			var plan: Array[Dictionary] = AdventureWavePlanner.build_plan(profile,wave,budget,profile.resolve_capacity(),tiers,rng)
			assert(plan.size() >= band.spawn_count_range.x and plan.size() <= band.spawn_count_range.y)
			var rows: Array[int] = []
			var count: int = 0
			for entry: Dictionary in plan:
				if entry.zombie_type == 29:
					assert(expected.has(wave) and entry.tier_id == expected[wave][1])
					count += 1
					rows.append(int(entry.get("row",0)))
				else:
					assert(entry.zombie_type == 1 and entry.tier_id in ([&"veteran",&"elite"] if nm else [&"veteran"]))
			assert(count == (int(expected[wave][0]) if expected.has(wave) else 0))
			if count == 2: assert(rows[0] > 0 and rows[1] > 0 and rows[0] != rows[1])
			total += plan.size()
			fusion += count
	print("CHURCH_WAVES ",phase.phase_id," total=",float(total)/samples," fusion=",float(fusion)/samples)
	return true
