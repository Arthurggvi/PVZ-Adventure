## 约翰二阶段的过渡，只接纳本场登记的兄弟死亡或单人遭遇的半血触发。
extends Node
## 复用战场既有准备预算，不额外缓存资源。
const PrepBudget = preload("res://scripts/character/zombie_boss/shared/furnace_preparation_budget.gd")
const Focus=preload("res://scripts/character/zombie_boss/shared/furnace_death_focus.gd")
var _focus:Focus=Focus.new()
## 同伴死亡到原生二阶段交接的同步生命保护。
const DamageLease=preload("res://scripts/character/zombie_boss/shared/furnace_phase_damage_lease.gd")
var _damage_lease:DamageLease=DamageLease.new()
const BattlePause=preload("res://scripts/character/zombie_boss/shared/furnace_cinematic_pause.gd")
const Cinematic=preload("res://scripts/character/zombie_boss/john/phase_two/cinematic.gd")
const Preparation=preload("res://scripts/character/zombie_boss/john/phase_two/chapter_bank.gd")
const Persistent=preload("res://scripts/character/zombie_boss/john/phase_two/persistent.gd")
const CollapseService=preload("res://scripts/character/zombie_boss/john/phase_two/collapse_service.gd")
const ROOT="res://assets/adventure/zombies/john/"
var boss:ZB000Base
var p:Node2D
var game:MainGameManager
var manager:ZombieManager
var runtime:Node
var _joe:WeakRef
var _bank:Preparation
var _cine:Cinematic
var _persistent:Persistent
var transitioning:bool=false
var committed:bool=false
var _pending:bool=false
var _dead:bool=false
var _round:int=-1
var _restored_clock:float=-1.
## 仅未完成的转场存档在恢复为二阶段时领取一次生命补足。
var _restore_recovery_pending:bool=false
var _start_count:int=0

## 绑定 [param host]、[param presentation] 和 [param scheduler]。
## [param enrage_below_half] 为真时只监听约翰自身的血量并拦住可能跳过二阶段的伤害。
func bind(host: ZB000Base, presentation: Node2D, scheduler: Node, enrage_below_half: bool = false) -> void:
	boss=host;p=presentation;runtime=scheduler
	game=Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(host) or not game.has_node("FurnaceDirector"):
		set_process(false);return
	manager=game.zombie_manager;_round=game.curr_game_round
	boss.signal_character_death.connect(_on_death)
	if enrage_below_half:
		_damage_lease.hold_half_health_gate(boss.hp_component)
		boss.hp_component.signal_hp_loss.connect(_on_half_health_loss)
	else:
		manager.boss_member_registered.connect(_watch)
		manager.signal_living_bosses_changed.connect(_refresh)
		_refresh()
	set_process(true)
func _refresh()->void:
	if committed or _pending or transitioning or not is_instance_valid(manager):return
	for member:ZB000Base in manager.get_living_bosses():_watch(member)
func _watch(member:ZB000Base)->void:
	if committed or _pending or transitioning or not is_instance_valid(member):return
	if member.get_script().get_global_name()!=&"ZB009Joe":return
	if _joe!=null and is_instance_valid(_joe.get_ref()):return
	_joe=weakref(member)
	member.signal_character_death.connect(_on_joe_death.bind(member.get_instance_id()),CONNECT_ONE_SHOT)
	# Native health signal; warm the same assets only near Joe's death, not at battle load.
	if member.is_node_ready():_connect_health(member)
	else:member.ready.connect(_connect_health.bind(member),CONNECT_ONE_SHOT)
	if member.is_death:_on_joe_death(member.get_instance_id())
func _connect_health(member:ZB000Base)->void:
	if is_instance_valid(member) and is_instance_valid(member.hp_component) and not member.hp_component.signal_hp_loss.is_connected(_joe_health):
		member.hp_component.signal_hp_loss.connect(_joe_health)
func _joe_health(hp:int,_drop:bool)->void:
	var member:ZB000Base=_joe.get_ref() as ZB000Base if _joe!=null else null
	if is_instance_valid(member) and hp>0 and hp<=member.hp_component.max_hp*.22:_prepare()
