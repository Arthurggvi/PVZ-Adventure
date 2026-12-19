## 第三轮对抗审计：商店、付费洗炼、继承与固定节奏，不改正式代码。
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
const M=preload("res://scripts/rift/build/rift_magazine_rules.gd")
var failed:int=0
var passed:int=0

func _ready()->void:
	_run.call_deferred()

func check(ok:bool,label:String,detail:Variant="")->void:
	if ok: passed+=1
	else: failed+=1
	print("AUDIT ","PASS " if ok else "FAIL ",label," :: ",detail)

func _copy(state:RiftRunState)->RiftRunState:
	return RiftRunState.decode(state.rules,JSON.parse_string(JSON.stringify(state.to_dict())))

func _open(rules:RiftRunRules,kind:String)->RiftRunState:
	var state:RiftRunState=Fixture.create(rules,19)
	state.data.sun=100000
	if kind=="blacksmith": state.data.floor=3
	for room:int in range(1,6):
		state.data.room=room
		for seed:int in range(1,40):
			state.data.seed=seed
			state.build.inventory.strategy_seed=seed
			_history(state,seed)
			state.refresh_route()
			for id:String in state.data.route:
				if rules.kind_of(id)==kind and _copy(state)!=null:
					if RiftRunFlow.select_room(state,id):
						return state
					return null
	return null

func _history(state:RiftRunState,seed:int)->void:
	state.data.trials=[]
	for floor:int in range(1,int(state.data.floor)):
		var offered:Array=state.rules.cycle.trial_offers(seed,floor,"regular",state.data.trials,str(state.data.theme))
		state.data.trials.append({"id":offered[0],"floor":floor,"context":"regular"})

