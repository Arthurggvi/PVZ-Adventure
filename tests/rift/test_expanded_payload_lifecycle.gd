## 原生乱流扩大对抗：分场隔离发射几何、范围伤害归因和长局临时实体。
extends Node

const Cases=preload("res://tests/rift/expanded_payload_cases.gd")
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
var build: RiftBuildState
var rt: RiftBattleRuntime
var roles: Dictionary={}
var enemies: Dictionary={}
var counts: Dictionary={}
var case_id: String
var failures: int=0
var passed: int=0
var samples: Dictionary={}
var damage_evidence: Array[Dictionary]=[]
var peak: Dictionary={"bullets":0,"pending":0,"timeline":0,"marks":0}
var _finished: bool=false

func _ready() -> void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func check(ok: bool,label: String,detail: Variant="") -> bool:
	if ok:
		passed+=1
	else:
		failures+=1
	print("EXPANDED_NATIVE ","PASS " if ok else "FAIL ",label," ",detail)
	return ok

func _run() -> void:
	if not OS.get_user_data_dir().to_lower().contains("rift-expanded-native"):
		get_tree().quit(2); return
	if not Global.start_profile_services():
		get_tree().quit(2); return
	Global.save_service.stop_autosave()
	var user: String="expanded-native-%s"%Time.get_ticks_usec()
	if not Global.user_manager.add_user(user).is_empty() or not Global.user_manager.set_current_user(user) or not Global.reload_session_for_current_user():
		get_tree().quit(2); return
	case_id=OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "geometry"
	var catalog: RiftBuildCatalog=load("res://resources/rift/build/prototype_catalog.tres")
	build=RiftBuildState.new(catalog,false,2026)
	build.capacity_limit=200
	if not Cases.arm(self):
		_finish(); return
	var encounter:=RiftEncounterDefinition.new()
	encounter.encounter_id=&"test.expanded.payload"
	encounter.enemies=Cases.encounter(case_id)
	encounter=encounter.freeze(7,catalog.enemy_threat,catalog.enemy_affixes)
	var level: ResourceLevelData=load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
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
	if not check(is_instance_valid(rt) and rt._prepared,"native prepare"):
		_finish(); return
	for uid: String in roles:
		var role: Dictionary=roles[uid]
		if not bool(role.get("bench",false)):
			check(rt._port.deploy(uid,rt._game.board.cell_at(role.cell)),"deploy "+str(role.id))
	rt._game.zombie_manager.signal_zombie_created.connect(_hold)
	rt._game.bullets.child_entered_tree.connect(_observe)
	rt._start()
	if not check(rt._is_fighting(),"native start"):
		_finish(); return
	await Cases.verify(self)
	await _teardown()
	_finish()

func add_base(id: String,books: Array,ammo: Array,cell: Vector2i,bench: bool=false) -> String:
	var slots: int=ammo.size()
	var uid: String=Fixture.card(build,"base",id,books,slots)
	if not check(not uid.is_empty(),"grant "+id):
		return ""
	roles[uid]={"id":id,"cell":cell,"bench":bench}
	counts[uid]={"root":0,"derived":0,"root_track":0,"child_track":0,"root_return":0,"child_return":0,"root_offlane":0,"child_offlane":0,"child_offlane_shift":0,"source":{}}
	for index: int in slots:
		var spec: Array=ammo[index]
		if str(spec[0]).is_empty():continue
		var p: String=Fixture.card(build,"projectile",str(spec[0]),spec[1])
		check(not p.is_empty() and build.try_equip(uid,index,p),"equip "+id+":"+str(index))
	return uid

