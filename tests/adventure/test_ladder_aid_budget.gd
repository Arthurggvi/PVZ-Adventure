## Actual runtime ledger contract and native mode defaults, without loading a battle/save.
extends Node
const Aid = preload("res://scripts/ladder/battle/ladder_aid_budget.gd")
const Summon = preload("res://scripts/character/zombie_boss/joe/joe_summon_combat.gd")
var checks: int = 0
var failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		printerr("AID_FAIL ", label)

func actor(kind: int, tier: StringName, token: int = 0) -> Zombie000Base:
	var z := Zombie000Base.new()
	z.zombie_type = kind as CharacterRegistry.ZombieType
	z.adventure_tier_id = tier
	if token > 0:
		z.set_meta(Aid.TOKEN, token)
	return z

func register(manager: ZombieManager, ledger: RefCounted, z: Zombie000Base) -> bool:
	if not ledger.admit(z):
		z.free()
		return false
	manager.all_zombies_1d.append(z)
	manager.signal_zombie_created.emit(z)
	return true

func _run() -> void:
	var manager := ZombieManager.new()
	var natural := LadderContinuousSpawnDefinition.new()
	natural.batch_power = 4
	var ledger := Aid.new(manager, {"total":120,"live":36,"giant_tier":&"veteran","formation_count":1}, natural, 4)
	check(ledger.snapshot().held == 80, "mandatory whole formation held")
	check(ledger.reserve(24,&"elite",4,false) < 0, "wrong tier rejected")
	check(ledger.reserve(24,&"veteran",5,false) < 0, "oversized optional batch denied")
	var token: int = ledger.reserve(24,&"veteran",4,false)
	check(token > 0, "optional batch admitted")
	for i in range(4):
		check(register(manager,ledger,actor(24,&"veteran",token)), "registered root")
	ledger.release(token)
	check(ledger.snapshot().spent == 72 and ledger.snapshot().held == 88, "four roots and child/transition reservation")
	check(ledger.reserve(24,&"veteran",4,false) < 0, "second optional batch cannot steal transition reserve")
	var mandatory: int = ledger.reserve(24,&"veteran",4,true)
	check(mandatory > 0, "mandatory transition admitted despite live optional giants")
	for i in range(4):
		check(register(manager,ledger,actor(24,&"veteran",mandatory)), "mandatory root registered")
	ledger.release(mandatory)
	for i in range(8):
		check(register(manager,ledger,actor(25,&"veteran")), "reserved child registered")
	check(ledger.snapshot().spent == 160 and ledger.snapshot().held == 0, "both batches and child costs exact")
	check(not register(manager,ledger,actor(1,&"base")), "live cap refuses extra spawn")
	for z in manager.all_zombies_1d:
		z.free()
	manager.all_zombies_1d.clear()
	check(ledger.snapshot().spent == 160, "death never refunds cumulative expenditure")
	check(register(manager,ledger,actor(1,&"base")), "released live space available")
	for z in manager.all_zombies_1d:
		z.free()
	manager.all_zombies_1d.clear()
	manager.free()
	check(Summon.tier_for(null) == &"elite", "native default stays third tier")
	check(not Summon.resource_paths(&"veteran").is_empty(), "calibrated giant resources present")
	check(Summon.resource_paths(&"tier4").is_empty(), "never exceeds third tier")
	var default := BattleModePolicy.new()
	check(default.boss_formation_tier(&"elite") == &"elite", "default mode retains tier")
	check(default.reserve_enemy_formation(24,&"elite",4,true) == 0, "mainline unrestricted")
	check(not default.owns_continuous_boss_support(), "mainline keeps native ambient support")
	# Revisions partition best times, not unlocks, score or historical clear count.
	var old := LadderCheckpoint.empty()
	old.highest = 1
	old.points = 100
	old.records["1"] = {"first_at":1796350000,"first_ms":30000,"best_ms":30000,"clears":4,"grade":"S","revision":"ladder_v1"}
	var decoded := LadderCheckpoint.decode(old)
	check(not decoded.is_empty() and int(decoded.highest) == 1 and int(decoded.points) == 100, "v1 checkpoint retained")
	var attempt := LadderAttemptRules.begin(decoded, LadderFloorCatalog.floor_at(1), 1796350000)
	check(not attempt.is_empty() and attempt.revision == "ladder_v6" and int(attempt.limit_ms) == 180000, "new attempt freezes v6")
	var receipt := LadderAttemptRules.settle(decoded, str(attempt.id), "victory", 120000, 1000, 1796350001)
	check(not receipt.is_empty(), "v6 result settles")
	check(int(decoded.highest) == 1 and int(decoded.records["1"].clears) == 5, "v1 progress and cumulative clears preserved")
	check(int(decoded.records["1"].best_ms) == 120000 and decoded.records["1"].revision == "ladder_v6", "new time separated from v1")
	check(not LadderCheckpoint.decode(decoded).is_empty(), "mixed revision history decodes")
	print("AID_RESULT ",JSON.stringify({"checks":checks,"failed":failures}))
	get_tree().quit(0 if failures == 0 else 1)
