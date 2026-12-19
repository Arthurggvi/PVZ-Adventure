## 隔离的真实 Run 夹具；不读写玩家存档。
extends RefCounted

static func card(build: RiftBuildState,kind: String,id: String,books: Array=[],slots: int=0) -> String:
	var table: Dictionary=build.catalog.bases if kind=="base" else build.catalog.projectiles
	var records: Array[Dictionary]=[]
	for book: String in books:
		records.append({"id":book,"quality":0})
	var entry: Dictionary={"kind":kind,"definition":id,"stars":0,"affix_limit":5,"affixes":records,"score":RiftRarity.instance_score(table[id],slots,5)}
	if kind=="base":
		entry["slot_count"]=slots
		entry["fire_strategy"]="serial"
	var uid: String=build.inventory.grant_frozen(entry)
	if kind=="base":
		build.initialize_slots(uid)
	return uid

static func create(rules: RiftRunRules,seed_value: int=7) -> RiftRunState:
	var state: RiftRunState=RiftRunState.create(rules,SaveProfileIdentity.create_uid(),seed_value)
	if state==null:
		return null
	while state.is_starter_draft():
		if not RiftRunFlow.choose_starter(state,RiftStartProfile.offer_id(state.data.starter_offers[0])):
			return null
	state.build=RiftBuildState.new(rules.build_catalog,false,seed_value)
	state.build.capacity_limit=80
	var a: String=card(state.build,"base","pea",[],4)
	var b: String=card(state.build,"base","lob_probe",[],3)
	var p: String=card(state.build,"projectile","pea",["freeze_hit"])
	var q: String=card(state.build,"projectile","fire_pea")
	var r: String=card(state.build,"projectile","ice_pea")
	card(state.build,"projectile","pea")
	state.build.try_equip(a,0,p)
	state.build.try_equip(a,1,q)
	state.build.try_equip(b,0,r)
	state.data.sun=1000
	state.data.lives=2
	state.data.losses=1
	var books: Array=[]
	for id: String in rules.build_catalog.affix_catalog.player_book_ids():
		var candidate: Array=books.duplicate()
		candidate.append({"id":id,"quality":0})
		if not RiftEventComposite.compose(rules.build_catalog.affix_catalog,candidate).is_empty():
			books=candidate
		if books.size()==5:
			break
	state.data.books=books
	return state

static func enter(state: RiftRunState,id: String,fixed: bool=false) -> bool:
	var pool: Array=state.rules.events.eligible_ids(state)
	if not id in pool:
		return false
	for seed_value: int in ([int(state.data.seed)] if fixed else range(1,5000)):
		state.data.seed=seed_value
		state.build.inventory.strategy_seed=seed_value
		state.data.phase=RiftRunState.ROUTE
		state.data.selected=""
		state.refresh_route()
		var room: String=""
		for value: String in state.data.route:
			if state.rules.kind_of(value)=="event":
				room=value
				break
		if room.is_empty():
			continue
		state.data.phase=RiftRunState.ROOM
		state.data.selected=room
		if state.rules.events.draw(state,pool)==id:
			state.data.phase=RiftRunState.ROUTE
			state.data.selected=""
			return RiftRunFlow.select_room(state,room)
	return false

static func arguments(state: RiftRunState,kind: String,args: Dictionary={},depth: int=0) -> Dictionary:
	if not RiftEventSelection.supports(kind):
		return {}
	var fields: Array=RiftEventSelection.FIELDS[kind]
	if depth==fields.size():
		return args
	var key: String=fields[depth]
	for value: Variant in RiftEventSelection.values(state,kind,key,args):
		var next: Dictionary=args.duplicate()
		next[key]=value
		var answer: Dictionary=arguments(state,kind,next,depth+1)
		if answer.size()==fields.size():
			return answer
	return {}

static func roundtrip(state: RiftRunState) -> bool:
	return RiftRunState.decode(state.rules,JSON.parse_string(JSON.stringify(state.to_dict())))!=null
