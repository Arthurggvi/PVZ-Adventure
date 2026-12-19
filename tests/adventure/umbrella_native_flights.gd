## 真正滑雪、小鬼投掷、跳杆控制器的轨迹接管回归。
extends RefCounted

static func run(test: Node) -> void:
	var branches: Array[String] = ["canopy","no_entry"]
	var g: Plant038UmbrellaLeaf = test._promoted(0,3,branches)
	if g==null:
		return
	var manager: ZombieManager=test._game.zombie_manager
	var cell: PlantCell=test._at(0,5)
	var point: Vector2=cell.get_spawn_global_position()
	var args: Dictionary={Zombie000Base.E_ZInitAttr.Lane:0,Zombie000Base.E_ZInitAttr.CurrZombieRowType:cell.get_spawn_terrain_type(),Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false}
	var ski := manager.create_norm_zombie(CharacterRegistry.ZombieType.Z033Ski,manager.all_zombie_rows[0],args,point) as Zombie033Ski
	if test._check(is_instance_valid(ski),"ski fixture"):
		ski.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
		ski.hp_component.max_hp=5000
		ski.hp_component.curr_hp=5000
		await test._frames(3)
		var plan := SkiFlightPlan.new()
		plan._release_position=ski.global_position
		plan.landing_position=ski.global_position+Vector2(-120,0)
		plan.duration=0.45
		plan._arc_lift=96.0
		print("SKI_FIXTURE ",ski.global_position," lane=",ski.lane," lock=",ski.move_component.move_factors," attack=",ski.attack_component.is_attack_factors)
		if test._check(ski.flight_component.begin(plan),"actual ski leap"):
			await test._frames(6)
			test._check(ski.has_meta(UmbrellaRepulsion.AIR_KEY),"ski flight redirected")
			test._check(ski.flight_component._plan != null and ski.flight_component._plan.landing_position.x>point.x+200.0,"ski travels back instead of forward")
			test._check(ski.hp_component.curr_hp<5000,"ski takes damage through native mitigation")
			test._check(not ski.move_component.is_forced_airborne(),"ski has only one trajectory")
	var imp_plan := ImpThrowPlan.new()
	imp_plan.spawn_position=point
	imp_plan.release_position=point+Vector2(0,-100)
	imp_plan.landing_position=point+Vector2(-100,0)
	imp_plan.duration=0.5
	imp_plan.arc_lift=60.0
	var imp := manager.create_norm_zombie(CharacterRegistry.ZombieType.Z025Imp,manager.all_zombie_rows[0],args,point,_initialize_imp.bind(imp_plan)) as Zombie025Imp
	if test._check(is_instance_valid(imp),"thrown imp fixture"):
		imp.hp_component.max_hp=5000
		imp.hp_component.curr_hp=5000
		await test._frames(6)
		test._check(imp.has_meta(UmbrellaRepulsion.AIR_KEY),"thrown imp redirected")
		test._check(imp._throw_plan != null and imp._throw_plan.landing_position.x>point.x+200.0,"imp replacement landing moves right")
		test._check(imp.hp_component.curr_hp==4800,"imp receives 200 damage once")
	var pogo := manager.create_norm_zombie(CharacterRegistry.ZombieType.Z019Pogo,manager.all_zombie_rows[0],args,point) as Zombie019Pogo
	if test._check(is_instance_valid(pogo),"pogo fixture"):
		pogo.hp_component.max_hp=5000
		pogo.hp_component.curr_hp=5000
		await test._frames(12)
		test._check(pogo.has_meta(UmbrellaRepulsion.AIR_KEY),"pogo bounce intercepted")
		test._check(pogo.move_component.is_forced_airborne(),"pogo uses unified return flight")
		test._check(pogo.is_pogo,"pogo retains jump stick")
	await test._clear()

static func _initialize_imp(imp: Zombie025Imp, plan: ImpThrowPlan) -> void:
	imp.initialize_throw(plan,0.0)
