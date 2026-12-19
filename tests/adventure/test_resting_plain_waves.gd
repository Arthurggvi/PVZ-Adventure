## 验收安息平原全部波次规划数量、等阶、兵种和无蹦极事件。
extends Node

const NORMAL_FLAGS := {10:{1:5,5:1,6:7},20:{1:10,5:4,6:12,7:2},30:{1:12,5:4,6:16,7:4}}
const NIGHTMARE_FLAGS := {10:{1:8,6:8},20:{1:12,5:4,6:14,7:2},30:{1:12,5:4,6:16,7:2,22:2},40:{1:12,5:4,6:18,7:4,22:2}}
const NORMAL_RANGES := [[1,3,1,3],[4,9,4,6],[10,10,13,13],[11,19,12,16],[20,20,28,28],[21,29,16,20],[30,30,36,36]]
const NIGHTMARE_RANGES := [[1,3,4,5],[4,9,7,9],[10,10,16,16],[11,19,12,16],[20,20,32,32],[21,29,16,20],[30,30,36,36],[31,39,20,24],[40,40,40,40]]

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var stage: StageDefinition = AdventureStageCatalog.load_stage(AdventureStageRegistry.RESTING_PLAIN)
	assert(stage != null)
	var issues: PackedStringArray = stage.validate(AdventureStageCatalog.tier_ids(), AdventureStageCatalog.key_ids())
	assert(issues.is_empty(), str(issues))
	assert(AdventureBattleEnvironmentAdapter.validate_terrain(stage).is_empty())
	var normal: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NORMAL)
	var nightmare: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NIGHTMARE)
	if not _check_phase(normal, stage.environment.zombie_power_multiplier, NORMAL_FLAGS, NORMAL_RANGES, false):
		get_tree().quit(1)
		return
	if not _check_phase(nightmare, stage.environment.zombie_power_multiplier, NIGHTMARE_FLAGS, NIGHTMARE_RANGES, true):
		get_tree().quit(1)
		return
	print("PASS: Resting Plain 70 waves x 64 samples, no bungee events, no Boss")
	get_tree().quit(0)

func _check_phase(phase: StagePhaseDefinition, multiplier: int, flags: Dictionary, ranges: Array, nightmare: bool) -> bool:
	var profile: WaveProfile = phase.wave_profile
	assert(profile.wave_count == (40 if nightmare else 30))
	assert(profile.flag_wave_numbers() == flags.keys())
	assert(is_equal_approx(profile.wave_interval_multiplier, 1.35 if nightmare else 1.4))
	assert(profile.use_classic_spawn_timing and profile.classic_opening_seconds == (25.0 if nightmare else 40.0))
	assert(profile.resolve_capacity() == (40 if nightmare else 36))
	assert(phase.boss_encounters.is_empty() and not phase.first_clear_requires_boss_kill)
	var threat: Dictionary = AdventureStageCatalog.tier_threat_costs()
	var errors: PackedStringArray = AdventureWavePlanner.validate_affordability(profile, multiplier, threat)
	assert(errors.is_empty(), str(errors))
	var roster: Array[CharacterRegistry.ZombieType] = AdventureStageRoster.zombie_types(phase)
	assert(not roster.has(21) and roster.has(22) == nightmare)
	assert(roster.size() == (5 if nightmare else 4))
	var rng := RandomNumberGenerator.new()
	rng.seed = 104
	var total_count: int = 0
	var paper_count: int = 0
	var ladder_count: int = 0
	var total_power: int = 0
	var peak_power: int = 0
	for bounds: Array in ranges:
		for wave: int in range(bounds[0], bounds[1] + 1):
			var budget: int = AdventureWavePlanner.wave_budget(profile, wave, multiplier)
			for _sample: int in range(64):
				var plan: Array[Dictionary] = AdventureWavePlanner.build_plan(profile, wave, budget, profile.resolve_capacity(), threat, rng)
				assert(plan.size() >= bounds[2] and plan.size() <= bounds[3], "Wave %d size %d" % [wave, plan.size()])
				var counts: Dictionary = {}
				var wave_power: int = 0
				for entry: Dictionary in plan:
					var kind: int = entry.zombie_type
					assert(kind in [1,6,5,7] or (nightmare and kind == 22))
					assert(entry.tier_id == &"veteran")
					wave_power += int(entry.threat_cost)
					if kind == 22:
						ladder_count += 1
					counts[kind] = counts.get(kind,0)+1
					paper_count += int(kind == 6)
				if flags.has(wave):
					assert(counts == flags[wave], str(counts))
				total_count += plan.size()
				total_power += wave_power
				peak_power = maxi(peak_power, wave_power)
	assert(float(paper_count)/total_count > 0.32 and float(paper_count)/total_count < 0.46)
	assert(absf(float(total_count)/64.0 - (671.5 if nightmare else 401.0)) < 2.0)
	if nightmare:
		assert(float(ladder_count)/total_count > 0.015 and float(ladder_count)/total_count < 0.055)
	else:
		assert(ladder_count == 0)
	assert(phase.events.is_empty())
	print("%s: average total %.2f, newspaper share %.3f, ladder share %.3f, threat %.2f, peak %d" % [profile.profile_id, float(total_count)/64, float(paper_count)/total_count, float(ladder_count)/total_count, float(total_power)/64, peak_power])
	return true
