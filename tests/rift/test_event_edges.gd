## Journey/forge/event edge transactions. All writes use isolated candidate state.
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
const Deep=preload("res://tests/rift/event_deep_scenarios.gd")
const Scenario=preload("res://tests/rift/event_native_scenarios.gd")
var passed: int=0
var failed: int=0
var rules: RiftRunRules

func _ready() -> void:
	call_deferred("_run")

func check(ok: bool,label: String) -> bool:
	if ok:
		passed+=1
		print("PASS ",label)
	else:
		failed+=1
		push_error("FAIL "+label)
	return ok

func decode(state: RiftRunState) -> RiftRunState:
	return RiftRunState.decode(rules,JSON.parse_string(JSON.stringify(state.to_dict())))

func facts() -> Dictionary:
	return {"elapsed_ms":12000,"total":100,"destroyed":35,"ended_at":int(Time.get_unix_time_from_system())}

func levels(state: RiftRunState) -> bool:
	while state.data.phase==RiftRunState.LEVEL:
		if not RiftRunFlow.choose_level(state,state.data.level_offers[0]):
			return false
	return true

func _run() -> void:
	if not OS.get_user_data_dir().contains("rift-event-audit"):
		get_tree().quit(2)
		return
	rules=load("res://resources/rift/run_event_rework_v2.tres")
	_targets()
	_mirror()
	_journey()
	_trials()
	print("EDGE_AUDIT passed=",passed," failures=",failed)
	get_tree().quit(int(failed>0))

func _targets() -> void:
	var state: RiftRunState=Fixture.create(rules)
	# With only plain and ice ammo, the ice ammo cannot gain any novel
	# donor effect; plain ammo remains a valid graft recipient.
	for uid: String in ["P2","P4"]:
		RiftCommerceInventory.consume(state.build,uid)
	var options: Array=RiftEventSelection.values(state,"event_graft","target",{})
	check("P1" in options,"graft compatible target available")
	check("P3" not in options,"graft excludes dead-end target")
	check(RiftEventSelection.has_target(state,"event_graft"),"graft still has complete path")
	# Three books with compatible effects exist, but five may not.
	var book_catalog: RiftAffixCatalog=rules.build_catalog.affix_catalog
	var combo: String=RiftEventComposite.identity([{"id":"slot_position","quality":0},{"id":"classic_twin","quality":0},{"id":"haunt","quality":0}])
	check(book_catalog.valid_book({"id":combo,"quality":0}),"composite legal")
	check(book_catalog.resolve([{"id":combo,"quality":0},{"id":"haunt","quality":0}],"projectile")==null,"composite overlap rejected")
	check(book_catalog.resolve([{"id":"haunt","quality":0},{"id":combo,"quality":0}],"projectile")==null,"reverse order overlap rejected")

func _mirror() -> void:
	var state: RiftRunState=Fixture.create(rules)
	var build: RiftBuildState=state.build
	check(RiftEventMirrors.create(build,"B1",2),"mirror creation")
	var members: Array[String]=RiftEventMirrors.members(build.inventory,"B1")
	check(members.size()==3,"three shared members")
	check(build.inventory.set_stars(members[1],2),"mirror upgrades")
	for uid: String in members:
		check(int(build.inventory.card(uid).stars)==2,"shared stars "+uid)
	check(build.inventory.replace_affixes(members[2],[{"id":"cycle","quality":0}]),"shared enchant")
	for uid: String in members:
		check(build.inventory.card(uid).affixes==[{"id":"cycle","quality":0}],"shared records "+uid)
	check(not RiftCommerceInventory.consume(build,members[1]),"mirror cannot sell")
	check(not RiftCommerceInventory.consume(build,members[0]),"root cannot sell")
	check(not RiftEventMirrors.create(build,members[1],1),"mirror cannot replicate")
	check(Fixture.roundtrip(state),"shared cultivation persists")
	# A strategy can diverge within the group; forge must not offer a book
	# that would invalidate another linked card.
	check(build.inventory.replace_affixes("B1",[]),"remove shared book")
	check(build.inventory.set_strategy(members[1],"random"),"mirror independent strategy")
	var proposed: Variant=RiftForgePlan.inscription(state,build.inventory.card("B1"),{"id":"cycle","quality":0},-1,"B1")
	check(proposed==null,"forge filters invalid linked-member inscription")

