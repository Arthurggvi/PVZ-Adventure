## Higher-floor fixtures with legal seeded trial/theme history.
## Prior history is test setup, never counted as played combat.
extends RefCounted
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")

static func at_floor(rules: RiftRunRules,seed_value: int,floor_number: int) -> RiftRunState:
	var state: RiftRunState=Fixture.create(rules,seed_value)
	if state==null:
		return null
	while int(state.data.floor)<floor_number:
		state.data.room=RiftRunRules.ROOMS_PER_FLOOR
		state.data.route=[]
		RiftCycleFlow.end_floor(state)
		if state.data.phase==RiftRunState.BOSS:
			# Only establish the prior historical checkpoint; the current
			# encounter uses the native battle pipeline in the runner.
			state.data.boss_wins+=1
			state.data.wins+=1
			state.data.cleared+=1
			RiftCycleFlow.after_boss(state)
		while state.data.phase==RiftRunState.FLOOR:
			var selected: String=""
			for id: String in state.data.trial_offers:
				if id in state.data.trial_picks:
					continue
				selected=id
				var d: Dictionary=rules.cycle.trial_definition(id,int(state.data.floor))
				if not d.has("grant") and not d.has("death_damage"):
					break
			if selected.is_empty() or not RiftCycleFlow.choose_trial(state,selected):
				return null
		if state.data.phase==RiftRunState.THEME:
			var theme: String=state.data.theme_offers[0]
			for candidate: String in ["camp","grave","snow","ocean","airship"]:
				if candidate in state.data.theme_offers:
					theme=candidate
					break
			if not RiftCycleFlow.choose_theme(state,theme):
				return null
	return state if Fixture.roundtrip(state) else null

static func combat(rules: RiftRunRules,floor_number: int,boss: bool=false) -> RiftRunState:
	for seed_value: int in range(7,120):
		var state: RiftRunState=at_floor(rules,seed_value,floor_number)
		if state==null:
			continue
		if boss:
			state.data.room=10
			state.data.route=[]
			RiftCycleFlow.end_floor(state)
			if state.data.phase==RiftRunState.BOSS and Fixture.roundtrip(state):
				return state
			continue
		state.data.room=8
		state.refresh_route()
		for room: String in state.data.route:
			if state.rules.kind_of(room)=="elite" and RiftRunFlow.select_room(state,room):
				if Fixture.roundtrip(state):
					return state
				break
	return null

## Fixed legal mixed builds. Every card passes the real instance validator.
static func arm(state: RiftRunState) -> bool:
	var build: RiftBuildState=state.build
	build.capacity_limit=320
	var catalog: RiftAffixCatalog=build.catalog.affix_catalog
	var composite: String=RiftEventComposite.identity([{"id":"classic_twin","quality":0},{"id":"slot_position","quality":0},{"id":"slot_trigger","quality":0}])
	if not catalog.valid_book({"id":composite,"quality":0}):
		return false
	# Real event-mod payloads plus marks, mixed trajectories, blank/rewritten
	# physical slots, splash, tracking, and periodic/impact affixes.
	var mods: Array=[{"repeat_slot":{"slot":0,"count":5},"socket_affixes":{"1":{"id":"time_capsule","quality":0}}},
		{"attack_interval":2.0,"socket_affixes":{"0":{"id":"lightweight","quality":0}}}]
	var base_ids: Array[String]=build.base_ids()
	for i: int in mini(base_ids.size(),mods.size()):
		if not build.inventory.apply_event_mods(base_ids[i],mods[i]):
			return false
	var p: String=build.projectile_ids()[0]
	if not build.inventory.apply_event_mods(p,{"chaos":1}):
		return false
	if not build.inventory.replace_affixes(p,[{"id":composite,"quality":0},{"id":"follow_push","quality":0},{"id":"haunt","quality":0}]):
		return false
	var q: String=build.projectile_ids()[1]
	if not build.inventory.apply_event_mods(q,{"grafts":[{"definition":"butter","index":0}]}):
		return false
	for uid: String in base_ids:
		build.inventory.set_stars(uid,4)
	# Reinforcement is pure fixture stock, not a change to the combat rules.
	for i: int in 18:
		var kind: String=["gatling","melon_pult","cattail"][i%3]
		var books: Array=["blank","delay","death_spray"] if i%3==0 else ["cycle","time_capsule"]
		var base: String=Fixture.card(build,"base",kind,books,2)
		if base.is_empty():
			return false
		var ammo: String=Fixture.card(build,"projectile",["melon","spore","winter_melon","electric","star"][i%5],["classic_giant","haunt","return","pull","backlash"])
		if ammo.is_empty() or not build.try_equip(base,0,ammo) or not build.inventory.set_stars(base,4):
			return false
		var next: String=Fixture.card(build,"projectile","pea",["slot_position","shatter"])
		if next.is_empty() or not build.try_equip(base,1,next):
			return false
	return Fixture.roundtrip(state)

static func deploy(rt: RiftBattleRuntime) -> int:
	var count: int=0
	for uid: String in rt._build.base_ids():
		if rt._build.needs_ammo(uid):
			continue
		for col: int in [3,2,1,0,4]:
			var placed: bool=false
			for lane: int in rt._game.board.extent.x:
				var row: int=(lane+count)%rt._game.board.extent.x
				var cell: PlantCell=rt._game.board.cell_at(Vector2i(row,col))
				if cell!=null and rt._port.deploy(uid,cell):
					placed=true
					count+=1
					break
			if placed:
				break
	return count