func _hold(z: Zombie000Base) -> void:
	if not is_instance_valid(z) or z.is_death:return
	z.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
	z.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	z.hp_component.max_hp=1000000
	z.hp_component.curr_hp=1000000
	var lane: int=z.lane
	var group: Array=enemies.get(lane,[])
	group.append(weakref(z))
	enemies[lane]=group
	var cell: PlantCell=rt._game.board.cell_at(Vector2i(lane,6 if case_id!="stress" else 5+(group.size()-1)%3))
	z.global_position=cell.get_spawn_global_position()
	if case_id in Cases.Secondary.CASES:
		Cases.Secondary.place(self,z,group)
	elif case_id in ["blast","chain"]:
		if case_id=="chain" and lane==1:
			z.hp_component.curr_hp=z.hp_component.death_hp+15
		if case_id=="blast" and lane==0 and group.size()==2:
			z.global_position.x+=rt._game.board.local_pitch(cell).x*0.6
			z.hp_component.curr_hp=z.hp_component.death_hp+50
		if lane==4:
			z.hp_component.curr_hp=z.hp_component.death_hp+50
		z.hp_component.combat_damage_resolved.connect(_damage.bind(weakref(z)))
	elif case_id=="stress":
		z.global_position.x+=float((group.size()-1)/3)*5.0

func _damage(loss: int,_cause: int,tags: int,ref: WeakRef) -> void:
	var z: Zombie000Base=ref.get_ref() as Zombie000Base
	if not is_instance_valid(z):return
	damage_evidence.append({"id":z.get_instance_id(),"lane":z.lane,"loss":loss,"tags":tags,"remaining":z.hp_component.curr_hp,"death_hp":z.hp_component.death_hp})
	print("BLAST_ACTUAL_DAMAGE lane=",z.lane," loss=",loss," remaining=",z.hp_component.curr_hp," tags=",tags)

func _observe(node: Node) -> void:
	if not node is Bullet000NormBase:return
	for link: Dictionary in node.combat_hit_resolved.get_connections():
		for value: Variant in (link.callable as Callable).get_bound_arguments():
			if not value is Dictionary or not counts.has(value.get("base_uid","")):continue
			var stat: Dictionary=counts[value.base_uid]
			var source: int=int(value.source)
			stat.source[source]=int(stat.source.get(source,0))+1
			var lane: int=int(value.parameters.get(Bullet000NormBase.E_InitParasAttr.BulletLane,-1))
			var plant_lane: int=roles[value.base_uid].cell.x
			var root: bool=source==RiftShotEmitter.Source.ROOT
			if root:
				stat.root+=1
				stat.root_track+=int(value.has("track_target"))
				stat.root_return+=int(value.has("return_distance"))
				stat.root_offlane+=int(lane!=plant_lane and value.has("lane_shift"))
			elif source==RiftShotEmitter.Source.AFFIX:
				stat.derived+=1
				stat.child_track+=int(value.has("track_target"))
				stat.child_return+=int(value.has("return_distance"))
				stat.child_offlane+=int(lane!=plant_lane)
				stat.child_offlane_shift+=int(lane!=plant_lane and value.has("lane_shift"))
			return

func sample() -> Dictionary:
	var p: RiftAffixProgram=rt._effects.program
	var bullets: int=0
	for node: Node in rt._game.bullets.get_children():
		if node is Bullet000NormBase:bullets+=1
	var data: Dictionary={"seconds":p.timeline.elapsed,"bullets":bullets,"pending":rt._effects._pending.size(),"timeline":p.timeline._events.size()-p.timeline._head,"marks":p.ammo._marks.entries.size(),"objects":Performance.get_monitor(Performance.OBJECT_COUNT),"orphan_nodes":Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),"static_mib":Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0}
	for key: String in peak:peak[key]=maxi(peak[key],int(data[key]))
	return data

func _teardown() -> void:
	var battle: MainGameManager=rt._game
	battle.process_mode=Node.PROCESS_MODE_DISABLED
	get_tree().current_scene=null
	battle.queue_free()
	for frame: int in 20:
		await get_tree().process_frame
	check(not is_instance_valid(battle) and not build.combat_capacity_adjustment.is_valid() and not build.formation_capacity.is_valid(),"native teardown clears build callbacks")

func _finish() -> void:
	print("EXPANDED_NATIVE_RESULT ",case_id," passed=",passed," failed=",failures)
	get_tree().quit(int(failures>0))
