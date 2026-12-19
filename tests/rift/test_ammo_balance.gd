## Focused balance regressions: authoritative catalog, damage route and derived payloads.
extends Node

const CatalogPath = "res://resources/rift/build/prototype_catalog.tres"
var passed: int = 0
var failed: int = 0
var pending: Array[Dictionary] = []

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
		print("AMMO PASS ", label)
	else:
		failed += 1
		printerr("AMMO FAIL ", label)

func _run() -> void:
	var catalog: RiftBuildCatalog = load(CatalogPath)
	_check(catalog != null and catalog.is_valid(), "formal catalog valid")
	if catalog == null:
		get_tree().quit(2)
		return
	var expected: Dictionary = {"pea":20,"cabbage":20,"corn":15,"ice_pea":20,"fire_pea":40,"star":30,"spore":25,"spike":30,"butter":30,"melon":60,"winter_melon":50,"electric":35,"slime":25,"parasite":25,"sunder":25,"seed":25,"leech":40,"shock":35,"explosive":20,"cob_cannon":400}
	var valid: bool = catalog.projectiles.size() == expected.size()
	for id: String in expected:
		valid = valid and int(catalog.projectiles.get(id,{}).get("damage",-1)) == expected[id]
	_check(valid, "all 20 base damages")
	var ammo: Dictionary = catalog.projectiles
	_check(int(ammo.corn.capacity) == 0 and int(ammo.cabbage.capacity) == 1, "corn and cabbage unchanged")
	_check(RiftAmmoRules.find(ammo.slime.effects,"slime").move == 0.4 and not RiftAmmoRules.find(ammo.slime.effects,"slime").has("shift"), "slime no hostile push suppression")
	_check(RiftAmmoRules.find(ammo.electric.effects,"chain").count == 3 and is_equal_approx(float(RiftAmmoRules.find(ammo.electric.effects,"chain").decay),0.7), "electric three hops")
	_check(RiftAmmoRules.find(ammo.winter_melon.effects,"splash").damage == 25, "winter splash")
	var seed: Dictionary = RiftAmmoRules.find(ammo.seed.effects,"seed")
	_check(seed.damage == 80 and seed.death_damage == 40, "seed separate fire and death values")
	_check(is_equal_approx(float(RiftAmmoRules.find(ammo.leech.effects,"leech").fraction),0.6), "leech ratio")
	var params: Dictionary = {Bullet000NormBase.E_InitParasAttr.Direction:Vector2.RIGHT}
	var build := RiftBuildState.new(catalog,false,7)
	var shot_ammo: Dictionary = ammo.star.duplicate(true)
	shot_ammo.affixes = []
	var shot: Dictionary = RiftShotEmitter.capture(params,shot_ammo,80.0,catalog.bases.pea)
	var children: Array[Dictionary] = RiftShotEmitter.split(shot,Vector2.ZERO,11,12)
	var split_ok: bool = children.size() == 3
	for child: Dictionary in children:
		split_ok = split_ok and int(roundi(child.damage*child.factor)) == 18 and child.range_px == 200.0 and child.split_count == 0 and child.excluded == [11,12]
	_check(split_ok,"native split projection: 3x18, 2.5 cells, excluded original")
	var parasite: Dictionary = ammo.parasite.duplicate(true)
	parasite.affixes = []
	shot = RiftShotEmitter.capture(params,parasite,80.0,catalog.bases.pea)
	var spec: Dictionary = RiftAmmoRules.find(shot.effects,"parasite")
	var first: Dictionary = RiftShotEmitter.propagated_spore(shot,spec,Vector2.ZERO,Vector2.RIGHT,160.0,0,11)
	var second: Dictionary = RiftShotEmitter.propagated_spore(first,first.effects[0],Vector2.ZERO,Vector2.RIGHT,160.0,0,12)
	_check(first.effects[0].generations == 1 and second.effects[0].generations == 0 and is_equal_approx(first.factor,0.75) and is_equal_approx(second.factor,0.5625),"parasite bounded two generations, compounding damage")
	_test_vulnerability()
	_test_death_claims(shot,spec)
	print("RIFT_AMMO_BALANCE_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))

func _test_vulnerability() -> void:
	var zombie := Zombie000Base.new()
	var hp := HpComponentZombie.new()
	zombie.hp_component = hp
	hp.owner_character = zombie
	zombie.add_child(hp)
	_check(hp.resolve_damage(100) == 100,"baseline damage route")
	hp.set_temporary_vulnerability_source(10,0.25)
	hp.set_temporary_vulnerability_source(10,0.25)
	hp.set_temporary_vulnerability_source(11,0.25)
	_check(hp.resolve_damage(100) == 125,"same and multiple sources do not stack")
	_check(hp.outgoing_damage(100) == 100,"sunder never changes attack power")
	hp.set_temporary_vulnerability_source(10,0.0)
	_check(hp.resolve_damage(100) == 125,"one source removal preserves other")
	hp.set_temporary_vulnerability_source(11,0.0)
	_check(hp.resolve_damage(100) == 100,"last source removal restores damage")
	zombie.free()

func _test_death_claims(shot: Dictionary, spec: Dictionary) -> void:
	var game := MainGameManager.new()
	game.bullets = Node2D.new()
	game.add_child(game.bullets)
	var runtime := RiftAmmoRuntime.new(game,game,_enqueue)
	var zombie := Zombie000Base.new()
	zombie.lane = 1
	runtime._queue_parasite(zombie,Vector2.ZERO,spec,shot)
	runtime._queue_parasite(zombie,Vector2.ZERO,spec,shot)
	_check(pending.size() == 1 and pending[0].excluded == zombie.get_instance_id(),"native death and direct receipt share one propagation claim")
	var other := Zombie000Base.new()
	var exhausted: Dictionary = spec.duplicate(true)
	exhausted.generations = 0
	runtime._queue_parasite(other,Vector2.ZERO,exhausted,shot)
	_check(pending.size() == 1,"generation zero cannot propagate")
	runtime.clear()
	zombie.free()
	other.free()
	game.free()

func _enqueue(event: Dictionary) -> void:
	pending.append(event)
