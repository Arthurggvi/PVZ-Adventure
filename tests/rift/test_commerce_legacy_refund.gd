## A paid pre-audit reroll which is provably no longer installable must refund exactly once.
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
const Archive=preload("res://scripts/rift/run/rift_draw_archive.gd")
const Forge=preload("res://scripts/rift/run/rift_forge_draw.gd")
const K=RiftCheckpointRead.Kind

func _ready()->void:
	_run.call_deferred()

func _run()->void:
	var rules:RiftRunRules=load("res://resources/rift/run_v1.tres")
	var full:Dictionary={"id":"magazine_full","quality":0}
	var before:Dictionary={"id":"magazine_mix","quality":0}
	for seed:int in range(1,101):
		var s:RiftRunState=Fixture.create(rules,seed)
		s.data.sun=100000
		s.data.floor=3
		s.data.room=7
		s.data.trials=[]
		for floor:int in [1,2]:
			var offers:Array=rules.cycle.trial_offers(seed,floor,"regular",s.data.trials,str(s.data.theme))
			s.data.trials.append({"id":offers[0],"floor":floor,"context":"regular"})
		s.refresh_route()
		var room:String=""
		for id:String in s.data.route:
			if rules.kind_of(id)=="blacksmith":
				room=id
				break
		if room.is_empty() or not RiftRunFlow.select_room(s,room):
			continue
		var uid:String=s.build.base_ids()[0]
		if not s.build.inventory.replace_affixes(uid,[full,before]):
			continue
		var draw:Dictionary=Forge.freeze(s,uid,1,Archive.BEFORE_CAPABILITY_AUDIT)
		var after:Dictionary=Forge.replay(s,uid,1,0,draw)
		var card:Dictionary=s.build.inventory.card(uid)
		if after.is_empty() or RiftForgePlan.legal_records(s,card,[full,after],uid):
			continue
		var cost:int=rules.commerce.reroll_price(RiftCommerceInventory.book_tier(s,before),0)
		var raw:Dictionary=s.to_dict()
		raw.sun-=cost
		raw.commerce.used=1
		raw.commerce.rerolls=1
		raw.commerce.pending={"target":uid,"index":1,"before":before,"after":after}
		var checkpoint:Dictionary={}
		RiftRunStorage.put(checkpoint,rules,{"schema_version":3,"active_run":JSON.parse_string(JSON.stringify(raw))})
		var read:RiftCheckpointRead=RiftCheckpointLifecycle.inspect(checkpoint,rules)
		var recovered:bool=read.kind==K.REPAIRABLE and read.repair!=null and read.repair.data.sun==s.data.sun and read.repair.data.commerce.used==0 and read.repair.data.commerce.rerolls==0 and read.repair.data.commerce.pending.is_empty() and read.repair.build.inventory.card(uid).affixes==[full,before]
		var applied:Dictionary=RiftCheckpointLifecycle.prepare(checkpoint,rules,read,false) if recovered else {}
		var replay:bool=not applied.is_empty() and RiftCheckpointLifecycle.inspect(applied,rules).kind==K.ACTIVE and RiftCheckpointLifecycle.prepare(applied,rules,read,false).is_empty()
		raw.commerce.pending.after=before
		RiftRunStorage.put(checkpoint,rules,{"schema_version":3,"active_run":raw})
		var rejected:bool=RiftCheckpointLifecycle.inspect(checkpoint,rules).kind==K.UNREADABLE
		print("REFUND RESULT recovered=",recovered," once=",replay," forged_rejected=",rejected," seed=",seed," after=",after," price=",cost)
		get_tree().quit(0 if recovered and replay and rejected else 1)
		return
	printerr("REFUND RESULT no deterministic incompatible fixture")
	get_tree().quit(1)
