## 全弹多方向实战边界：每种基座仅布置一个合法方向的真实敌人。
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
var uid: String
var role: String
var rt: RiftBattleRuntime
var directions: Array[Vector2]=[]
var hits: int=0

func _ready() -> void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	if not OS.get_user_data_dir().to_lower().contains("rift-magazine-routes"):
		get_tree().quit(2); return
	var args: PackedStringArray=OS.get_cmdline_user_args()
	role=args[0] if not args.is_empty() else "starfruit"
	if not role in ["starfruit","split_pea","threepeater"]:
		get_tree().quit(2); return
	if not Global.start_profile_services():
		get_tree().quit(2); return
	Global.save_service.stop_autosave()
	var user: String="mag-routes-%s"%Time.get_ticks_usec()
	if not Global.user_manager.add_user(user).is_empty() or not Global.user_manager.set_current_user(user) or not Global.reload_session_for_current_user():
		get_tree().quit(2); return
	var catalog: RiftBuildCatalog=load("res://resources/rift/build/prototype_catalog.tres")
	var build:=RiftBuildState.new(catalog,false,7)
	build.capacity_limit=100
	uid=Fixture.card(build,"base",role,["magazine_full"],4)
	for slot: int in 2:
		if not build.try_equip(uid,slot,Fixture.card(build,"projectile","fire_pea")):
			get_tree().quit(2); return
	var encounter:=RiftEncounterDefinition.new()
	encounter.encounter_id=&"test.mag.routes"
	encounter.enemies=[{"species":1,"lane":0,"offset":0,"time":30.0,"tier":"base","affixes":[]}]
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
	if not is_instance_valid(rt) or not rt._prepared or not rt._port.deploy(uid,rt._game.board.cell_at(Vector2i(2,4))):
		get_tree().quit(2); return
	rt._game.bullets.child_entered_tree.connect(_observe)
	rt._start()
	if not rt._is_fighting():
		get_tree().quit(2); return
	var lane: int=3 if role=="threepeater" else 2
	var col: int=7 if role=="threepeater" else 1
	var cell: PlantCell=rt._game.board.cell_at(Vector2i(lane,col))
	var manager: ZombieManager=rt._game.zombie_manager
	var zombie: Zombie000Base=manager.create_norm_zombie(CharacterRegistry.ZombieType.Z001Norm,manager.all_zombie_rows[lane],{Zombie000Base.E_ZInitAttr.Lane:lane,Zombie000Base.E_ZInitAttr.CurrZombieRowType:cell.get_spawn_terrain_type(),Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false},cell.get_spawn_global_position())
	if not is_instance_valid(zombie):
		get_tree().quit(2); return
	zombie.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
	zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	zombie.hp_component.max_hp=10000
	zombie.hp_component.curr_hp=10000
	zombie.hp_component.combat_damage_resolved.connect(func(n: int,_c: int,_t: int):hits+=n)
	for i: int in 480:
		await get_tree().physics_frame
		if rt._finished:
			break
	var legal: bool=not directions.is_empty() and directions.size()%2==0 and hits>0
	if role!="threepeater":
		for direction: Vector2 in directions:
			legal=legal and direction.x< -0.9
	print("ROUTE RESULT ",role," pass=",legal," shots=",directions.size()," damage=",hits," directions=",directions)
	get_tree().quit(int(not legal))

func _observe(node: Node) -> void:
	if not node is Bullet000NormBase:
		return
	for link: Dictionary in node.combat_hit_resolved.get_connections():
		for value: Variant in (link.callable as Callable).get_bound_arguments():
			if value is Dictionary and value.get("base_uid","")==uid and int(value.get("source",-1))==RiftShotEmitter.Source.ROOT:
				directions.append(value.parameters[Bullet000NormBase.E_InitParasAttr.Direction])
				return
