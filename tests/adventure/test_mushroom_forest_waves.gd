## Validate the production stage, exact flag formations, bounded fungal quotas and species-specific tiers.
extends Node

const NORMAL_FLAGS := {10: {1: 3, 3: 2, 5: 1, 22: 1, 43: 2}, 20: {1: 4, 3: 3, 5: 2, 22: 1, 43: 2}, 30: {1: 4, 3: 4, 5: 3, 22: 1, 43: 2}, 40: {1: 4, 3: 4, 5: 3, 22: 2, 43: 3}}
const NIGHTMARE_FLAGS := {10: {1: 4, 3: 3, 5: 1, 22: 1, 43: 3}, 20: {1: 4, 3: 3, 5: 2, 22: 1, 27: 1, 43: 3}, 30: {1: 4, 3: 4, 5: 2, 22: 1, 27: 1, 43: 4}, 40: {1: 4, 3: 4, 5: 3, 22: 2, 27: 1, 43: 4}, 50: {1: 5, 3: 4, 5: 3, 22: 2, 27: 1, 43: 5}}
const NORMAL_RANGES := [[1, 3, 1, 2], [4, 9, 3, 4], [10, 10, 9, 9], [11, 19, 5, 7], [20, 20, 12, 12], [21, 29, 6, 8], [30, 30, 14, 14], [31, 39, 7, 9], [40, 40, 16, 16]]
const NIGHTMARE_RANGES := [[1, 3, 2, 3], [4, 9, 4, 6], [10, 10, 12, 12], [11, 19, 6, 8], [20, 20, 14, 14], [21, 29, 7, 9], [30, 30, 16, 16], [31, 39, 8, 10], [40, 40, 18, 18], [41, 49, 9, 11], [50, 50, 20, 20]]
const NORMAL_SINGLES := [14, 18, 24, 28, 34, 38]
const NIGHTMARE_SINGLES := [13, 16, 19, 23, 26, 29, 33, 36, 39, 43, 46, 49]
const NORMAL_LANES := {10: [2, 5], 20: [1, 4], 30: [3, 6], 40: [2, 4, 6]}
const NIGHTMARE_LANES := {10: [1, 3, 5], 20: [2, 4, 6], 30: [1, 2, 4, 6], 40: [1, 3, 4, 6], 50: [1, 2, 3, 5, 6]}
const NIGHTMARE_ELITE_LANES := {30: [4], 40: [3, 6], 50: [2, 5]}
const NIGHTMARE_ELITE_SINGLES := [36, 39, 46, 49]

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var stage: StageDefinition = AdventureStageCatalog.load_stage(AdventureStageRegistry.MUSHROOM_FOREST)
	assert(stage != null)
	var issues: PackedStringArray = stage.validate(AdventureStageCatalog.tier_ids(),AdventureStageCatalog.key_ids())
	assert(issues.is_empty(),str(issues))
	issues = AdventureBattleEnvironmentAdapter.validate_terrain(stage)
	assert(issues.is_empty(),str(issues))
	var normal: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage,StagePhaseDefinition.Kind.NORMAL)
	var nightmare: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage,StagePhaseDefinition.Kind.NIGHTMARE)
	if not _phase(normal,stage.environment.zombie_power_multiplier,false,NORMAL_FLAGS,NORMAL_RANGES):
		get_tree().quit(1)
		return
	if not _phase(nightmare,stage.environment.zombie_power_multiplier,true,NIGHTMARE_FLAGS,NIGHTMARE_RANGES):
		get_tree().quit(1)
		return
	print("PASS: all 90 configured waves, 5760 sampled plans, nine exact flag waves")
	get_tree().quit(0)

func _phase(phase: StagePhaseDefinition,multiplier: int,nm: bool,flags: Dictionary,ranges: Array) -> bool:
	assert(phase != null and phase.wave_profile != null)
	var profile: WaveProfile = phase.wave_profile
	assert(profile.wave_count == (50 if nm else 40))
	assert(profile.flag_wave_numbers() == flags.keys())
	assert(is_equal_approx(profile.wave_interval_multiplier,1.25 if nm else 1.4))
	assert(profile.use_classic_spawn_timing and profile.classic_opening_seconds == (25.0 if nm else 35.0))
	assert(profile.conceal_until_encountered == [43])
	assert(phase.boss_encounters.is_empty() and not phase.first_clear_requires_boss_kill)
	assert(profile.bonus_zombie_type == CharacterRegistry.ZombieType.Null)
	var threat: Dictionary = AdventureStageCatalog.tier_threat_costs()
	var issues: PackedStringArray = AdventureWavePlanner.validate_affordability(profile,multiplier,threat)
	assert(issues.is_empty(),str(issues))
	var roster: Array[CharacterRegistry.ZombieType] = AdventureStageRoster.zombie_types(phase)
	assert(roster.size() == (6 if nm else 5) and roster.has(43) and roster.has(22))
	assert(not roster.has(44) and roster.has(27)==nm)
	var rng := RandomNumberGenerator.new()
	rng.seed = 106
	var total: int = 0
	var mushrooms: int = 0
	var elite_hosts: int = 0
	var singles: Array = NIGHTMARE_SINGLES if nm else NORMAL_SINGLES
	var lanes: Dictionary = NIGHTMARE_LANES if nm else NORMAL_LANES
	for bounds: Array in ranges:
		for wave: int in range(bounds[0],bounds[1]+1):
			var budget: int = AdventureWavePlanner.wave_budget(profile,wave,multiplier)
			for _sample: int in range(64):
				var plan: Array[Dictionary] = AdventureWavePlanner.build_plan(profile,wave,budget,profile.resolve_capacity(),threat,rng)
				assert(plan.size()>=bounds[2] and plan.size()<=bounds[3],"Count out of range at %d: %d"%[wave,plan.size()])
				var counts: Dictionary = {}
				var host_rows: Array[int] = []
				var elite_rows: Array[int] = []
				for entry: Dictionary in plan:
					var kind: int = entry.zombie_type
					var tier: StringName = entry.tier_id
					assert(roster.has(kind) and kind != 44)
					assert(tier in [&"veteran",&"elite"] if nm else tier == &"veteran")
					counts[kind] = counts.get(kind,0)+1
					if kind==43:
						host_rows.append(int(entry.get("row",0)))
						if tier==&"elite":
							elite_rows.append(int(entry.get("row",0)))
				var mc: int = counts.get(43,0)
				if flags.has(wave):
					assert(counts==flags[wave],"Wrong flag composition %d: %s"%[wave,str(counts)])
					assert(host_rows==lanes[wave])
					assert(elite_rows==(NIGHTMARE_ELITE_LANES.get(wave,[]) if nm else []))
				else:
					assert(mc==int(singles.has(wave)))
					assert(elite_rows.size()==int(nm and NIGHTMARE_ELITE_SINGLES.has(wave)))
				total+=plan.size()
				mushrooms+=mc
				elite_hosts+=elite_rows.size()
	assert(mushrooms==64*(31 if nm else 15))
	assert(elite_hosts==64*(9 if nm else 0))
	print("%s: mean total %.2f, exact host quota %d, tier3 hosts %d"%[profile.profile_id,float(total)/64.0,mushrooms/64,elite_hosts/64])
	return true
