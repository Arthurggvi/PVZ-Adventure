## Frozen commerce and legacy capability migration regression. All fixtures are isolated, no player saves.
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
const Archive=preload("res://scripts/rift/run/rift_draw_archive.gd")
const Forge=preload("res://scripts/rift/run/rift_forge_draw.gd")
const Batch=preload("res://scripts/rift/run/events/rift_event_book_batch.gd")
const K=RiftCheckpointRead.Kind
var passed:int=0
var failed:int=0

func _ready()->void:
	_run.call_deferred()

func check(ok:bool,label:String)->bool:
	if ok: passed+=1
	else: failed+=1
	print("PERSIST ","PASS " if ok else "FAIL ",label)
	return ok

func _copy(s:RiftRunState,schema:int=4)->RiftRunState:
	return RiftRunState.decode(s.rules,JSON.parse_string(JSON.stringify(s.to_dict())),schema)

func _open(rules:RiftRunRules,kind:String)->RiftRunState:
	var s:RiftRunState=Fixture.create(rules,1)
	s.data.sun=100000
	for room:int in range(1,9):
		s.data.room=room
		s.refresh_route()
		for id:String in s.data.route:
			if rules.kind_of(id)==kind and RiftRunFlow.select_room(s,id):
				return s
	return null

func _run()->void:
	var rules:RiftRunRules=load("res://resources/rift/run_v1.tres")
	_shop(rules)
	_forge(rules)
	_migrate(rules)
	_event(rules)
	print("PERSIST RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))

func _shop(rules:RiftRunRules)->void:
	var s:RiftRunState=_open(rules,"shop")
	if not check(s!=null,"actual shop opens"):
		return
	var raw:Dictionary=s.to_dict()
	var row:Dictionary=RiftShopStock.item(s,0)
	var book:Dictionary=RiftShopStock.item(s,4)
	# Changing live draw weights cannot invalidate or change frozen shelf.
	var profile:RiftProgressionProfile=s.progression_profile("shop")
	var old:Array[int]=profile.loot.rarity_weights.duplicate()
	profile.loot.rarity_weights=[0,0,0,1]
	var copy:RiftRunState=_copy(s)
	profile.loot.rarity_weights=old
	check(copy!=null and RiftShopStock.item(copy,0)==row and RiftShopStock.item(copy,4)==book,"frozen shelf unchanged after pool weights change")
	var malformed:Dictionary=raw.duplicate(true)
	malformed.commerce.stock["0"].offers[0].price=1
	check(RiftRunState.decode(rules,malformed)==null,"reject invalid frozen price")
	var missing:Dictionary=raw.duplicate(true)
	missing.commerce.erase("stock")
	check(RiftRunState.decode(rules,missing)==null,"current schema cannot redraw missing shelf")
	missing.commerce.book_context={"0":15}
	var legacy:RiftRunState=RiftRunState.decode(rules,JSON.parse_string(JSON.stringify(missing)),2)
	if check(legacy!=null,"legacy v2 shelf reconstructs from archived draw contract"):
		var expected:Dictionary=RiftShopStock.draw(legacy,str(row.slot_kind),0,0,"",Archive.BEFORE_MAGAZINES,15)
		var reconstructed:Dictionary=RiftShopStock.item(legacy,0)
		reconstructed.erase("sold")
		check(reconstructed==expected and AdventureState.is_json_value(legacy.to_dict()) and _copy(legacy)!=null,"old stock exact archived draw and v4 roundtrip")
		check(RiftRunFlow.room_action(legacy,"buy",{"slot":0,"quantity":2}) and RiftRunFlow.room_action(legacy,"refresh",{}) and _copy(legacy)!=null,"legacy purchase and new generation commit")
		check(RiftShopStock.item(legacy,0).sold and RiftShopStock.item(legacy,0).record==expected.record,"sold item retains its original generation")

func _forge(rules:RiftRunRules)->void:
	var s:RiftRunState=_open(rules,"blacksmith")
	if not check(s!=null,"actual forge opens"):
		return
	var uid:String=s.build.base_ids()[0]
	var before:Dictionary={"id":"classic_haste","quality":1}
	s.build.inventory.replace_affixes(uid,[before])
	if not check(RiftRunFlow.room_action(s,"reroll",{"target":uid,"affix":0}),"paid reroll generated"):
		return
	var after:Dictionary=s.data.commerce.pending.after.duplicate(true)
	var amount:int=int(s.data.sun)
	var books:RiftBookLootProfile=s.progression_profile("blacksmith").books
	var old:Dictionary=books.definition_weights.duplicate(true)
	books.definition_weights[after.id]=0
	var saved:RiftRunState=_copy(s)
	books.definition_weights=old
	if not check(saved!=null and saved.data.commerce.pending.after==after,"paid choice survives content weight change"):
		return
	check(RiftRunFlow.room_action(saved,"accept_reroll",{}) and saved.build.inventory.card(uid).affixes[0]==after and saved.data.sun==amount and _copy(saved)!=null,"exact paid candidate accepted once")
	var tampered:Dictionary=s.to_dict()
	tampered.commerce.pending.after=before
	check(RiftRunState.decode(rules,tampered)==null,"changed paid choice rejected")
	tampered=s.to_dict()
	tampered.commerce.pending.erase("draw")
	check(RiftRunState.decode(rules,tampered)==null,"missing current draw ticket rejected")
	tampered=s.to_dict()
	tampered.commerce.pending.draw.format=99
	check(RiftRunState.decode(rules,tampered)==null,"unknown draw format rejected")

func _migrate(rules:RiftRunRules)->void:
	var s:RiftRunState=Fixture.create(rules,3)
	var uid:String=s.build.base_ids()[0]
	var full:Dictionary={"id":"magazine_full","quality":0}
	var haste:Dictionary={"id":"classic_haste","quality":2}
	var mix:Dictionary={"id":"magazine_mix","quality":0}
	check(RiftEventMirrors.create(s.build,uid,2),"mirror group fixture")
	var members:Array[String]=RiftEventMirrors.members(s.build.inventory,uid)
	var raw:Dictionary=s.to_dict()
	var compound:Dictionary={"id":RiftEventComposite.identity([full,haste,mix]),"quality":0}
	for other:String in members:
		raw.build.inventory.cards[other].affixes=[compound]
	var original:int=raw.books.size()
	var checkpoint:Dictionary={}
	RiftRunStorage.put(checkpoint,rules,{"schema_version":3,"active_run":JSON.parse_string(JSON.stringify(raw))})
	var read:RiftCheckpointRead=RiftCheckpointLifecycle.inspect(checkpoint,rules)
	if not check(read.kind==K.REPAIRABLE and read.repair!=null,"legacy conflict recoverable"):
		return
	var b:RiftBuildState=read.repair.build
	var valid:bool=RiftEventMirrors.valid(b.inventory)
	for other:String in members:
		valid=valid and b.inventory.card(other).affixes==[full]
	check(valid and read.repair.data.books.size()==original+2 and read.repair.data.books.count(haste)==raw.books.count(haste)+1 and read.repair.data.books.count(mix)==raw.books.count(mix)+1,"compound decomposed once per shared root, full retained")
	var fixed:Dictionary=RiftCheckpointLifecycle.prepare(checkpoint,rules,read,false)
	check(not fixed.is_empty() and RiftCheckpointLifecycle.inspect(fixed,rules).kind==K.ACTIVE,"migration publishes strict v4 and retains archive")
	raw.build.inventory.cards[uid].affixes=[{"id":"not_a_real_book","quality":0}]
	RiftRunStorage.put(checkpoint,rules,{"schema_version":3,"active_run":raw})
	check(RiftCheckpointLifecycle.inspect(checkpoint,rules).kind==K.UNREADABLE,"unknown legacy book is not speculatively repaired")

func _event(rules:RiftRunRules)->void:
	var s:RiftRunState=Fixture.create(rules,7)
	# Actual room state machine, not only the draw helper.
	var library:RiftRunState=Fixture.create(rules,7)
	if check(Fixture.enter(library,"library"),"actual library event entered"):
		var granted: int=library.data.books.size()
		if check(RiftRunFlow.room_action(library,"rescue",{}) and library.data.event.stage=="followup","real revealed book followup"):
			var revealed: Array=library.data.event.pending.items.duplicate(true)
			var saved: RiftRunState=_copy(library)
			if check(saved!=null and saved.data.event.pending.items==revealed,"real followup checkpoint roundtrip"):
				check(RiftRunFlow.room_action(saved,"pick_book",{"index":0}) and _copy(saved)!=null and saved.data.books.size()==granted+1,"real selection grants one frozen book")
	var scope:String="test:event-book-batch"
	var batch:Dictionary=Batch.generate(s,scope,4,{})
	if not check(not batch.is_empty(),"event batch generated"):
		return
	var old:Array=JSON.parse_string(JSON.stringify(batch.draws))
	check(Batch.restore(s,scope,batch.items,{},old,4)!=null and old.size()==1,"natural event batch shares frozen table")
	var changed:Array=batch.items.duplicate(true)
	changed[0]={"id":"not_a_book","quality":0}
	check(Batch.restore(s,scope,changed,{},old,4)==null,"event candidate alteration rejected")
	var legacy:Dictionary=Batch.generate(s,scope,4,{},Archive.BEFORE_MAGAZINES)
	check(not legacy.is_empty() and Batch.restore(s,scope,legacy.items,{},null,2)!=null,"legacy revealed book batch uses archived pool")
	var donor:Dictionary={"id":"classic_haste","quality":1}
	var exchange:Dictionary=Batch.generate(s,scope,3,donor)
	check(not exchange.is_empty() and exchange.draws.size()==3 and Batch.restore(s,scope,exchange.items,donor,exchange.draws,4)!=null,"exchange freezes no-replacement tables")
