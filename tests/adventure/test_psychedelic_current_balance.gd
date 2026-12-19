## Regression coverage for the mainline ocean wave counts and encounter rate.
extends Node

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var stage: StageDefinition = AdventureStageCatalog.load_stage(AdventureStageRegistry.PSYCHEDELIC_CURRENT)
	if stage == null:
		_fail("Ocean stage failed to load")
		return
	var errors: PackedStringArray = stage.validate(AdventureStageCatalog.tier_ids(), AdventureStageCatalog.key_ids())
	if not errors.is_empty():
		_fail(str(errors))
		return
	var normal: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NORMAL)
	var nightmare: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NIGHTMARE)
	if not _check_phase(normal, stage.environment.zombie_power_multiplier, 216.0, 40, 18):
		return
	if not _check_phase(nightmare, stage.environment.zombie_power_multiplier, 430.0, 50, 21):
		return
	var boss: BossEncounterDefinition = nightmare.boss_encounters[0]
	if not is_equal_approx(boss.resolve_periodic_summon_interval(true), 5.0 / 1.15) or not is_equal_approx(boss.resolve_periodic_summon_interval(false), 5.0):
		_fail("Incorrect mainline or independent encounter interval")
		return
	if boss.summon_count != 2 or boss.phase_two_summon_count != 3 or boss.max_alive_periodic_summons != 8:
		_fail("Unexpected reinforcement batch or live cap change")
		return
	print("PASS ocean balance: 90 waves x 64 samples, mainline rate +15%, independent rate unchanged")
	get_tree().quit(0)

func _check_phase(phase: StagePhaseDefinition, multiplier: int, baseline: float, waves: int, capacity: int) -> bool:
	var profile: WaveProfile = phase.wave_profile
	var threat: Dictionary = AdventureStageCatalog.tier_threat_costs()
	var errors: PackedStringArray = AdventureWavePlanner.validate_affordability(profile, multiplier, threat)
	if not errors.is_empty():
		_fail(str(errors))
		return false
	if profile.wave_count != waves or profile.resolve_capacity() != capacity:
		_fail("Incorrect wave count or capacity")
		return false
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	var total: int = 0
	for wave: int in range(1, waves + 1):
		var band: WaveBandDefinition = AdventureWavePlanner.find_band(profile, wave)
		var budget: int = AdventureWavePlanner.wave_budget(profile, wave, multiplier)
		for sample: int in range(64):
			var plan: Array[Dictionary] = AdventureWavePlanner.build_plan(profile, wave, budget, capacity, threat, rng)
			if plan.size() < band.spawn_count_range.x or plan.size() > band.spawn_count_range.y:
				_fail("Wave %d produced %d units outside %s" % [wave, plan.size(), band.spawn_count_range])
				return false
			total += plan.size()
	var mean: float = float(total) / 64.0
	var increase: float = mean / baseline - 1.0
	print("%s: %.2f -> %.2f, increase %.2f%%" % [profile.profile_id, baseline, mean, increase * 100.0])
	if absf(increase - 0.3) > 0.015:
		_fail("Wave count increase outside integer-rounding tolerance")
		return false
	return true

func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(1)
