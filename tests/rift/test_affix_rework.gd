## 真实目录、取弹、周期与命中词条回归；不依赖随机卡属性。
extends Node
const Slots=preload("res://scripts/rift/battle/rift_slot_program.gd")
const Fire=preload("res://scripts/rift/battle/rift_reworked_fire.gd")
const Hits=preload("res://scripts/rift/battle/rift_reworked_hits.gd")
var failures: int=0

class ProbeProgram extends RiftAffixProgram:
	var shots: Array[Dictionary]=[]
	var events: Array[Dictionary]=[]
	func emit_shot(shot: Dictionary,_seconds: float=0.0) -> void:
		shots.append(shot)
	func submit(event: Dictionary,_seconds: float=0.0) -> void:
		events.append(event)

func _ready() -> void:
	call_deferred("_run")

func _expect(condition: bool,label: String) -> void:
	if not condition:
		failures+=1
		push_error("FAIL: "+label)
	else:
		print("PASS: "+label)

func _card(build: RiftBuildState,kind: String,id: String,books: Array[String],slots: int=0) -> String:
	var records: Array[Dictionary]=[]
	for book: String in books:
		records.append({"id":book,"quality":0})
	var table: Dictionary=build.catalog.bases if kind=="base" else build.catalog.projectiles
	var entry: Dictionary={"kind":kind,"definition":id,"stars":0,"affix_limit":5,"affixes":records,"score":RiftRarity.instance_score(table[id],slots,5)}
	if kind=="base":
		entry["slot_count"]=slots
		entry["fire_strategy"]="serial"
	var uid: String=build.inventory.grant_frozen(entry)
	if kind=="base":
		build.initialize_slots(uid)
	return uid

func _shot(program: ProbeProgram,base: String,ammo: String,values: Dictionary) -> Dictionary:
	var params: Dictionary={Bullet000NormBase.E_InitParasAttr.Position:Vector2.ZERO,Bullet000NormBase.E_InitParasAttr.Direction:Vector2.RIGHT,Bullet000NormBase.E_InitParasAttr.DamageMultiplier:1.0,Bullet000NormBase.E_InitParasAttr.BulletLane:0,Bullet000NormBase.E_InitParasAttr.IsActivateLane:true}
	var result: Dictionary=RiftShotEmitter.capture(params,program.loadouts.projectile(ammo),80.0,program.base_snapshot(base))
	result["program"]=values
	result["root_world"]=Vector2.ZERO
	result["aim_world"]=Vector2(500,0)
	result["unmodified_regular"]=result.regular_factor
	result["base_regular"]=result.regular_factor
	return result

func _damage(shots: Array[Dictionary]) -> float:
	var total: float=0.0
	for shot: Dictionary in shots:
		total+=float(shot.damage)*float(shot.factor)
	return total

