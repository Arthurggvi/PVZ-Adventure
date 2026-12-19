## Focused regression for permanent socket marks: physical sequence, capacity and real payload.
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
const Slots=preload("res://scripts/rift/battle/rift_slot_program.gd")
const Payload=preload("res://scripts/rift/battle/rift_event_payload.gd")
const Fire=preload("res://scripts/rift/battle/rift_reworked_fire.gd")
class ProbeProgram extends RiftAffixProgram:
	var shots: Array[Dictionary]=[]
	func emit_shot(shot: Dictionary,_seconds: float=0.0) -> void:
		shots.append(shot)
var failures: int=0
func _ready() -> void:
	call_deferred("_run")
func check(ok: bool,label: String) -> void:
	if ok: print("PASS ",label)
	else:
		failures+=1
		push_error("FAIL "+label)
func _run() -> void:
	var catalog: RiftBuildCatalog=load("res://resources/rift/build/prototype_catalog.tres")
	var build:=RiftBuildState.new(catalog,false,19)
	build.capacity_limit=50
	var base: String=Fixture.card(build,"base","pea",[],4)
	var ammo: String=Fixture.card(build,"projectile","melon")
	var marks: Dictionary={"0":{"id":"slot_rewrite","quality":0},"2":{"id":"lightweight","quality":0},"3":{"id":"time_capsule","quality":0}}
	check(build.inventory.apply_event_mods(base,{"socket_affixes":marks}),"legal socket marks")
	check(build.try_equip(base,0,ammo),"first ammo installed")
	var p: String=Fixture.card(build,"projectile","melon")
	check(build.try_equip(base,2,p),"marked ammo installed")
	var q: String=Fixture.card(build,"projectile","pea")
	check(build.try_equip(base,3,q),"capsule ammo installed")
	var loadouts:=RiftBattleLoadouts.new(build)
	var projection: Dictionary=Slots.project(loadouts,base)
	check(projection.slots==[ammo,ammo,p,q],"slot mark rewrite duplicates following physical slot")
	var def: Dictionary=Payload.project(loadouts,base,p,2,1)
	check(RiftAffixCatalog.sum_effect(def.affixes,"capacity_override")==0.0 and RiftAffixCatalog.multiply_effect(def.affixes,"damage_multiplier")<1.0,"lightweight mark enters actual payload")
	check(build.try_deploy(base,&"test-cell"),"deploy capacity test")
	var expected: int=build.inventory.capacity(base)+build.inventory.capacity(ammo)+build.inventory.capacity(q)
	check(build.used_capacity()==expected,"lightweight mark reduces actual deployed capacity (expected %d actual %d)"%[expected,build.used_capacity()])
	var program:=ProbeProgram.new()
	program.loadouts=loadouts
	var fire=Fire.new(program)
	for index: int in 4:
		var payload: Dictionary=Payload.project(loadouts,base,q,3,index+1)
		var shot: Dictionary=RiftShotEmitter.capture({},payload,80.0,build.base_definition(base))
		shot["base_uid"]=base
		shot["ammo_uid"]=q
		shot["root_world"]=Vector2.ZERO
		shot["aim_world"]=Vector2(500,0)
		shot["program"]=RiftAffixCatalog.effect_map(payload.affixes)
		fire.prepare(shot,3,projection)
		fire.project_shot(shot,build.base_definition(base))
		fire.committed(shot)
	check(program.shots.size()==1,"socket capsule replays after four real root commits")
	print("SOCKET_AUDIT failures=",failures)
	get_tree().quit(int(failures>0))
