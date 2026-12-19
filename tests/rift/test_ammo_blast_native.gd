## 原生乱流重弹实战验收：只构造可复现的阵容并观察真实发射、承伤和范围派生。
extends Node

const Fixture = preload("res://tests/rift/event_rework_fixture.gd")
var _battle: MainGameManager
var _counts: Dictionary = {}
var _hits: Array[Dictionary] = []
var _full_size: bool = false
var _start_frame: int = 0

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _require(ok: bool, label: String) -> bool:
	print("NATIVE ", "PASS " if ok else "FAIL ", label)
	if not ok:
		get_tree().quit(2)
	return ok

func _run() -> void:
	if not _require(OS.get_user_data_dir().to_lower().contains("rift-real-battle"), "isolated profile"):
		return
	if not _require(Global.start_profile_services(),"profile services"):
		return
	Global.save_service.stop_autosave()
	var user: String = "native-blast-%s" % Time.get_ticks_usec()
	if not _require(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(),"isolated profile initialized"):
		return
	var catalog: RiftBuildCatalog=load("res://resources/rift/build/prototype_catalog.tres")
	if not _require(catalog!=null and catalog.is_valid(),"catalog valid"):
		return
	var build:=RiftBuildState.new(catalog,false,7)
	build.capacity_limit=80
	var a: String=Fixture.card(build,"base","pea",[],1)
	var b: String=Fixture.card(build,"base","pea",[],1)
	var e: String=Fixture.card(build,"projectile","explosive")
	var c: String=Fixture.card(build,"projectile","cob_cannon")
	if not _require(not a.is_empty() and not b.is_empty() and not e.is_empty() and not c.is_empty(),"four actual cards"):
		return
	if not _require(build.try_equip(a,0,e) and build.try_equip(b,0,c),"real equipment"):
		return
	var encounter:=RiftEncounterDefinition.new()
	encounter.encounter_id=&"test.native.blast"
	encounter.enemies=[
		{"species":1,"lane":0,"offset":-2,"time":0.1,"tier":"base","affixes":[]},
		{"species":1,"lane":0,"offset":-1,"time":0.1,"tier":"base","affixes":[]},
		{"species":1,"lane":1,"offset":-2,"time":0.1,"tier":"base","affixes":[]},
		{"species":1,"lane":2,"offset":-2,"time":0.1,"tier":"base","affixes":[]},
		{"species":1,"lane":3,"offset":-2,"time":0.1,"tier":"base","affixes":[]},
		{"species":1,"lane":3,"offset":-1,"time":0.1,"tier":"base","affixes":[]},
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
	if not _require(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn")==OK,"actual front lawn scene"):
		return
	var deadline: int=Time.get_ticks_msec()+60000
	while (not is_instance_valid(policy._runtime) or not policy._runtime._entry_ready) and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	var rt:RiftBattleRuntime=policy._runtime
	if not _require(is_instance_valid(rt) and rt._prepared,"real battle prepared"):
		return
	_battle=rt._game
	if not _require(rt._port.deploy(a,_battle.board.cell_at(Vector2i(0,1))) and rt._port.deploy(b,_battle.board.cell_at(Vector2i(3,1))),"actual plant placement"):
		return
	_battle.zombie_manager.signal_zombie_created.connect(_observe_enemy)
	_battle.bullets.child_entered_tree.connect(_observe_bullet)
	_start_frame=Engine.get_process_frames()
	print("NATIVE START_FRAME ",_start_frame)
	rt._start()
	if not _require(rt._is_fighting(),"battle started"):
		return
	# Keep test enemies in place and alive. No replacement of firing, collision or damage code.
	for step: int in 660:
		await get_tree().physics_frame
		if rt._finished:
			break
	print("NATIVE END_FRAME ",Engine.get_process_frames())
	print("NATIVE SHOTS ",JSON.stringify(_counts)," SIZE ",_full_size)
	print("NATIVE HITS ",JSON.stringify(_hits))
	var explosive_hit: bool=false
	var cannon_main: bool=false
	var cannon_side: bool=false
	var wrong_lane: bool=false
	for hit: Dictionary in _hits:
		if hit.lane==0 and hit.loss==180:
			explosive_hit=true
		if hit.lane==3 and hit.loss==400:
			cannon_main=true
		if hit.lane in [2,4] and hit.loss==400:
			cannon_side=true
		if hit.lane==1:
			wrong_lane=true
	var ok: bool = _counts.get("explosive",0)>0 and _counts.get("cob_cannon",0)>0 and _full_size and explosive_hit and cannon_main and cannon_side and not wrong_lane
	print("NATIVE RESULT ",ok)
	get_tree().quit(0 if ok else 1)

func _observe_enemy(zombie: Zombie000Base) -> void:
	if not is_instance_valid(zombie) or zombie.is_death:
		return
	zombie.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
	zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	zombie.hp_component.max_hp=10000
	zombie.hp_component.curr_hp=10000
	zombie.hp_component.combat_damage_resolved.connect(_observe_damage.bind(weakref(zombie)))

func _observe_damage(loss: int,cause: int,tags: int,ref: WeakRef) -> void:
	var z: Zombie000Base=ref.get_ref() as Zombie000Base
	if not is_instance_valid(z):
		return
	_hits.append({"lane":z.lane,"loss":loss,"tags":tags,"id":z.get_instance_id()})

func _observe_bullet(node: Node) -> void:
	if not node is Bullet000NormBase:
		return
	for link: Dictionary in node.combat_hit_resolved.get_connections():
		for value: Variant in (link.callable as Callable).get_bound_arguments():
			if not value is Dictionary or value.get("skin","") not in ["explosive","cob_cannon"]:
				continue
			var skin: String=value.skin
			_counts[skin]=int(_counts.get(skin,0))+1
			if skin=="cob_cannon":
				_verify_size.call_deferred(weakref(node))
			return

func _verify_size(ref: WeakRef) -> void:
	var bullet: Bullet000NormBase=ref.get_ref() as Bullet000NormBase
	if not is_instance_valid(bullet):
		return
	for child: Node in bullet.get_node("Body").get_children():
		if child is RiftAmmoFlightArt and child._skin=="cob_cannon":
			if child._heavy_texture!=null and child._heavy_texture.get_size()==Vector2(162,78) and child.global_scale.x>=0.999 and child.global_scale.y>=0.999:
				_full_size=true