func _run() -> void:
	var catalog: RiftBuildCatalog=load("res://resources/rift/build/prototype_catalog.tres")
	var books: RiftAffixCatalog=catalog.affix_catalog
	_expect(books.is_valid() and books.player_book_ids().size()==108,"108 legal active affix identities")
	_expect(catalog.is_valid(),"production build catalog valid")
	var rules: RiftRunRules=load("res://resources/rift/run_v1.tres")
	_expect(rules.is_valid(),"production run rules valid")
	for id: String in ["backwater","legacy","death_clock","vengeance","classic_vengeance_attacks","specimen","heat"]:
		_expect(not books.definitions.has(id),"removed "+id)
	var build:=RiftBuildState.new(catalog,false)
	var b: String=_card(build,"base","pea",["cycle","blank","delay","time_capsule","death_spray"],4)
	var p1: String=_card(build,"projectile","pea",["slot_rewrite","slot_position","slot_trigger"])
	var p2: String=_card(build,"projectile","pea",[])
	_expect(not b.is_empty() and not p1.is_empty() and not p2.is_empty(),"valid frozen test cards")
	if b.is_empty() or p1.is_empty() or p2.is_empty():
		get_tree().quit(1)
		return
	_expect(build.try_equip(b,0,p1) and build.try_equip(b,2,p2),"real equipment accepted")
	var program:=ProbeProgram.new()
	program.build=build
	program.loadouts=RiftBattleLoadouts.new(build)
	var projection: Dictionary=Slots.project(program.loadouts,b)
	_expect(projection.slots==[p1,p1,p2,p2],"rewrite + blank projection uses physical slots")
	_expect(projection.factors==[1.0,1.0,1.0,0.5],"blank copies half damage")
	_expect(build.sockets(b)==[p1,"",p2,""],"real equipment untouched")
	var b2: String=_card(build,"base","pea",[],4)
	var p3: String=_card(build,"projectile","pea",["slot_rewrite"])
	_expect(build.try_equip(b2,0,p3) and Slots.project(program.loadouts,b2).slots==[p3,p3,"",""],"rewrite never recursively fills subsequent slots")
	var selector:=RiftAmmoSelector.new("serial",123)
	_expect(selector.select(projection.slots,4)==projection.slots and selector.last_slots==[0,1,2,3],"serial exact physical indices")
	selector.peek(projection.slots,2)
	_expect(selector.last_slots==[0,1,2,3],"peek restores physical indices")
	var concurrent:=RiftAmmoSelector.new("concurrent",123)
	_expect(concurrent.select(projection.slots,3)==[p1,p1,p1] and concurrent.last_slots==[0,0,0],"concurrent same physical slot")
	var random:=RiftAmmoSelector.new("random",123)
	var sample: Array[int]=[0,0,0,0]
	for index: int in 4000:
		random.select(projection.slots,1)
		sample[random.last_slots[0]]+=1
	_expect(sample.min()>850 and sample.max()<1150,"random physical slot uniform "+str(sample))
	_test_strategy_groups(catalog)
	var f=Fire.new(program)
	var shot: Dictionary=_shot(program,b,p1,{"slot_rewrite":1,"slot_position":0.2,"slot_trigger":0.6})
	f.prepare(shot,1,projection)
	f.project_shot(shot,program.base_snapshot(b))
	_expect(is_equal_approx(float(shot.factor)/float(shot.unmodified_regular),1.4),"slot 2 adds 40 percent")
	_expect(is_equal_approx(float(shot.trigger_shot.factor)/float(shot.unmodified_regular),0.6) and not shot.trigger_shot.has("program"),"trigger payload 60 percent and nonrecursive")
	var baseline: Dictionary=_shot(program,b,p2,{})
	var damage: float=float(baseline.damage)*float(baseline.factor)
	for index: int in 40:
		f.committed(_shot(program,b,p2,{"gift_replay":0.5}))
	_expect(program.shots.size()==32 and is_equal_approx(_damage(program.shots)/(damage*40),0.4),"gift +40 percent")
	program.shots.clear()
	for index: int in 40:
		f.committed(_shot(program,b,p2,{"capsule_replay":4}))
	_expect(program.shots.size()==10 and is_equal_approx(_damage(program.shots)/(damage*40),0.25),"capsule +25 percent")
	program.shots.clear()
	for value: int in [10,10,10,100]:
		var item: Dictionary=_shot(program,b,p2,{"capsule_replay":4})
		item.damage=value
		f.committed(item)
	_expect(program.shots.size()==1 and is_equal_approx(_damage(program.shots),65.0),"capsule cap twice mean")
	program.shots.clear()
	for index: int in 40:
		f.committed(_shot(program,b,p2,{"supper_volley":0.6}))
	_expect(program.shots.size()==40 and is_equal_approx(_damage(program.shots)/(damage*40),0.66),"supper +60 percent base, +66 percent with slot position")
	program.shots.clear()
	f.committed(_shot(program,b,p2,{"cycle_echo":0.25}))
	f.traversal(b,1)
	_expect(program.shots.size()==1 and is_equal_approx(_damage(program.shots),damage*1.2),"cycle: one full damage copy, preserves slot position")
	var h=Hits.new(program)
	var zombie:=Zombie000Base.new()
	var hp:=HpComponentZombie.new()
	zombie.hp_component=hp
	var receipt: Dictionary={"recipient":zombie,"actual_loss":100}
	var total: int=0
	for index: int in 12:
		var hit: Dictionary=_shot(program,b,p2,{"follow_push":1,"pull":3})
		total+=h.bonus(100,zombie,hit)
		h.hit(receipt,Vector2.ZERO,0,hit)
	_expect(total==480 and program.events.size()==8,"12 hits: each periodic affix +20 percent and four events")
	program.events.clear()
	for index: int in 12:
		h.hit(receipt,Vector2.ZERO,0,_shot(program,b,p2,{"haunt_hit":4}))
	_expect(program.events.size()==3,"haunt +25 percent proc frequency")
	program.events.clear()
	h.hit({"recipient":zombie,"actual_loss":100,"casualty":zombie},Vector2.ZERO,0,_shot(program,b,p2,{"haunt_hit":4}))
	_expect(program.events.size()==1,"haunt early kill")
	_expect(h.bonus(100,zombie,_shot(program,b,p2,{"backlash":1}))>=20,"backlash damage floor")
	hp.free()
	zombie.free()
	var profile:=RiftBookLootProfile.new()
	profile.rarity_weights=[60,27,10,3]
	var pool: RiftBookRollPool=RiftBookRollPool.compile(books,profile)
	var allowed: bool=true
	for index: int in 3000:
		var book: Dictionary=pool.roll(7,str(index),0)
		if book.is_empty() or book.id in ["cycle","blank","slot_rewrite","slot_trigger"]:
			allowed=false
			break
	_expect(allowed,"3000 gated random draws: zero unusable slot books")
	_expect((RiftBookRollPool.context(build)&15)==15,"multi-slot ordered two-ammo context")
	program.free()
	print("RIFT_AFFIX_REWORK_RESULT failures=",failures)
	get_tree().quit(0 if failures==0 else 1)

