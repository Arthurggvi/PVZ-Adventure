## Build event scenarios from legal event transactions and test-only stock.
extends RefCounted
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")

static func create(rules: RiftRunRules,id: String) -> RiftRunState:
	for room: int in [7,9,5,3,1]:
		var state: RiftRunState=Fixture.create(rules)
		state.data.room=room
		state.refresh_route()
		if not Fixture.enter(state,id):
			continue
		var choice: Dictionary=state.rules.events.events[id].choices[0]
		if id=="clockdoor":
			for candidate: Dictionary in state.rules.events.events[id].choices:
				if RiftEventPuzzle.correct(state,candidate.id):
					choice=candidate
					break
		var args: Dictionary=Fixture.arguments(state,str(choice.target))
		if not RiftRunFlow.room_action(state,choice.id,args):
			continue
		while state.data.event.stage=="followup":
			var p: Dictionary=state.data.event.pending
			var valid: bool=false
			if p.kind=="compound":
				var options: Array[int]=RiftEventComposite.options(state)
				valid=not options.is_empty() and RiftRunFlow.room_action(state,"compound_pick",{"index":options[0]})
			elif p.kind=="socket_marks":
				var options: Array[String]=RiftEventSocketMarks.options(state.build)
				valid=not options.is_empty() and RiftRunFlow.room_action(state,"pick_socket",{"socket":options[0]})
			if not valid:
				break
		if state.data.event.stage!="result":
			continue
		if id=="vending" and not state.build.inventory.card("P1").get("event_mods",{}).has("chaos"):
			continue
		if not RiftRunFlow.room_action(state,"continue",{}) or not Fixture.roundtrip(state):
			continue
		return state
	return null

static func select_combat(state: RiftRunState) -> bool:
	while state.data.phase==RiftRunState.LEVEL:
		if not RiftRunFlow.choose_level(state,state.data.level_offers[0]):
			return false
	if state.data.phase!=RiftRunState.ROUTE:
		return false
	for id: String in state.data.route:
		if state.rules.kind_of(id)=="combat":
			return RiftRunFlow.select_room(state,id)
	for id: String in state.data.route:
		if RiftRunRules.is_combat(state.rules.kind_of(id)):
			return RiftRunFlow.select_room(state,id)
	if RiftEventJourney.FORWARD in state.data.route and RiftRunFlow.select_room(state,RiftEventJourney.FORWARD):
		return select_combat(state)
	return false

static func reinforce(state: RiftRunState,id: String) -> void:
	state.build.capacity_limit=100
	# Keep tested plants alive without manufacturing damage or altering enemies.
	for uid: String in state.build.base_ids():
		if int(state.build.inventory.card(uid).slot_count)>0 and state.build.needs_ammo(uid):
			var ammo: String=Fixture.card(state.build,"projectile","melon")
			state.build.try_equip(uid,0,ammo)
		state.build.inventory.set_stars(uid,2)
	if id=="pages":
		for index: int in state.data.books.size():
			var book: Dictionary=state.data.books[index]
			if not str(book.id).begins_with(RiftEventComposite.PREFIX):
				continue
			for uid: String in state.build.base_ids()+state.build.projectile_ids():
				var records: Array=state.build.inventory.card(uid).affixes
				records.append(book)
				if state.build.inventory.replace_affixes(uid,records):
					state.data.books.remove_at(index)
					print("EQUIPPED_COMPOUND ",uid," ",book.id)
					break
			break
	if id=="vending":
		var demo: String=Fixture.card(state.build,"base","gatling",[],1)
		state.build.try_equip(demo,0,"P1")
	for lane: int in 5:
		var base: String=Fixture.card(state.build,"base","gatling",[],1)
		var ammo: String=Fixture.card(state.build,"projectile","melon",["slot_position","haunt"])
		state.build.try_equip(base,0,ammo)
		state.build.inventory.set_stars(base,2)

static func deploy(rt: RiftBattleRuntime,strong: bool) -> bool:
	var game: MainGameManager=rt._game
	var lanes: Array[int]=[]
	for entry: Dictionary in rt._encounter.enemies:
		if int(entry.lane) not in lanes:
			lanes.append(int(entry.lane))
	for lane: int in game.board.extent.x:
		if lane not in lanes:
			lanes.append(lane)
	var uids: Array[String]=rt._build.base_ids()
	if not strong:
		return rt._port.deploy(uids[0],game.board.cell_at(Vector2i(lanes[-1],0)))
	# Let the chaos projectile actually fire its four-shot gatling cycle.
	var chaos_base: String=""
	for uid: String in uids:
		for ammo: String in rt._build.sockets(uid):
			if not ammo.is_empty() and rt._build.inventory.card(ammo).get("event_mods",{}).has("chaos"):
				chaos_base=uid
	if not chaos_base.is_empty():
		if not rt._port.deploy(chaos_base,game.board.cell_at(Vector2i(lanes[0],4))):
			return false
		var used: Dictionary={chaos_base:true}
		for lane: int in lanes:
			if lane==lanes[0]:
				continue
			for uid: String in uids:
				if not used.has(uid) and rt._build.inventory.card(uid).definition=="gatling":
					if not rt._port.deploy(uid,game.board.cell_at(Vector2i(lane,1))):
						return false
					used[uid]=true
					break
		return true
	var special: int=0
	var backup: int=0
	var success: bool=true
	for uid: String in uids:
		if rt._build.needs_ammo(uid):
			continue
		var card: Dictionary=rt._build.inventory.card(uid)
		var row: int=0
		var col: int=0
		if card.definition!="gatling":
			row=lanes[special%lanes.size()]
			col=4-floori(float(special)/lanes.size())
			special+=1
		else:
			row=lanes[backup%lanes.size()]
			col=1+floori(float(backup)/lanes.size())
			backup+=1
		if not rt._port.deploy(uid,game.board.cell_at(Vector2i(row,col))):
			success=false
	return success
