## 多弹槽对抗审计：真实战场与纯规则边界；失败是缺陷证据，不改正式玩法。
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
const Slots=preload("res://scripts/rift/battle/rift_slot_program.gd")
const M=preload("res://scripts/rift/build/rift_magazine_rules.gd")
var build: RiftBuildState
var rt: RiftBattleRuntime
var ids: Dictionary={}
var shots: Dictionary={}
var loss: int=0
var checks: int=0
var failures: int=0

func _ready() -> void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func check(ok: bool,label: String,detail: Variant="") -> void:
	checks+=1
	if not ok:
		failures+=1
	print("ADV ", "PASS " if ok else "FAIL ",label," :: ",detail)

func _run() -> void:
	if not OS.get_user_data_dir().to_lower().contains("rift-magazine-adversarial"):
		get_tree().quit(2); return
	if not Global.start_profile_services():
		get_tree().quit(2); return
	Global.save_service.stop_autosave()
	var user: String="mag-adv-%s"%Time.get_ticks_usec()
	if not Global.user_manager.add_user(user).is_empty() or not Global.user_manager.set_current_user(user) or not Global.reload_session_for_current_user():
		get_tree().quit(2); return
	var catalog: RiftBuildCatalog=load("res://resources/rift/build/prototype_catalog.tres")
	_pure(catalog)
	build=RiftBuildState.new(catalog,false,7)
	build.capacity_limit=200
	var full: String=Fixture.card(build,"base","threepeater",["magazine_full"],4)
	var side: String=Fixture.card(build,"base","pea_dual",["magazine_side","blank"],3)
	ids={full:"full",side:"side"}
	shots={"full":[],"side":[]}
	for slot: int in [0,1]:
		build.try_equip(full,slot,Fixture.card(build,"projectile","pea"))
	for slot: int in [1,2]:
		build.try_equip(side,slot,Fixture.card(build,"projectile","fire_pea" if slot==1 else "ice_pea"))
	var encounter:=RiftEncounterDefinition.new()
	encounter.encounter_id=&"test.native.magazine.adversarial"
	encounter.enemies=[
		{"species":1,"lane":2,"offset":-2,"time":0.1,"tier":"base","affixes":[]},
		{"species":1,"lane":4,"offset":-2,"time":0.1,"tier":"base","affixes":[]},
		{"species":1,"lane":0,"offset":0,"time":30.0,"tier":"base","affixes":[]}]
	encounter=encounter.freeze(7,catalog.enemy_threat,catalog.enemy_affixes)
	var level:ResourceLevelData=load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.look_show_zombie=false
	level.can_choosed_card=false
	level.monster_mode=ConstLevelData.E_MonsterMode.Null
	level.is_day_sun=false
	var policy:=RiftBattlePolicy.new(build,encounter,null)
	level.battle_policy=policy
	Global.game_para=level
	if get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn")!=OK:
		get_tree().quit(2); return
	var deadline: int=Time.get_ticks_msec()+30000
	while (not is_instance_valid(policy._runtime) or not policy._runtime._entry_ready) and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	rt=policy._runtime
	if not is_instance_valid(rt) or not rt._prepared:
		get_tree().quit(2); return
	if not rt._port.deploy(full,rt._game.board.cell_at(Vector2i(1,1))) or not rt._port.deploy(side,rt._game.board.cell_at(Vector2i(4,1))):
		get_tree().quit(2); return
	rt._game.zombie_manager.signal_zombie_created.connect(_hold)
	rt._game.bullets.child_entered_tree.connect(_observe)
	rt._start()
	if not rt._is_fighting():
		get_tree().quit(2); return
	for i: int in 480:
		await get_tree().physics_frame
		if rt._finished:
			break
	var full_shots: Array=shots.full
	var lanes: Dictionary={}
	for s: Dictionary in full_shots:
		lanes[s.lane]=int(lanes.get(s.lane,0))+1
	check(not full_shots.is_empty() and loss>0,"full lower lane must hit",{"shots":full_shots.size(),"lanes":lanes,"target_loss":loss})
	var side_shots: Array=shots.side
	var first_two: Array=[]
	var child_before_third: int=0
	for s: Dictionary in side_shots:
		if s.source==RiftShotEmitter.Source.ROOT:
			if first_two.size()==2: break
			first_two.append(s.slot)
		else:
			child_before_third+=1
	check(first_two==[0,1] and child_before_third==1,"side must fire once despite virtual first slot",{"first_roots":first_two,"side_extra":child_before_third})
	print("ADV RESULT checks=",checks," failed=",failures)
	get_tree().quit(int(failures>0))

func _hold(z: Zombie000Base) -> void:
	z.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
	z.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	z.hp_component.max_hp=100000
	z.hp_component.curr_hp=100000
	if z.lane==2:
		z.hp_component.combat_damage_resolved.connect(func(n: int,_cause: int,_tags: int):loss+=n)

func _observe(node: Node) -> void:
	if not node is Bullet000NormBase:
		return
	for link: Dictionary in node.combat_hit_resolved.get_connections():
		for value: Variant in (link.callable as Callable).get_bound_arguments():
			if not value is Dictionary or not ids.has(value.get("base_uid","")):
				continue
			var params: Dictionary=value.parameters
			shots[ids[value.base_uid]].append({"source":int(value.source),"slot":int(value.get("socket_index",-1)),"lane":int(params.get(Bullet000NormBase.E_InitParasAttr.BulletLane,-1)),"time":rt._effects.program.timeline.elapsed})
			return