## 从真实库存、物理装配、出生快照至实际攻击组，验证三策略跨组保持独立。
func _test_strategy_groups(catalog: RiftBuildCatalog) -> void:
	var build:=RiftBuildState.new(catalog,false)
	var loadouts:=RiftBattleLoadouts.new(build)
	for mode: String in RiftFireStrategy.IDS:
		var entry: Dictionary={"kind":"base","definition":"pea_dual","stars":0,"affix_limit":0,"affixes":[],"score":RiftRarity.score(int(catalog.bases.pea_dual.intrinsic_score),3,0),"slot_count":3,"fire_strategy":mode}
		var uid: String=build.inventory.grant_frozen(entry)
		_expect(not uid.is_empty(),mode+" grants actual card")
		if uid.is_empty(): continue
		build.initialize_slots(uid)
		var first: String=_card(build,"projectile","pea",[])
		var last: String=_card(build,"projectile","melon",[])
		_expect(build.try_equip(uid,0,first) and build.try_equip(uid,2,last),mode+" preserves empty middle slot")
		var snapshot: Dictionary=loadouts.snapshot(uid)
		_expect(snapshot.fire_strategy==mode,mode+" snapshot retains instance strategy")
		var selector:=RiftAmmoSelector.new(str(snapshot.fire_strategy),123)
		var preview: Array[PackedInt32Array]=RiftAmmoSelector.preview_groups(mode,3,2,3)
		var actual: Array[PackedInt32Array]=[]
		for index: int in 3:
			var group:=RiftVolleySession.new(index,snapshot,selector,loadouts)
			actual.append(PackedInt32Array(group.physical))
			for shot: int in group.selected.size():
				_expect(group.selected[shot]==build.sockets(uid)[group.physical[shot]],mode+" actual selected payload matches physical slot")
		_expect(actual==preview,mode+" preview uses actual group selection")
		if mode==RiftFireStrategy.SERIAL:
			_expect(actual==[PackedInt32Array([0,1]),PackedInt32Array([2,0]),PackedInt32Array([1,2])],"serial continuous order across volleys")
		elif mode==RiftFireStrategy.CONCURRENT:
			_expect(actual==[PackedInt32Array([0,0]),PackedInt32Array([1,1]),PackedInt32Array([2,2])],"concurrent same slot per volley then advance")
		else:
			_expect(actual!=[PackedInt32Array([0,1]),PackedInt32Array([2,0]),PackedInt32Array([1,2])],"random is not serial")
