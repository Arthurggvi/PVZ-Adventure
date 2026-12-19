extends Node
## Full catalog, native planner and rule revision regression; never uses a real player save.
func _ready() -> void:
	_run.call_deferred()
func _run() -> void:
	var failed: int = 0
	var ordinary: int = 0
	var bosses: int = 0
	var generated: int = 0
	var errors: Array = []
	var tiers: Array[StringName] = AdventureZombieTierCatalog.tier_ids()
	var threat := AdventureZombieTierCatalog.threat_costs()
	var rng := RandomNumberGenerator.new()
	for n: int in range(1,451):
		var p := LadderEncounterPlan.resolve(n,false)
		if p == null:
			failed += 1
			errors.append([n,"plan_null"])
			continue
		var f := p.floor
		var error: Array = []
		if f.is_boss():
			bosses += 1
			if f.initial_sun != (1250 if f.bosses.size()>1 else 1000) or f.limit_ms != (240000 if f.bosses.size()>1 else 180000):
				error.append("boss_contract")
			for e: BossEncounterDefinition in p.phase.boss_encounters:
				var scene: PackedScene = Global.character_registry.get_zombie_boss_info(e.boss_type, CharacterRegistry.ZombieBossInfoAttribute.BossScenes)
				if scene == null:
					error.append("missing_boss")
					continue
				var instance := scene.instantiate() as ZB000Base
				if instance == null:
					error.append("boss_root")
					continue
				if not instance.apply_spawn_tuning(e.skill_configuration,e.ash_damage_fraction_cap):
					error.append("skill_config_rejected")
				instance.free()
		else:
			ordinary += 1
			var wave := p.phase.wave_profile
			if f.initial_sun != 750 or f.limit_ms != 180000 or wave.classic_opening_seconds != 5.0:
				error.append("ordinary_contract")
			rng.seed=n
			for w: int in range(1,f.waves+1):
				var entries := AdventureWavePlanner.build_plan(wave,w,AdventureWavePlanner.wave_budget(wave,w,1),wave.resolve_capacity(),threat,rng)
				if entries.is_empty():
					error.append("empty_wave")
				for x: Dictionary in entries:
					generated+=1
					if int(x.zombie_type)==24 and tiers.find(x.tier_id)>2:
						error.append("giant_cap")
		if not error.is_empty():
			failed+=1
			errors.append([n,error])
		if n%45==0:
			print("CATALOG_PROGRESS ",n," failed=",failed)
	print("CATALOG_RESULT ",JSON.stringify({"ordinary":ordinary,"bosses":bosses,"failed":failed,"errors":errors,"generated":generated,"revision":LadderFloorDefinition.RULES_REVISION}))
	get_tree().quit(0 if failed==0 else 1)
