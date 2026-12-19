## V4 commerce audit: use full Run JSON and real room actions; no production profile.
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
const Archive=preload("res://scripts/rift/run/rift_draw_archive.gd")
const Forge=preload("res://scripts/rift/run/rift_forge_draw.gd")
const K=RiftCheckpointRead.Kind
var passed:int=0
var failed:int=0
func _ready()->void:
	_run.call_deferred()
func check(ok:bool,label:String,detail:Variant="")->void:
	if ok: passed+=1
	else: failed+=1
	print("V4 AUDIT ","PASS " if ok else "FAIL ",label," :: ",detail)
func _copy(s:RiftRunState)->RiftRunState:
	return RiftRunState.decode(s.rules,JSON.parse_string(JSON.stringify(s.to_dict())))
func _open(rules:RiftRunRules,kind:String,seed:int,floor:int=1)->RiftRunState:
	var s:RiftRunState=Fixture.create(rules,seed)
	s.data.sun=100000
	s.data.floor=floor
	for f:int in range(1,floor):
		var offers:Array=rules.cycle.trial_offers(seed,f,"regular",s.data.trials,str(s.data.theme))
		s.data.trials.append({"id":offers[0],"floor":f,"context":"regular"})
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
	_legacy_forge(rules)
	_legacy_shift(rules)
	_draw_integrity(rules)
	_event_integrity(rules)
	print("V4 AUDIT RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))
func _shop(rules:RiftRunRules)->void:
	var s:RiftRunState=_open(rules,"shop",7)
	if s==null:
		check(false,"shop fixture")
		return
	var offer:Dictionary=RiftShopStock.item(s,0)
	var old:Array[int]=rules.economy.card_prices.duplicate()
	var changed:Array[int]=old.duplicate()
	for i:int in 4:
		changed[i]+=25
	rules.economy.card_prices=changed
	var loaded:RiftRunState=_copy(s)
	var stable:bool=loaded!=null and RiftShopStock.item(loaded,0)==offer
	var purchased:bool=false
	if stable:
		var sun:int=int(loaded.data.sun)
		purchased=RiftRunFlow.room_action(loaded,"buy",{"slot":0,"quantity":1}) and int(loaded.data.sun)==sun-int(offer.price)
	rules.economy.card_prices=old
	check(stable and purchased,"frozen shelf survives live price change and buys at quoted price",{"price":offer.price,"loaded":loaded!=null})
	var raw:Dictionary=s.to_dict()
	var forged:Dictionary=raw.commerce.stock["0"].offers[0].record
	forced_star(forged)
	check(RiftRunState.decode(rules,raw)==null,"natural shop cannot offer pre-upgraded star card",forged.stars)
	raw=s.to_dict()
	var slot:Dictionary=raw.commerce.stock["0"].offers[2]
	var record:Dictionary={"kind":"projectile","definition":"cob_cannon","stars":0,"affix_limit":5,"score":100,"affixes":[],"progress":{}}
	slot.record=record
	slot.price=rules.economy.item_price("card",3)
	check(RiftRunState.decode(rules,raw)==null,"floor one locked cannon cannot be substituted into frozen shelf")
func forced_star(record:Dictionary)->void:
	record.stars=5

func _legacy_forge(rules:RiftRunRules)->void:
	var full:Dictionary={"id":"magazine_full","quality":0}
	var mix:Dictionary={"id":"magazine_mix","quality":0}
	var haste:Dictionary={"id":"classic_haste","quality":2}
	var found:bool=false
	for seed:int in range(1,61):
		var s:RiftRunState=_open(rules,"blacksmith",seed,3)
		if s==null: continue
		var uid:String=s.build.base_ids()[0]
		var raw:Dictionary=s.to_dict()
		raw.build.inventory.cards[uid].affixes=[full,mix,haste]
		var historical:=RiftRunState.new()
		historical.rules=rules
		historical.data=raw
		historical.build=RiftBuildCodec.decode(rules.build_catalog,raw.build,2)
		if historical.build==null: continue
		var draw:Dictionary=Forge.freeze(historical,uid,1,Archive.BEFORE_CAPABILITY_AUDIT)
		var after:Dictionary=Forge.replay(historical,uid,1,0,draw)
		if after.is_empty() or not RiftForgePlan.legal_records(s,s.build.inventory.card(uid),[full,after],uid):
			continue
		# The post-migration pool must actually differ; test the previously legal paid candidate.
		if not s.build.inventory.replace_affixes(uid,[full,mix]): continue
		var changed:Dictionary=Forge.replay(s,uid,1,0,Forge.freeze(s,uid,1,Archive.BEFORE_CAPABILITY_AUDIT))
		if after==changed: continue
		var price:int=rules.commerce.reroll_price(RiftCommerceInventory.book_tier(s,mix),0)
		raw.sun-=price
		raw.commerce.used=1
		raw.commerce.rerolls=1
		raw.commerce.pending={"target":uid,"index":1,"before":mix,"after":after}
		var cp:Dictionary={}
		RiftRunStorage.put(cp,rules,{"schema_version":3,"active_run":JSON.parse_string(JSON.stringify(raw))})
		var read:RiftCheckpointRead=RiftCheckpointLifecycle.inspect(cp,rules)
		var ok:bool=read.kind==K.REPAIRABLE and read.repair!=null and read.repair.data.commerce.pending.get("after",{})==after
		check(ok,"legacy valid paid reroll retained when unrelated conflicting affix removed",{"seed":seed,"old":after,"redrawn":changed,"kind":read.kind,"reason":read.reason})
		var fixed:Dictionary=RiftCheckpointLifecycle.prepare(cp,rules,read,false) if ok else {}
		var restored:RiftRunState=RiftCheckpointRead.decode(rules,RiftRunStorage.envelope(fixed,rules)) if not fixed.is_empty() else null
		var balance:int=int(raw.sun)
		var accepted:bool=restored!=null and RiftRunFlow.room_action(restored,"accept_reroll",{})
		var final:Variant=_copy(restored) if accepted else null
		check(accepted and restored.build.inventory.card(uid).affixes==[full,after] and restored.data.sun==balance and final!=null,"migrated old paid choice cold-decodes and accepts without another charge",{"prepared":not fixed.is_empty(),"restored":restored!=null,"accepted":accepted,"final":final!=null,"records":restored.build.inventory.card(uid).affixes if restored!=null else [],"sun":restored.data.sun if restored!=null else -1,"expected_sun":balance})
		found=true
		break
	check(found,"legacy altered eligibility fixture found")
func _draw_integrity(rules:RiftRunRules)->void:
	var s:RiftRunState=_open(rules,"blacksmith",1,3)
	if s==null:
		check(false,"forge fixture")
		return
	var uid:String=s.build.base_ids()[0]
	var before:Dictionary={"id":"classic_haste","quality":3}
	if not s.build.inventory.replace_affixes(uid,[before]) or not RiftRunFlow.room_action(s,"reroll",{"target":uid,"affix":0}):
		check(false,"paid fixture")
		return
	var raw:Dictionary=s.to_dict()
	var pending:Dictionary=raw.commerce.pending
	var actual:Dictionary=pending.after
	var altered:Dictionary={"id":"magazine_speed","quality":0}
	if actual==altered:
		altered={"id":"magazine_mix","quality":0}
	var tier:int=RiftCommerceInventory.book_tier(s,altered)
	var weights:Array[int]=[0,0,0,0]
	weights[tier]=1
	var buckets:Array=[[],[],[],[]]
	buckets[tier]=[{"id":altered.id,"weight":1,"qualities":[{"quality":0,"weight":1}]}]
	pending.after=altered
	pending.draw={"format":1,"weights":weights,"buckets":buckets}
	check(RiftRunState.decode(rules,raw)==null,"paid candidate and forged singleton ticket rejected",{"actual":actual,"altered":altered})

func _event_integrity(rules:RiftRunRules)->void:
	var state:RiftRunState=Fixture.create(rules,7)
	if not Fixture.enter(state,"library") or not RiftRunFlow.room_action(state,"rescue",{}):
		check(false,"library fixture")
		return
	var raw:Dictionary=state.to_dict()
	var pending:Dictionary=raw.event.pending
	var book:Dictionary={"id":"magazine_max","quality":0}
	var tier:int=RiftCommerceInventory.book_tier(state,book)
	var weights:Array[int]=[0,0,0,0]
	weights[tier]=1
	var buckets:Array=[[],[],[],[]]
	buckets[tier]=[{"id":book.id,"weight":1,"qualities":[{"quality":0,"weight":1}]}]
	for i:int in pending.items.size():
		pending.items[i]=book.duplicate(true)
	pending.draws=[{"format":1,"weights":weights,"buckets":buckets}]
	check(RiftRunState.decode(rules,raw)==null,"event reveal and forged singleton table rejected")

## 旧附魔顺序改变不应取消仍可安装的已付洗炼；原随机索引与新安装索引必须分离。
func _legacy_shift(rules:RiftRunRules)->void:
	var full:Dictionary={"id":"magazine_full","quality":0}
	var haste:Dictionary={"id":"classic_haste","quality":2}
	var before:Dictionary={"id":"magazine_mix","quality":0}
	for seed:int in range(1,101):
		var s:RiftRunState=_open(rules,"blacksmith",seed,3)
		if s==null: continue
		var uid:String=s.build.base_ids()[0]
		var raw:Dictionary=s.to_dict()
		raw.build.inventory.cards[uid].affixes=[full,haste,before]
		var historical:=RiftRunState.new()
		historical.rules=rules
		historical.data=raw
		historical.build=RiftBuildCodec.decode(rules.build_catalog,raw.build,2)
		if historical.build==null: continue
		var after:Dictionary=Forge.replay(historical,uid,2,0,Forge.freeze(historical,uid,2,Archive.BEFORE_CAPABILITY_AUDIT))
		if after.is_empty() or not RiftForgePlan.legal_records(s,s.build.inventory.card(uid),[full,after],uid): continue
		raw.sun-=rules.commerce.reroll_price(RiftCommerceInventory.book_tier(s,before),0)
		raw.commerce.used=1
		raw.commerce.rerolls=1
		raw.commerce.pending={"target":uid,"index":2,"before":before,"after":after}
		var cp:Dictionary={}
		RiftRunStorage.put(cp,rules,{"schema_version":3,"active_run":JSON.parse_string(JSON.stringify(raw))})
		var read:RiftCheckpointRead=RiftCheckpointLifecycle.inspect(cp,rules)
		var fixed:Dictionary=RiftCheckpointLifecycle.prepare(cp,rules,read,false) if read.kind==K.REPAIRABLE else {}
		var state:RiftRunState=RiftCheckpointRead.decode(rules,RiftRunStorage.envelope(fixed,rules)) if not fixed.is_empty() else null
		var pending:Dictionary=state.data.commerce.pending if state!=null else {}
		var correct:bool=state!=null and pending.get("index")==1 and pending.get("after")==after and state.data.sun==raw.sun and state.data.commerce.used==1 and state.data.commerce.rerolls==1
		check(correct,"legacy paid target shift preserves candidate and payment",{"seed":seed,"pending":pending.get("after"),"index":pending.get("index"),"balance":state.data.sun if state!=null else -1,"expected":raw.sun,"reason":read.reason})
		if correct:
			var forged:Dictionary=state.to_dict()
			forged.commerce.pending.draw.source_index=1
			check(RiftRunState.decode(rules,forged)==null,"shifted receipt rejects substituted original draw index")
			check(pending.draw.source_index==2 and pending.draw.format==3,"shifted receipt preserves original draw index")
			check(RiftRunFlow.room_action(state,"accept_reroll",{}) and state.build.inventory.card(uid).affixes==[full,after] and state.data.sun==raw.sun and _copy(state)!=null,"shifted paid target accepts exactly once")
		return
	check(false,"legacy target shift fixture")
