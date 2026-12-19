## Contract test using the registered stage and the real Godot wave planner.
extends Node

const StationDeployment := preload("res://scripts/adventure/stages/transport_station_deployment.gd")
const EXPECTED_NORMAL := {10: [8, 1, 1], 20: [10, 1, 1], 30: [12, 1, 1], 40: [14, 2, 1], 50: [16, 2, 1]}
const EXPECTED_NIGHTMARE := {10: [9, 1, 1], 20: [11, 1, 1], 30: [13, 2, 1], 40: [15, 2, 1], 50: [17, 2, 1]}
const SPECIES := [42, 41, 34, 39, 38, 40]

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var stage: StageDefinition = AdventureStageCatalog.load_stage(AdventureStageRegistry.GARDEN_AIRSHIP)
	assert(stage != null)
	var errors: PackedStringArray = stage.validate(AdventureStageCatalog.tier_ids(), AdventureStageCatalog.key_ids())
	assert(errors.is_empty(), str(errors))
	var terrain: PackedStringArray = AdventureBattleEnvironmentAdapter.validate_terrain(stage)
	assert(terrain.is_empty(), str(terrain))
	var normal: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NORMAL)
	var nightmare: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NIGHTMARE)
	_check_phase(normal, stage.environment.zombie_power_multiplier, EXPECTED_NORMAL, [20, 40], &"veteran", [&"veteran", &"elite"])
	_check_phase(nightmare, stage.environment.zombie_power_multiplier, EXPECTED_NIGHTMARE, [20, 30, 40], &"elite", [&"veteran", &"elite", &"tier4"])
	assert(nightmare.boss_encounters.size() == 1)
	var boss: BossEncounterDefinition = nightmare.boss_encounters[0]
	assert(boss.boss_type == CharacterRegistry.ZombieBossType.ZB007SkyDuke)
	assert(boss.timing == BossEncounterDefinition.Timing.WAVE_CLEARED and boss.wave == 50 and boss.require_defeat)
	assert(boss.summon_rule == BossEncounterDefinition.SummonRule.PERIODIC)
	assert(boss.summon_interval_seconds == 10.0 and boss.summon_count == 3 and boss.phase_two_summon_count == 4 and boss.max_alive_periodic_summons == 12)
	assert(boss.resolve_max_health(300000, true) == 98000 and boss.resolve_max_health(300000, false) == 300000)
	assert(boss.mainline_skill_configuration.action_interval == 10.0 and boss.mainline_skill_configuration.phase_two_interval == 8.0)
	assert(boss.mainline_skill_configuration.transport_count == 2)
	assert(boss.summon_zombie_weights == {34: 3, 41: 3, 42: 4})
	assert(boss.summon_tier_weights == {&"base": 1})
	print("PASS: garden airship 100 waves, 5 raid schedules, rebalanced Sky Duke encounter")
	get_tree().quit(0)

func _check_phase(phase: StagePhaseDefinition, multiplier: int, flags: Dictionary, raid_waves: Array, raid_tier: StringName, tiers: Array) -> void:
	var profile: WaveProfile = phase.wave_profile
	assert(profile.wave_count == 50 and profile.flag_wave_numbers() == [10, 20, 30, 40, 50])
	var threat: Dictionary = AdventureStageCatalog.tier_threat_costs()
	var errors: PackedStringArray = AdventureWavePlanner.validate_affordability(profile, multiplier, threat)
	assert(errors.is_empty(), str(errors))
	var rng := RandomNumberGenerator.new()
	rng.seed = 105
	var armors: Dictionary = {}
	for wave: int in range(1, 51):
		var band: WaveBandDefinition = AdventureWavePlanner.find_band(profile, wave)
		var budget: int = AdventureWavePlanner.wave_budget(profile, wave, multiplier)
		var min_count: int = 999
		var max_count: int = 0
		for _sample: int in range(32):
			var plan: Array[Dictionary] = AdventureWavePlanner.build_plan(profile, wave, budget, profile.resolve_capacity(), threat, rng)
			assert(plan.size() >= band.spawn_count_range.x and plan.size() <= band.spawn_count_range.y, "Wave %d count %d" % [wave, plan.size()])
			min_count = mini(min_count, plan.size())
			max_count = maxi(max_count, plan.size())
			var counts: Array[int] = [0, 0, 0, 0, 0, 0]
			for entry: Dictionary in plan:
				var idx: int = SPECIES.find(entry.zombie_type)
				assert(idx >= 0 and tiers.has(entry.tier_id))
				counts[idx] += 1
				if idx == 0:
					assert(entry.has("rocket_armor") and int(entry.rocket_armor) in [0, 1, 2])
					armors[entry.rocket_armor] = true
			if flags.has(wave):
				assert([plan.size(), counts[3], counts[4]] == flags[wave] and counts[5] == 0, "Flag composition mismatch")
		if flags.has(wave) or wave in [1, 5, 15, 25, 35, 45]:
			print("%s wave %d: %d..%d" % [profile.profile_id, wave, min_count, max_count])
	assert(armors.size() == 3)
	var found: Array[int] = []
	for event: StageEventDefinition in phase.events:
		if event.action_transport_stations.is_empty():
			continue
		found.append(event.wave)
		assert(event.action_count == 4 and event.action_tier_id == raid_tier)
		assert(event.action_zombie_type == 40 and event.trigger == StageEventDefinition.Trigger.WAVE_STARTED)
		assert(event.repeat_rule == StageEventDefinition.RepeatRule.ONCE_PER_PHASE)
		var resolved: Array[Vector2i] = []
		for station: Vector2i in event.action_transport_stations:
			resolved.append(Vector2i(StationDeployment.resolve_index(station.x, 5), StationDeployment.resolve_index(station.y, 17)))
		assert(resolved == [Vector2i(4, 11), Vector2i(0, 11), Vector2i(4, 6), Vector2i(0, 6)])
	assert(found == raid_waves)