func _pure(catalog: RiftBuildCatalog) -> void:
	var books: RiftAffixCatalog=catalog.affix_catalog
	var b:=RiftBuildState.new(catalog,false,1)
	var full: String=Fixture.card(b,"base","melon_pult",["magazine_full"],4)
	var card: Dictionary=b.inventory.card(full)
	check(RiftEventCardMods.interval(catalog,card)==2.0,"event effective interval matches full",RiftEventCardMods.interval(catalog,card))
	var heavy: String=Fixture.card(b,"base","pea",["magazine_heavy","cycle"],4)
	var loadouts:=RiftBattleLoadouts.new(b)
	check(heavy.is_empty(),"cycle book must not be installable yet permanently inert",{"accepted":not heavy.is_empty()})
	var discount: String=Fixture.card(b,"base","pea",["magazine_discount"],4)
	for slot: int in 4:
		b.try_equip(discount,slot,Fixture.card(b,"projectile","corn"))
	var cost: Dictionary=b.inventory.loadout_capacity(discount,b.sockets(discount))
	check(cost.total>=0 and cost.discount<=cost.base+cost.ammo,"zero capacity floor",cost)
	var base: String=Fixture.card(b,"base","pea",["magazine_full","blank"],4)
	for slot: int in 4:
		b.try_equip(base,slot,Fixture.card(b,"projectile","pea"))
	var p: Dictionary=Slots.project(RiftBattleLoadouts.new(b),base)
	check(base.is_empty() or is_equal_approx(float(p.factors[0]),1.15),"full must not silently drop blank full-load damage",{"accepted":not base.is_empty(),"factor":p.factors[0]})
	var recipient: String=Fixture.card(b,"base","wallnut")
	var donor_records: Array=books.resolve([{"id":"magazine_full","quality":0},{"id":"magazine_max","quality":0}],"base",4)
	loadouts.inherit(recipient,donor_records)
	var inherited: Dictionary=RiftAffixCatalog.effect_map(loadouts.records(recipient))
	check(not inherited.has("mag_full") and not inherited.has("mag_full_damage"),"nonshooting recipient must not inherit magazine-only mechanics",inherited)
	var base_same: String=Fixture.card(b,"base","pea",["magazine_same","blank"],4)
	var first: String=Fixture.card(b,"projectile","pea")
	var second: String=Fixture.card(b,"projectile","fire_pea")
	var third: String=Fixture.card(b,"projectile","fire_pea")
	b.try_equip(base_same,0,first)
	b.try_equip(base_same,2,second)
	b.try_equip(base_same,3,third)
	b.inventory.apply_event_mods(first,{"chaos":0})
	var projected: Dictionary=Slots.project(loadouts,base_same)
	check(projected.origins==[0,0,2,3] and is_equal_approx(Slots.rate({"mag_same":0.25},1,projected),0.5) and is_equal_approx(Slots.rate({"mag_same":0.25},2,projected),1.25),"virtual slot never counts as another installed species",projected.origins)
	var mixed_books: Array=[{"id":"magazine_heavy","quality":0},{"id":"cycle","quality":0},{"id":"blank","quality":0}]
	check(RiftEventComposite.compose(books,mixed_books).is_empty(),"compound cannot bypass traversal conflict")
	var two: String=Fixture.card(b,"base","pea",[],2)
	loadouts.inherit(two,donor_records)
	var two_rules: Dictionary=RiftAffixCatalog.effect_map(loadouts.records(two))
	check(two_rules.has("mag_full") and not two_rules.has("mag_full_damage"),"two-slot inheritance accepts full but rejects four-slot book",two_rules)
	var full_cycle: String=Fixture.card(b,"base","pea",["magazine_full","cycle","mixed"],4)
	b.try_equip(full_cycle,0,Fixture.card(b,"projectile","pea"))
	b.try_equip(full_cycle,2,Fixture.card(b,"projectile","fire_pea"))
	var session:=RiftVolleySession.new(7,b.snapshot(full_cycle),RiftAmmoSelector.new("serial",7),loadouts)
	check(session.completed_cycles==1 and session.cycles==[7,7],"full completes one real ordered traversal",session.cycles)
	check(b.inventory.set_strategy(full_cycle,"random"),"full traversal remains ordered with stored random strategy")
	var random_full:=RiftVolleySession.new(8,b.snapshot(full_cycle),RiftAmmoSelector.new("random",8),loadouts)
	check(random_full.completed_cycles==1 and random_full.cycles==[8,8],"fixed order independent of stored strategy")
	check(not b.inventory.replace_affixes(full_cycle,[{"id":"cycle","quality":0}]),"removing full cannot leave an invalid random traversal")
	check(b.inventory.apply_event_mods(full,{"attack_interval":3.0,"repeat_slot":{"slot":0,"count":3}}),"preserve dormant pre-existing modifications")
	var def: Dictionary=b.inventory.definition(full)
	check(def.attack_interval==3.0 and def.effective_attack_interval==2.0 and def.slot_override and RiftCardFacts.base(def).contains("固定攻击间隔 2.0"),"card facts reflect effective period, retain raw modification")
	var same: float=M.damage({"mag_same":0.25},["pea","fire_pea","fire_pea",""],0)
	check(is_equal_approx(same,1.0),"same counts physically installed species rather than random transformed shot",same)
