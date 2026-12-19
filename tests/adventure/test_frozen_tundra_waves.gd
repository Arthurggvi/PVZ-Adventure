## Production wave planner validation, including exact vehicle quotas and latent sled passengers.
extends Node

const NORMAL_FLAGS := {10:{2:1,1:1,3:1,13:5,14:2},20:{2:1,1:3,3:2,5:2,13:5,14:3},30:{2:1,1:3,3:4,5:4,13:5,14:4}}
const NIGHTMARE_FLAGS := {10:{2:1,1:2,3:1,5:1,13:5,14:2},20:{2:1,1:3,3:3,5:3,13:5,14:2},30:{2:1,1:3,3:4,5:4,13:5,14:3},40:{2:1,1:4,3:4,5:5,13:5,14:4}}
const NORMAL_RANGES := [[1,3,2,3,1,1,0,0],[4,9,3,5,1,1,0,1],[10,10,10,10,5,5,2,2],[11,19,7,9,1,2,1,1],[20,20,16,16,5,5,3,3],[21,29,9,11,2,2,1,2],[30,30,21,21,5,5,4,4]]
const NIGHTMARE_RANGES := [[1,3,3,4,1,1,0,0],[4,9,4,5,1,1,0,1],[10,10,12,12,5,5,2,2],[11,19,8,10,1,2,1,2],[20,20,17,17,5,5,2,2],[21,29,10,12,2,3,1,2],[30,30,20,20,5,5,3,3],[31,39,13,15,2,3,2,3],[40,40,23,23,5,5,4,4]]
const BASE_HP := {1:270,2:270,3:640,5:1370,13:1350,14:1380}

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var stage: StageDefinition = AdventureStageCatalog.load_stage(AdventureStageRegistry.FROZEN_TUNDRA)
	assert(stage!=null)
	var issues: PackedStringArray = stage.validate(AdventureStageCatalog.tier_ids(),AdventureStageCatalog.key_ids())
	assert(issues.is_empty(),str(issues))
	issues = AdventureBattleEnvironmentAdapter.validate_terrain(stage)
	assert(issues.is_empty(),str(issues))
	assert(stage.environment.daytime and stage.environment.daytime_sun and stage.environment.lawn_mowers)
	var normal: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage,StagePhaseDefinition.Kind.NORMAL)
	var nightmare: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage,StagePhaseDefinition.Kind.NIGHTMARE)
	assert(_phase(normal,stage.environment.zombie_power_multiplier,false,NORMAL_FLAGS,NORMAL_RANGES))
	assert(_phase(nightmare,stage.environment.zombie_power_multiplier,true,NIGHTMARE_FLAGS,NIGHTMARE_RANGES))
	var forest: StageDefinition = AdventureStageCatalog.load_stage(AdventureStageRegistry.MUSHROOM_FOREST)
	assert(forest!=null and not forest.environment.daytime and not forest.environment.daytime_sun)
	for kind: int in [StagePhaseDefinition.Kind.NORMAL,StagePhaseDefinition.Kind.NIGHTMARE]:
		var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(forest,kind)
		var level: ResourceLevelData = AdventureBattleEnvironmentAdapter.build(forest,phase)
		assert(level!=null and not level.is_day and not level.is_day_sun)
	print("PASS: 70 waves x 64 samples; seven exact flags; forest night in both phase projections")
	get_tree().quit(0)

func _phase(phase: StagePhaseDefinition,multiplier: int,nm: bool,flags: Dictionary,ranges: Array) -> bool:
	assert(phase!=null and phase.wave_profile!=null and phase.boss_encounters.is_empty())
	assert(not phase.first_clear_requires_boss_kill)
	var p: WaveProfile = phase.wave_profile
	assert(p.wave_count==(40 if nm else 30) and p.flag_wave_numbers()==flags.keys())
	assert(is_equal_approx(p.wave_interval_multiplier,1.5 if nm else 1.6))
	assert(p.bonus_zombie_type==CharacterRegistry.ZombieType.Null)
	var roster: Array[CharacterRegistry.ZombieType] = AdventureStageRoster.zombie_types(phase)
	assert(roster.size()==6 and roster.has(13) and roster.has(14) and not roster.has(1001))
	var threat: Dictionary = AdventureStageCatalog.tier_threat_costs()
	var issues: PackedStringArray = AdventureWavePlanner.validate_affordability(p,multiplier,threat)
	assert(issues.is_empty(),str(issues))
	var rng := RandomNumberGenerator.new()
	rng.seed=108
	var total: int = 0
	var expanded: int = 0
	var vehicles: int = 0
	var final_hp: int = 0
	var early_car_tiers: Dictionary = {}
	var late_car_tiers: Dictionary = {}
	for bounds: Array in ranges:
		for wave: int in range(bounds[0],bounds[1]+1):
			var budget: int = AdventureWavePlanner.wave_budget(p,wave,multiplier)
			for sample: int in range(64):
				var plan: Array[Dictionary] = AdventureWavePlanner.build_plan(p,wave,budget,p.resolve_capacity(),threat,rng)
				assert(plan.size()>=bounds[2] and plan.size()<=bounds[3])
				var counts: Dictionary = {}
				var fixed_cars: Dictionary = {}
				var wave_hp: int = 0
				for entry: Dictionary in plan:
					var species: int = entry.zombie_type
					var tier: StringName = entry.tier_id
					assert(roster.has(species))
					assert(tier in [&"veteran",&"elite"] if nm else tier==&"veteran")
					if species==14:
						assert(entry.get("row",0)==0,"Never bypass the real ice-road selector")
					if species==13:
						if entry.get("row",0)>0:
							var row: int = entry.row
							fixed_cars[row] = fixed_cars.get(row,0)+1
						var stats: Dictionary = early_car_tiers if wave<20 else late_car_tiers
						stats[tier] = stats.get(tier,0)+1
					counts[species] = counts.get(species,0)+1
					wave_hp+=roundi(float(BASE_HP[species])*float(AdventureZombieTierCatalog.get_tier(tier).hp))
				var z: int = counts.get(13,0)
				var s: int = counts.get(14,0)
				assert(z>=bounds[4] and z<=bounds[5] and s>=bounds[6] and s<=bounds[7])
				if flags.has(wave):
					assert(counts==flags[wave],str(counts))
					assert(fixed_cars.size()==5)
					for lane: int in range(1,6):
						assert(fixed_cars[lane]==1)
				else:
					assert(not counts.has(2))
				total+=plan.size()
				expanded+=plan.size()+s*3
				vehicles+=z+s
				if wave==p.wave_count:final_hp+=wave_hp
	print("%s: slots %.2f, expanded %.2f, vehicles %.1f%%, final HP %.1f; early cars %s, late cars %s"%[p.profile_id,float(total)/64.0,float(expanded)/64.0,float(vehicles)/float(total)*100.0,float(final_hp)/64.0,str(early_car_tiers),str(late_car_tiers)])
	return true