func _run()->void:
	var rules:RiftRunRules=load("res://resources/rift/run_v1.tres")
	check(rules!=null and rules.is_valid(),"production rules valid")
	if rules==null:
		get_tree().quit(2);return
	_shop(rules)
	_forge(rules)
	_inheritance(rules.build_catalog)
	_fixed_clock(rules.build_catalog)
	print("AUDIT RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))

func _shop(rules:RiftRunRules)->void:
	var s:RiftRunState=_open(rules,"shop")
	if s==null:
		check(false,"fixture enter shop");return
	var mask:int=RiftBookRollPool.context(s.build)
	var copied:RiftRunState=_copy(s)
	check(mask==63 and copied!=null,"shop with four slots and four ammo roundtrips",{"mask":mask,"decoded":copied!=null,"room":s.data.room})
	# A legacy four-bit generation remains readable; a legitimate refresh must upgrade it.
	var legacy:Dictionary=s.to_dict()
	legacy.commerce.erase("stock")
	legacy.commerce.book_context={"0":15}
	var old:RiftRunState=RiftRunState.decode(rules,legacy,2)
	check(old!=null and _copy(old)!=null,"legacy four-bit generation accepted")
	if old==null:
		return
	s=old
	var before:Dictionary=s.to_dict()
	var quote:Dictionary=RiftShopTransactions.quote(s,"refresh")
	if not quote.is_empty():
		var accepted:bool=RiftRunFlow.room_action(s,"refresh",{})
		check(accepted and _copy(s)!=null,"refresh writes valid six-bit generation",s.data.commerce.book_context)
	else:
		check(false,"refresh fixture available",quote)
	# Independent single extension flags also must be legal, not merely full mask 63.
	for mask_value:int in [19,47]:
		var raw:Dictionary=before.duplicate(true)
		raw.commerce.book_context={"0":mask_value}
		raw.commerce.stock={"0":RiftShopStock.freeze_generation(s,0,mask_value)}
		check(RiftRunState.decode(rules,raw)!=null,"individual extended mask "+str(mask_value))
	# Invalid masks must still be refused.
	var invalid:Dictionary=before.duplicate(true)
	invalid.commerce.book_context={"0":64}
	check(RiftRunState.decode(rules,invalid)==null,"unknown context bit rejected")

func _forge(rules:RiftRunRules)->void:
	var s:RiftRunState=_open(rules,"blacksmith")
	if s==null:
		check(false,"fixture enter forge");return
	var uid:String=s.build.base_ids()[0]
	var book:Dictionary={"id":"classic_haste","quality":3}
	if not s.build.inventory.replace_affixes(uid,[book]):
		check(false,"fixture affix");return
	var card:Dictionary=s.build.inventory.card(uid)
	var tier:int=RiftCommerceInventory.book_tier(s,book)
	var weights:Array[int]=[0,0,0,0]
	weights[tier]=1
	var source:RiftBookLootProfile=s.progression_profile("blacksmith").books
	var legacy:RiftBookLootProfile=source.with_rarity(weights)
	legacy.definition_weights={}
	for id:String in M.BOOKS:
		legacy.definition_weights[id]=0
	var pool:RiftBookRollPool=RiftBookRollPool.compile(rules.build_catalog.affix_catalog,legacy,"base",card,0)
	if pool==null:
		check(false,"legacy pool fixture");return
	var found:bool=false
	var differences:int=0
	var paid:int=0
	var entered:int=0
	for seed:int in range(1,100):
		s.data.seed=seed
		s.build.inventory.strategy_seed=seed
		_history(s,seed)
		s.data.phase=RiftRunState.ROUTE
		s.data.selected=""
		s.data.erase("commerce")
		s.refresh_route()
		var room:String=""
		for id:String in s.data.route:
			if rules.kind_of(id)=="blacksmith": room=id;break
		if room.is_empty() or not RiftRunFlow.select_room(s,room):
			continue
		entered+=1
		var scope:String=RiftRunFlow.action_scope(s,"reroll:0:%s:0"%uid)
		var old:Dictionary=pool.roll(seed,scope,15)
		var current:Dictionary=RiftForgePlan.reroll_candidate(s,uid,0,0)
		if old.is_empty() or current.is_empty() or old==current:
			continue
		# Purchase actual current candidate first, proving all non-candidate fields are valid.
		differences+=1
		if not RiftRunFlow.room_action(s,"reroll",{"target":uid,"affix":0}):
			continue
		paid+=1
		if _copy(s)==null:
			continue
		found=true
		s.data.commerce.pending.after=old
		s.data.commerce.pending.erase("draw")
		var raw:Dictionary=s.to_dict()
		var checkpoint:Dictionary={}
		RiftRunStorage.put(checkpoint,rules,{"schema_version":2,"active_run":raw})
		var read:RiftCheckpointRead=RiftCheckpointLifecycle.inspect(checkpoint,rules)
		check((read.kind==RiftCheckpointRead.Kind.ACTIVE and AdventureState.is_json_value(read.state.to_dict())) or (read.kind==RiftCheckpointRead.Kind.REPAIRABLE and AdventureState.is_json_value(read.repair.to_dict())),"legacy paid reroll stays recoverable",{"seed":seed,"old":old,"now":current,"kind":read.kind,"reason":read.reason})
		break
	check(found,"legacy/current reroll difference fixture found",{"entered":entered,"differences":differences,"paid":paid,"tier":tier,"floor":s.data.floor})

func _inheritance(catalog:RiftBuildCatalog)->void:
	var books:RiftAffixCatalog=catalog.affix_catalog
	var a:Array=books.resolve([{"id":"cycle","quality":0},{"id":"magazine_full","quality":0}],"base",4,"random")
	var b:Array=books.resolve([{"id":"magazine_full","quality":0},{"id":"cycle","quality":0}],"base",4,"random")
	var left:Array=RiftClassicFormation.inherit_base(books,[],a,4,"random")
	var right:Array=RiftClassicFormation.inherit_base(books,[],b,4,"random")
	check(RiftAffixCatalog.effect_map(left)==RiftAffixCatalog.effect_map(right),"inheritance independent of donor book order",{"cycle_first":RiftAffixCatalog.effect_map(left),"full_first":RiftAffixCatalog.effect_map(right)})

func _fixed_clock(catalog:RiftBuildCatalog)->void:
	var books:RiftAffixCatalog=catalog.affix_catalog
	var timer:=SpeedTimer.new()
	add_child(timer)
	var clock:=RiftFireScheduler.new(1.5,null,2.0)
	for id:String in ["classic_multi","classic_low_groups","classic_kill_reset","magazine_speed","classic_haste","classic_spinup","classic_adrenaline"]:
		var accepted:bool=books.resolve([{"id":"magazine_full","quality":0},{"id":id,"quality":0}],"base",4)!=null
		clock.set_followups(1)
		clock._normal_left=1.0
		clock.shorten(timer,INF)
		var has_effect:bool=clock._followups>0 if id in ["classic_multi","classic_low_groups"] else (clock._normal_left<1.0 if id=="classic_kill_reset" else clock.cooldown_rate(1.6,1.0)>1.0)
		check(not accepted or has_effect,"fixed cadence compatible effect "+id,{"accepted":accepted,"cadence_effective":has_effect})
	timer.queue_free()
