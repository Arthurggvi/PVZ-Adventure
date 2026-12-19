## 发行版抽取契约与后期商店真实事务；阻止正式资源改动后忘记登记新的随机版本。
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
const Archive=preload("res://scripts/rift/run/rift_draw_archive.gd")
var passed:int=0
var failed:int=0

func _ready()->void:
	_run.call_deferred()

func check(ok:bool,label:String)->bool:
	if ok: passed+=1
	else: failed+=1
	print("DRAW CONTRACT ","PASS " if ok else "FAIL ",label)
	return ok

func _copy(state:RiftRunState)->RiftRunState:
	return RiftRunState.decode(state.rules,JSON.parse_string(JSON.stringify(state.to_dict())))

func _run()->void:
	var rules:RiftRunRules=load("res://resources/rift/run_v1.tres")
	_manifest(rules)
	_late_shop(rules)
	_forge_format(rules)
	print("DRAW_CONTRACT_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))

func _loot(profile:RiftLootProfile)->Dictionary:
	return {"rarity":profile.rarity_weights,"kind":profile.kind_weights,"slots":profile.slot_weights,"affix":profile.affix_weights,"strategy":profile.strategy_weights,"definitions":profile.definition_weights}

func _books(profile:RiftBookLootProfile)->Dictionary:
	return {"rarity":profile.rarity_weights,"quality":profile.quality_weights,"definitions":profile.definition_weights} if profile!=null else {}

func _manifest(rules:RiftRunRules)->void:
	var s:RiftRunState=Fixture.create(rules,11)
	var frozen:RiftBuildCatalog=Archive.catalog(s,Archive.CURRENT,true)
	if not check(frozen!=null,"current draw archive exists"):
		return
	var live:RiftBuildCatalog=rules.build_catalog
	check(frozen.bases==live.bases and frozen.projectiles==live.projectiles and frozen.affix_catalog.definitions==live.affix_catalog.definitions,"current draw catalogue equals live definitions")
	check(Archive.slot_points(Archive.CURRENT)==RiftRarity.SLOT_POINTS,"current draw slot scores match")
	var prices:bool=true
	for tier:int in 4:
		for kind:String in ["card","book"]:
			prices=prices and Archive.price(Archive.CURRENT,kind,tier)==rules.economy.item_price(kind,tier)
	check(prices,"current price archive matches release prices")
	var equal:bool=true
	var count:int=0
	for floor:int in [1,2,3,4,6,7,9,10,12,13,16,30]:
		s.data.floor=floor
		for room:int in range(1,11):
			s.data.room=room
			for level:int in [0,1,10,100]:
				s.data.level=level
				for channel:String in ["shop","blacksmith","event"]:
					var actual:RiftProgressionProfile=s.progression_profile(channel)
					var archived:RiftProgressionProfile=Archive.profile(s,channel,Archive.CURRENT,true)
					equal=equal and _loot(actual.loot_for(live))==_loot(archived.loot_for(frozen)) and _books(actual.books)==_books(archived.books)
					count+=1
	check(equal,"all %d sampled release progression draw profiles match archive"%count)

func _late_shop(rules:RiftRunRules)->void:
	var s:RiftRunState=Fixture.create(rules,11)
	s.data.sun=100000
	for f:int in [1,2,3]:
		s.data.room=RiftRunRules.ROOMS_PER_FLOOR
		s.data.route=[]
		RiftCycleFlow.end_floor(s)
		if s.data.phase==RiftRunState.FLOOR:
			RiftCycleFlow.choose_trial(s,str(s.data.trial_offers[0]))
	if s.data.phase!=RiftRunState.BOSS:
		check(false,"late shop fixture reached boss")
		return
	s.data.wins=1
	s.data.boss_wins=1
	s.data.cleared=1
	RiftCycleFlow.after_boss(s)
	RiftCycleFlow.choose_trial(s,str(s.data.trial_offers[0]))
	RiftCycleFlow.choose_trial(s,str(s.data.trial_offers[1]))
	RiftCycleFlow.choose_theme(s,str(s.data.theme_offers[0]))
	if not check(s.data.floor==4 and _copy(s)!=null,"fourth-floor route valid"):
		return
	s.data.room=3
	s.refresh_route()
	var room:String=""
	for id:String in s.data.route:
		if rules.kind_of(id)=="shop":
			room=id
			break
	if not check(not room.is_empty() and RiftRunFlow.select_room(s,room),"late shop opens"):
		return
	var target:String=s.build.base_ids()[0]
	if not check(RiftRunFlow.room_action(s,"order",{"slot":0,"target":target}),"paid order"):
		return
	var ordered:Dictionary=RiftShopStock.item(s,0)
	var saved:RiftRunState=_copy(s)
	if not check(saved!=null and RiftShopStock.item(saved,0)==ordered and ordered.record.definition==s.build.inventory.card(target).definition,"ordered generation proof survives JSON"):
		return
	var raw:Dictionary=saved.to_dict()
	raw.commerce.order.version=999
	check(RiftRunState.decode(rules,raw)==null,"unregistered order version rejected")
	raw=saved.to_dict()
	raw.commerce.stock["0"].erase("version")
	raw.commerce.stock["0"].format=1
	raw.commerce.order.erase("version")
	var upgraded:RiftRunState=RiftRunState.decode(rules,raw)
	check(upgraded!=null and RiftShopStock.item(upgraded,0)==ordered,"format1 shelf and order verified and upgraded")
	if not check(RiftRunFlow.room_action(saved,"buy",{"slot":0,"quantity":2}) and RiftRunFlow.room_action(saved,"refresh",{}),"ordered purchase and refresh"):
		return
	var reopened:RiftRunState=_copy(saved)
	check(reopened!=null and RiftShopStock.item(reopened,0).sold and RiftShopStock.item(reopened,0).record==ordered.record,"sold order retains original generation after refresh")

func _forge_format(rules:RiftRunRules)->void:
	var s:RiftRunState=Fixture.create(rules,13)
	s.data.sun=100000
	s.data.room=7
	s.refresh_route()
	for id:String in s.data.route:
		if rules.kind_of(id)=="blacksmith":
			RiftRunFlow.select_room(s,id)
			break
	var uid:String=s.build.base_ids()[0]
	if not check(s.data.get("commerce",{}).get("kind","")=="blacksmith" and s.build.inventory.replace_affixes(uid,[{"id":"classic_haste","quality":1}]) and RiftRunFlow.room_action(s,"reroll",{"target":uid,"affix":0}),"old-format paid proof fixture"):
		return
	var raw:Dictionary=s.to_dict()
	raw.commerce.pending.draw=raw.commerce.pending.draw.ticket
	var read:RiftRunState=RiftRunState.decode(rules,JSON.parse_string(JSON.stringify(raw)))
	check(read!=null and read.data.commerce.pending.after==s.data.commerce.pending.after and read.data.commerce.pending.draw.format==3 and read.data.commerce.pending.draw.source_index==0,"exact old table upgrades to provenance format")
	raw=s.to_dict()
	raw.commerce.pending.draw.erase("source_index")
	raw.commerce.pending.draw.format=2
	read=RiftRunState.decode(rules,JSON.parse_string(JSON.stringify(raw)))
	check(read!=null and read.data.commerce.pending.draw.format==3 and read.data.commerce.pending.draw.source_index==0,"format2 provenance upgrades without changing draw")