func _journey() -> void:
	var state: RiftRunState=Scenario.create(rules,"road")
	if not check(state!=null,"road event exists"):
		return
	var first_passes: int=int(state.data.event_perks.branch_passes)
	var first_room: int=int(state.data.room)
	check(RiftEventJourney.FORWARD in state.data.route,"road reveals immediate branch")
	var options: Array=state.data.event_perks.branch_route.options.duplicate()
	check(not options.is_empty(),"branch has unvisited room")
	if options.is_empty():
		return
	var choice: String=options[0]
	for id: String in options:
		if RiftRunRules.is_combat(rules.kind_of(id)):
			choice=id
			break
	check(RiftRunFlow.select_room(state,choice),"branch selection")
	check(int(state.data.event_perks.branch_passes)==first_passes-1,"exactly one pass consumed")
	check(Fixture.roundtrip(state),"active branch roundtrip")
	if RiftRunRules.is_combat(rules.kind_of(choice)):
		state.data.event_perks.rewinds=2
		var before: int=int(state.data.lives)
		var ms: int=int(state.data.statistics.elapsed_ms)
		check(RiftRunFlow.settle_battle(state,false,state.build.to_dict(),0,{},facts()),"branch defeat held")
		check(Fixture.roundtrip(state),"pending branch defeat roundtrip")
		check(not RiftRunFlow.settle_battle(state,false,state.build.to_dict(),0,{},facts()),"duplicate defeat rejected")
		check(int(state.data.statistics.elapsed_ms)==ms+12000,"elapsed counted once")
		check(RiftEventJourney.decide_rewind(state,true),"rewind within branch")
		check(int(state.data.lives)==before and int(state.data.event_perks.rewinds)==1 and int(state.data.room)==first_room,"rewind retains exact branch")
		check(not RiftEventJourney.decide_rewind(state,true),"duplicate rewind rejected")
		check(RiftRunFlow.settle_battle(state,true,state.build.to_dict(),0,{},facts()),"branch victory settlement")
	else:
		check(RiftRunFlow.leave_room(state),"commercial branch exit")
	check(levels(state),"resolve branch level offers")
	check(state.data.event_perks.branch_route.is_empty(),"completed branch closes")
	check(int(state.data.room)==first_room+1 or state.data.phase==RiftRunState.FLOOR,"advance exactly one node")
	check(Fixture.roundtrip(state),"post-branch checkpoint")
	# Accepting a pending defeat: no second time charge, no rewind spent.
	state=Scenario.create(rules,"lamp")
	if not check(state!=null and Scenario.select_combat(state),"rewind event combat"):
		return
	var lives: int=int(state.data.lives)
	var rewinds: int=int(state.data.event_perks.rewinds)
	var elapsed: int=int(state.data.statistics.elapsed_ms)
	check(RiftRunFlow.settle_battle(state,false,state.build.to_dict(),0,{},facts()),"defeat pending")
	check(RiftEventJourney.decide_rewind(state,false),"accept defeat")
	check(int(state.data.lives)==lives-1 and int(state.data.event_perks.rewinds)==rewinds,"one life only")
	check(int(state.data.statistics.elapsed_ms)==elapsed+12000,"accept defeat no duplicate time")
	check(Fixture.roundtrip(state),"accepted defeat checkpoint")

func _trials() -> void:
	var state: RiftRunState=Deep.at_floor(rules,7,4)
	if not check(state!=null,"valid mid-floor trial history"):
		return
	var index: int=-1
	for i: int in state.data.trials.size():
		if RiftEventRunPerks.can_reverse(state,i):
			index=i
			break
	if not check(index>=0,"reversible trial exists"):
		return
	var old: RiftTrialProjection=RiftTrialProjection.compile(rules.cycle,state.data.trials)
	state.data.event_perks.trial_edits[str(index)]="reverse"
	var next: RiftTrialProjection=RiftTrialProjection.compile(rules.cycle,RiftEventRunPerks.trial_history(state,false))
	var d: Dictionary=rules.cycle.trial_definition(state.data.trials[index].id,int(state.data.trials[index].floor))
	var changed: bool=false
	if d.has("global_limit"):
		var key: String=str(d.global_limit)
		changed=not is_equal_approx(old.theme_effects.factor(key),next.theme_effects.factor(key))
	else:
		changed=not is_equal_approx(old.body_factor,next.body_factor) or not is_equal_approx(old.armor_factor,next.armor_factor) or not is_equal_approx(old.boss_factor,next.boss_factor)
	check(changed,"trial reversal changes actual projection")
	check(Fixture.roundtrip(state),"reversal survives JSON")