func _prepare()->void:
	if _bank!=null or committed or _dead:return
	_bank=Preparation.new()
	var idle:RefCounted=p._lifecycle.idle if p._lifecycle.idle_ready else null
	if _bank.begin(idle)!=OK:_bank.stop();_bank=null
func _valid()->bool:
	return is_instance_valid(boss) and not boss.is_death and not boss.is_queued_for_deletion() \
		and is_instance_valid(game) and game==Global.main_game and game.curr_game_round==_round \
		and not game.is_queued_for_deletion() and manager.is_game_running()
func _on_joe_death(id:int)->void:
	if committed or _pending or transitioning or not _valid():return
	var member:ZB000Base=instance_from_id(id) as ZB000Base
	if not is_instance_valid(member) or not member.is_death or not member.forced_defeat_source.is_empty():return
	if _begin_transition(member):
		print("JOHN_PHASE2_TRIGGER joe_dead=",member.get_instance_id()," john=",boss.get_instance_id()," hp=",boss.hp_component.curr_hp)

## [param hp] 是原生结算后的约翰生命；[param _drop] 不参与阶段判定。
func _on_half_health_loss(hp: int, _drop: bool) -> void:
	if _damage_lease.reached_half_health_gate(hp) and _begin_transition():
		print("JOHN_PHASE2_TRIGGER half_health john=", boss.get_instance_id(), " hp=", hp)

## 在同一伤害回调内取得转场保护。[param peer] 仅在兄弟模式传入真实死亡的角色。
func _begin_transition(peer: ZB000Base = null) -> bool:
	if committed or _pending or transitioning or not _valid():
		return false
	_pending = true
	transitioning = true
	_damage_lease.acquire(boss, peer)
	BattlePause.acquire(game, self)
	if is_instance_valid(runtime):runtime.call("suspend_for_phase")
	p.stop();p.set_process(false)
	if is_instance_valid(peer):
		_focus.bind(boss, peer, p)
	_prepare()
	return true

func _process(_delta:float)->void:
	_focus.advance(_delta)
	if not _valid():
		if _pending or transitioning:_cancel()
		return
	if _restored_clock>=0.:
		var clock:float=_restored_clock;_restored_clock=-1.
		var recover:bool=_restore_recovery_pending;_restore_recovery_pending=false
		_restore_live(clock,recover)
	if _bank==null:
		if _pending:_prepare()
		else:return
	if _bank==null:
		_fail_preparation();return
	var status:int=_bank.poll()
	if status==ResourceLoader.THREAD_LOAD_FAILED:
		_bank.stop();_bank=null
		if _pending:_fail_preparation()
		return
	if status!=ResourceLoader.THREAD_LOAD_LOADED or not _pending:return
	if _joe!=null and is_instance_valid(_joe.get_ref()):return
	if _focus._active:return
	var work: PrepBudget.FrameWork = PrepBudget.current(game) # 本局镜头装配账本。
	if PrepBudget.allowance(work, &"john_phase_assembly") <= 0: return
	var started: int = Time.get_ticks_usec() # 真实构造峰值。
	_pending=false
	_cine=Cinematic.new();_cine.name=&"JohnPhaseTwoCinematic";add_child(_cine)
	_cine.committed.connect(_commit)
	_cine.finished.connect(_handover)
	_cine.cancelled.connect(_on_cine_cancelled)
	var ready:Preparation=_bank;_bank=null
	var bound: bool = _cine.begin(boss,ready) # 不延后已经进入时间轴的事件。
	PrepBudget.charge(work, started)
	if not bound:
		ready.stop();_cine.queue_free();_cine=null;_fail_preparation();return
	_start_count+=1
func _on_cine_cancelled()->void:
	var failed:bool=is_instance_valid(_cine) and _cine.preparation_failed
	_cine=null;_cancel()
	if failed:_fail_preparation()
func _commit()->void:
	if committed or not _valid():return
	committed=true
	boss.call("commit_enraged_phase", true)
	print("JOHN_PHASE2_COMMITTED lane=",boss.lane," hp=",boss.hp_component.curr_hp," starts=",_start_count)
