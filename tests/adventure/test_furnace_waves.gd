## Production profiles: bounded heavy formations, no fifth-tier enemies and the original pair encounter.
extends Node

## [total, giant count, catapult count] on each flag.
const NORMAL_FLAGS := {10:[10,1,1],20:[12,1,1],30:[15,2,2],40:[16,2,2],50:[15,2,2]}
const NIGHTMARE_FLAGS := {10:[12,1,1],20:[15,1,1],30:[18,3,2],40:[20,3,2],50:[16,3,2]}
## [first wave, last wave, minimum count, maximum count].
const NORMAL_RANGES := [[1,3,2,4],[4,9,4,6],[10,10,10,10],[11,19,6,8],[20,20,12,12],[21,29,7,9],[30,30,15,15],[31,39,8,10],[40,40,16,16],[41,49,9,11],[50,50,15,15]]
const NIGHTMARE_RANGES := [[1,3,3,5],[4,9,5,7],[10,10,12,12],[11,19,7,9],[20,20,15,15],[21,29,9,11],[30,30,18,18],[31,39,10,12],[40,40,20,20],[41,49,11,13],[50,50,16,16]]
const SPECIES := [1,2,5,7,8,23,24]
const Summon = preload("res://scripts/character/zombie_boss/joe/joe_summon_combat.gd")
const Support = preload("res://scripts/character/zombie_boss/shared/furnace_boss_support_assets.gd")

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var stage: StageDefinition = AdventureStageCatalog.load_stage(AdventureStageRegistry.JOHN_FURNACE)
	assert(stage!=null)
	var issues: PackedStringArray = stage.validate(AdventureStageCatalog.tier_ids(),AdventureStageCatalog.key_ids())
	assert(issues.is_empty(),str(issues))
	issues = AdventureBattleEnvironmentAdapter.validate_terrain(stage)
	assert(issues.is_empty(),str(issues))
	assert(not stage.environment.daytime and stage.environment.daytime_sun and not stage.environment.lawn_mowers)
	for kind: int in [StagePhaseDefinition.Kind.NORMAL,StagePhaseDefinition.Kind.NIGHTMARE]:
		var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage,kind)
		var nm: bool = kind==StagePhaseDefinition.Kind.NIGHTMARE
		assert(_phase(phase,stage.environment.zombie_power_multiplier,nm,NIGHTMARE_FLAGS if nm else NORMAL_FLAGS,NIGHTMARE_RANGES if nm else NORMAL_RANGES))
	assert(Support.TIER==&"elite" and Summon.TIER==&"elite")
	assert(not Summon.resource_paths().is_empty() and Summon.resource_paths(&"tier4").is_empty())
	print("PASS: 100 natural waves, 6400 sampled plans, one fixed-tier flag zombie per wave, ten exact major waves, preserved dual-boss metadata")
	get_tree().quit(0)

func _phase(phase: StagePhaseDefinition,multiplier: int,nm: bool,flags: Dictionary,ranges: Array) -> bool:
	assert(phase!=null and phase.wave_profile!=null)
	var p: WaveProfile = phase.wave_profile
	assert(p.wave_count==50 and p.flag_wave_numbers()==flags.keys())
	assert(is_equal_approx(p.wave_interval_multiplier,1.2 if nm else 1.3))
	assert(p.bonus_zombie_type==CharacterRegistry.ZombieType.Null)
	assert(phase.boss_encounters.size()==(2 if nm else 0))
	if nm:
		var group: StringName=phase.boss_encounters[0].parallel_group
		assert(not group.is_empty())
		for e: BossEncounterDefinition in phase.boss_encounters:
			assert(e.parallel_group==group and e.timing==BossEncounterDefinition.Timing.WAVE_CLEARED and e.wave==50)
			assert(e.max_health_override==300000 and e.require_defeat and e.wait_for_death_presentation)
			assert(e.resolve_max_health(300000,true)==(160000 if e.boss_type==8 else 140000))
			assert(e.resolve_max_health(300000,false)==300000)
			assert(e.natural_waves==BossEncounterDefinition.NaturalWaves.PAUSE_UNTIL_BOSS_EXIT and e.summon_rule==BossEncounterDefinition.SummonRule.NONE)
		assert(phase.boss_encounters[0].boss_type==8 and phase.boss_encounters[1].boss_type==9)
	var threat: Dictionary = AdventureStageCatalog.tier_threat_costs()
	var issues: PackedStringArray = AdventureWavePlanner.validate_affordability(p,multiplier,threat)
	assert(issues.is_empty(),str(issues))
	var rng := RandomNumberGenerator.new()
	rng.seed=109
	var total: int=0
	var giants: int=0
	var cats: int=0
	# Aggregate native planner cost, not raw HP or estimated win rate.
	var score: int=0
	for bounds: Array in ranges:
		for wave: int in range(bounds[0],bounds[1]+1):
			var budget: int=AdventureWavePlanner.wave_budget(p,wave,multiplier)
			for sample: int in range(64):
				var plan: Array[Dictionary]=AdventureWavePlanner.build_plan(p,wave,budget,p.resolve_capacity(),threat,rng)
				assert(plan.size()>=bounds[2]+1 and plan.size()<=bounds[3]+1)
				var counts: Dictionary={}
				var giant_lanes: Array[int]=[]
				for item: Dictionary in plan:
					var species: int=item.zombie_type
					var tier: StringName=item.tier_id
					assert(species in SPECIES and tier in [&"veteran",&"elite",&"tier4"])
					if species==CharacterRegistry.ZombieType.Z002Flag:
						assert(tier==(&"tier4" if nm else &"elite"))
					if species==24:
						assert(tier in [&"veteran",&"elite"])
						if item.get("row",0)>0:
							assert(not giant_lanes.has(item.row))
							giant_lanes.append(item.row)
					counts[species]=counts.get(species,0)+1
					score+=int(item.threat_cost)
				assert(counts.get(CharacterRegistry.ZombieType.Z002Flag,0)==1)
				var g: int=counts.get(24,0)
				var c: int=counts.get(23,0)
				if flags.has(wave):
					assert([plan.size()-1,g,c]==flags[wave],str(counts))
					assert(giant_lanes.size()==g)
				else:
					assert(g==int(wave>=11 and wave%(2 if nm else 3)==0))
					assert(c==int(wave>=4 and wave%(2 if nm else 3)==0))
				total+=plan.size();giants+=g;cats+=c
	assert(giants/64==(27 if nm else 20) and cats/64==(27 if nm else 22))
	assert(absf(total/64.0-(548.0 if nm else 463.0))<5.0)
	assert(absf(score/64.0-(8059.525 if nm else 5291.4625)-50.0*ceilf(float(CharacterRegistry.ZombieSpawnPower[CharacterRegistry.ZombieType.Z002Flag])*float(threat[&"tier4" if nm else &"elite"])))<100.0)
	print("%s: total %.2f, giants %.2f, catapults %.2f, score %.2f"%[p.profile_id,total/64.0,giants/64.0,cats/64.0,score/64.0])
	return true
