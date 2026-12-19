## 原生战斗发射策略回归：仅观察已生成的主弹，不替换攻击、动画或随机数。
extends Node

const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
const Native=preload("res://tests/rift/event_native_stage.gd")
const Scenario=preload("res://tests/rift/event_native_scenarios.gd")
const Diagram=preload("res://scripts/rift/ui/production/card_readout/rift_card_shot_diagram.gd")
var _uids: Dictionary={}
var _shots: Dictionary={}
var _failures: int=0

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")

func _check(ok: bool,label: String) -> bool:
	if ok:
		print("PASS ",label)
	else:
		_failures+=1
		push_error("FAIL "+label)
	return ok

## 监听真实主弹的命中回调所绑定的冻结载荷，不以命中顺序代替离手顺序。
func _bullet(node: Node) -> void:
	if not node is Bullet000NormBase:
		return
	for link: Dictionary in node.combat_hit_resolved.get_connections():
		for value: Variant in (link.callable as Callable).get_bound_arguments():
			if value is Dictionary and value.get("source",-1)==RiftShotEmitter.Source.ROOT and _uids.has(value.get("base_uid","")):
				_shots[value.base_uid].append(str(value.ammo_uid))
				return

## 仅固定验收敌人的生存与位置，确保每个策略完整采到至少三个真实攻击周期。
func _hold_enemy(zombie: Zombie000Base) -> void:
	if not is_instance_valid(zombie) or zombie.is_death:
		return
	zombie.move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsDisable)
	zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	zombie.hp_component.max_hp = 100000
	zombie.hp_component.curr_hp = 100000

func _all_sampled() -> bool:
	for uid: String in _uids:
		if _shots[uid].size()<6:
			return false
	return true

func _run() -> void:
	if not _check(OS.get_user_data_dir().to_lower().contains("rift-event-audit"),"isolated profile "+OS.get_user_data_dir()):
		get_tree().quit(2)
		return
	if not _check(Global.start_profile_services(),"isolated services"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String="strategy-audit-%s"%Time.get_ticks_usec()
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(),"profile initialized"):
		get_tree().quit(2)
		return
	var rules: RiftRunRules=load("res://resources/rift/run_event_rework_v2.tres")
	# 手册及卡面使用原节点，运行一次安装与重播。
	var page:=RiftTutorialDiagram.new()
	add_child(page)
	page.setup(rules,RiftTutorialLessons.CHAPTERS[1][2][3],false)
	_check(page.fire_samples.size()==3,"handbook real sample setup")
	page.replay()
	var card:=Diagram.new()
	add_child(card)
	card.setup({"path":"linear","topology":"","slots":3,"emissions":2,"strategy":"concurrent","installed":["a","","c"]},true)
	await get_tree().process_frame
	page.queue_free()
	card.queue_free()
	var state: RiftRunState=Fixture.create(rules)
	var repo:=RiftRunRepository.new(rules)
	if not _check(state!=null and repo.is_bound(),"formal run ready"):
		get_tree().quit(2)
		return
	for mode: String in RiftFireStrategy.IDS:
		var uid: String=Fixture.card(state.build,"base","pea_dual",[],3)
		_check(state.build.inventory.set_strategy(uid,mode),mode+" set on real card")
		for slot: int in 3:
			var ammo: String=Fixture.card(state.build,"projectile",["pea","ice_pea","fire_pea"][slot],["freeze_hit"] if slot==0 else [])
			_check(state.build.try_equip(uid,slot,ammo),mode+" equip "+str(slot))
		_uids[uid]=mode
		_shots[uid]=[]
	if not _check(Scenario.select_combat(state) and repo._persist(state),"checkpoint persisted"):
		get_tree().quit(2)
		return
	var battle: MainGameManager=await Native.open(self,repo,state)
	if not _check(is_instance_valid(battle),"native battle ready"):
		get_tree().quit(2)
		return
	var rt: RiftBattleRuntime=Native.runtime(battle)
	var lanes: Array[int]=[]
	for enemy: Dictionary in rt._encounter.enemies:
		if int(enemy.lane) not in lanes:
			lanes.append(int(enemy.lane))
	var index: int=0
	for uid: String in _uids:
		_check(rt._port.deploy(uid,battle.board.cell_at(Vector2i(lanes[index%lanes.size()],index))),"deploy "+str(_uids[uid]))
		index+=1
	battle.bullets.child_entered_tree.connect(_bullet)
	# 真实入场信号，不替换原生发射、索敌、随机数或命中回调。
	battle.zombie_manager.signal_zombie_created.connect(_hold_enemy)
	rt._start()
	for zombie: Zombie000Base in battle.zombie_manager.all_zombies_1d:
		_hold_enemy(zombie)
	_check(rt._is_fighting(),"native fight started")
	Engine.time_scale=4.0
	Engine.physics_ticks_per_second=240
	Engine.max_physics_steps_per_frame=16
	var deadline: int=Time.get_ticks_msec()+30000
	while not _all_sampled() and not rt._finished and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	for uid: String in _uids:
		var mode: String=_uids[uid]
		var slots: Array[String]=rt._build.sockets(uid)
		var selector:=RiftAmmoSelector.new(mode,hash([rt._build.combat_seed,uid,"ammo"]))
		var expected: Array[String]=[]
		for group: int in 3:
			expected.append_array(selector.select(slots,2))
		var actual: Array=_shots[uid].slice(0,6)
		_check(actual==expected,mode+" emitted "+str(actual)+" expected "+str(expected))
	await Native.close(self,battle)
	Engine.physics_ticks_per_second=60
	print("RIFT_NATIVE_FIRE_STRATEGY failures=",_failures)
	get_tree().quit(int(_failures>0))