func _handover()->void:
	_cine=null
	if not _valid():return
	_commit();transitioning=false
	p.set_process(true)
	if p._lifecycle.idle_ready:p._start_idle()
	_install_persistent(Cinematic.HANDOVER)
	DamageLease.recover_health_floor(boss, game)
	_damage_lease.release_half_health_gate()
	_damage_lease.release();BattlePause.release(game,self)
	if is_instance_valid(runtime):runtime.call("resume_after_phase")
	print("JOHN_PHASE2_NATIVE_HANDOVER lane=",boss.lane," body_visible=",p.visible," native_scheduler=",is_instance_valid(runtime))
func _install_persistent(clock:float)->void:
	if is_instance_valid(_persistent):return
	_persistent=Persistent.new();_persistent.name=&"JohnPhaseTwoOverload";boss.add_child(_persistent);_persistent.bind(boss,clock)
func _fail_preparation()->void:
	push_error("John approved phase-II resource preparation failed")
	_pending=false;transitioning=false
	if _valid():_restore_live(Cinematic.HANDOVER,true)
func _on_death()->void:
	_dead=true;_cancel()
func _cancel()->void:
	_damage_lease.release();BattlePause.release(game,self)
	_focus.cleanup()
	_pending=false;transitioning=false
	if is_instance_valid(_cine):_cine.request_cancel()
	if _bank!=null:_bank.stop();_bank=null
	if is_instance_valid(_persistent):_persistent.stop();_persistent.queue_free();_persistent=null
	if not _dead and _valid():
		p.show();p.set_process(true)
		if is_instance_valid(runtime):runtime.call("resume_after_phase")
	else:
		_damage_lease.release_half_health_gate()
func save_state()->Dictionary:
	if not committed and not transitioning:return {}
	var clock:float=Cinematic.HANDOVER
	if is_instance_valid(_cine):clock=maxf(clock,_cine.t)
	var service:Node=game.get_node_or_null("FurnaceDirector/JohnPhase2Collapse") if is_instance_valid(game) else null
	if is_instance_valid(service):clock=maxf(clock,float(service.get("t")))
	return {"overloaded":true,"collapse_clock":clock,"recovery_pending":transitioning}
func restore_state(data:Dictionary)->void:
	if bool(data.get("overloaded",false)) and is_instance_valid(game):
		_restore_recovery_pending=bool(data.get("recovery_pending",false))
		_restored_clock=maxf(Cinematic.HANDOVER,float(data.get("collapse_clock",Cinematic.HANDOVER)))
func _restore_live(clock:float,recover_health:bool=false)->void:
	if not _valid():return
	if _bank!=null:_bank.stop();_bank=null
	_pending=false;transitioning=false;committed=true
	boss.call("commit_enraged_phase", false)
	var dest:Vector2=boss.get_default_boss_spawn_position(manager,2)
	if dest.is_finite():
		var world:Vector2=manager.zombie_boss_root.to_global(dest)
		if is_finite(boss.boss_home_x):world.x=boss.boss_home_x
		boss.global_position=world;boss.lane=2;boss.set_boss_depth(2);boss.boss_target_lane=-1
		boss.signal_status_update.emit()
	var director:Node=game.get_node("FurnaceDirector")
	var service:Node=director.get_node_or_null("JohnPhase2Collapse")
	if service==null:
		service=CollapseService.new();service.name=&"JohnPhase2Collapse";director.add_child(service)
		service.configure(game,clock);service.continue_live()
	p.show();p.set_process(true);_install_persistent(clock)
	if recover_health:DamageLease.recover_health_floor(boss, game)
	_damage_lease.release_half_health_gate()
	_damage_lease.release();BattlePause.release(game,self)
	if is_instance_valid(runtime):runtime.call("resume_after_phase")
	print("JOHN_PHASE2_RESTORED lane=",boss.lane," collapse_clock=",clock)
func _exit_tree()->void:
	_damage_lease.release_half_health_gate()
	_damage_lease.release();BattlePause.release(game,self)
	_focus.cleanup()
	if _bank!=null:_bank.stop();_bank=null
	if is_instance_valid(_persistent):_persistent.stop()

