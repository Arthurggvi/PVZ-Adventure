## 多弹仓附魔：目录、永久装配及原生组选择的确定性回归。
extends Node
const M = preload("res://scripts/rift/build/rift_magazine_rules.gd")
const Fixture = preload("res://tests/rift/event_rework_fixture.gd")
var failures: int=0
var passed: int=0

func _ready() -> void:
	_run.call_deferred()

func check(ok: bool,label: String) -> void:
	if ok:
		passed+=1
		print("MAG PASS ",label)
	else:
		failures+=1
		printerr("MAG FAIL ",label)

func _run() -> void:
	var catalog: RiftBuildCatalog=load("res://resources/rift/build/prototype_catalog.tres")
	check(catalog!=null and catalog.is_valid(),"catalog validity")
	if catalog==null or not catalog.is_valid():
		get_tree().quit(2)
		return
	var books: RiftAffixCatalog=catalog.affix_catalog
	for id: String in M.BOOKS:
		var record: Array=[{"id":id,"quality":0}]
		var minimum: int=4 if id=="magazine_max" else 2
		check(books.valid_book(record[0]) and books.resolve(record,"base",minimum)!=null and books.resolve(record,"base",minimum-1)==null and books.resolve(record,"projectile",4)==null,"book "+id)
		check(not RiftBookRollPool.eligible(id,4),"gated "+id)
	for a: String in ["magazine_spray","magazine_full","magazine_heavy"]:
		for b: String in ["magazine_spray","magazine_full","magazine_heavy"]:
			if a>=b:
				continue
			var pair: Array=[{"id":a,"quality":0},{"id":b,"quality":0}]
			check(books.resolve(pair,"base",4)==null and RiftEventComposite.compose(books,pair).is_empty(),"mutual exclusion "+a+" "+b)
	check(not RiftBookRollPool.eligible("magazine_max",15) and RiftBookRollPool.eligible("magazine_max",63),"four slot gate")
	var slots: Array=["a","","b","c"]
	check(M.extra(slots)==2,"only real slots")
	var full: Dictionary=M.selection({"mag_full":2},slots,2)
	check(full.selected==["a","b","c"] and full.physical==[0,2,3] and full.sites==[0,1,0],"full override exact real slots")
	var heavy: Dictionary=M.selection({"mag_heavy":0.4},["","a","b","c"],4)
	check(heavy.selected==["a","a","a","a"] and heavy.physical==[1,1,1,1],"heavy retains native muzzles")
	check(M.selection({"mag_full":2},["","","",""],1).selected.is_empty(),"empty full safe")
	check(is_equal_approx(M.damage({"mag_heavy":0.4},["a","b","c","d"],0),2.2),"heavy +120 percent")
	check(is_equal_approx(M.damage({"mag_same":0.25},["a","a","a","b"],0),1.5),"same counts other slots")
	check(is_equal_approx(M.damage({"mag_mix":0.2,"mag_full_damage":0.6},["a","b","c","d"],0),2.2),"mix and full stack additively")
	check(is_equal_approx(M.damage({"mag_full_damage":0.6},["a","b","c",""],0),1.0),"no partial full bonus")
	check(M.discount({"mag_discount":2},["a","b","c","d"],4)==4,"discount floor zero")
	var build:=RiftBuildState.new(catalog,false,7)
	var base: String=Fixture.card(build,"base","pea",["magazine_discount"],4)
	var ids: Array[String]=[]
	for id: String in ["cob_cannon","explosive","pea","corn"]:
		ids.append(Fixture.card(build,"projectile",id))
	for i: int in ids.size():
		check(build.try_equip(base,i,ids[i]),"equip "+str(i))
	build.capacity_limit=80
	check(build.try_deploy(base,&"test-cell"),"deployed")
	var cost: Dictionary=build.inventory.loadout_capacity(base,build.sockets(base))
	check(cost.discount==6 and build.used_capacity()==cost.total and RiftAssemblyModel.capacity(build,base,build.sockets(base))==cost and RiftBattleLoadouts.new(build).cost(base)==cost.total,"all capacity paths consistent")
	var candidate: Dictionary=build.preview_equip(base,3,"")
	check(candidate.used_after==cost.total+2,"removing zero cost ammo removes discount")
	check(build.try_equip(base,3,"") and build.used_capacity()==candidate.used_after,"transaction matches preview")
	var base_full: String=Fixture.card(build,"base","pea_dual",["magazine_full"],4)
	for i: int in ids.size():
		check(build.try_equip(base_full,i,ids[i]),"full equip "+str(i))
	for mode: String in RiftFireStrategy.IDS:
		check(build.inventory.set_strategy(base_full,mode),"full strategy "+mode)
		var session:=RiftVolleySession.new(1,build.snapshot(base_full),RiftAmmoSelector.new(mode,1),RiftBattleLoadouts.new(build))
		check(session.selected==ids and session.take(0)==[0,1,2,3] and session.take(0).is_empty() and session.remaining==0,"full exactly once "+mode)
	var rates:=CombatAttackRate.new()
	var source:=RefCounted.new()
	var id: int=source.get_instance_id()
	check(rates.set_bonus(id,0.6) and is_equal_approx(rates.multiplier(),1.6),"real signed source accepted")
	check(rates.set_bonus(id,0.4) and is_equal_approx(rates.multiplier(),1.4),"signed source updates")
	check(rates.set_scale(id,0.5) and is_equal_approx(rates.multiplier(),0.7),"signed slowdown composes")
	check(rates.set_bonus(id,0.0) and rates.set_scale(id,1.0) and is_equal_approx(rates.multiplier(),1.0),"signed source clean removal")
	var clock:=RiftFireScheduler.new(1.5,null,2.0)
	clock.set_followups(3)
	check(clock._period==2 and clock._normal_left==2 and clock._followups==0 and clock.cooldown_rate(3.0,0.7)==0.7,"fixed interval and control slowdown")
	print("RIFT_MAGAZINE_RESULT passed=",passed," failed=",failures)
	get_tree().quit(int(failures>0))
