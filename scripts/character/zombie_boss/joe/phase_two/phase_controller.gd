## 乔的熔炉接管。主线监听约翰的真实死亡，单人遭遇监听乔自己的半血门槛。
extends Node
const ROOT="res://scripts/character/zombie_boss/joe/phase_two/"
const Takeover=preload(ROOT+"takeover.gd")
const Authority=preload(ROOT+"authority.gd")
const Focus=preload("res://scripts/character/zombie_boss/shared/furnace_death_focus.gd")
const Batch=preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 复用战场既有准备预算，不额外缓存资源。
const PrepBudget = preload("res://scripts/character/zombie_boss/shared/furnace_preparation_budget.gd")
const Summon=preload("res://scripts/character/zombie_boss/joe/joe_summon_combat.gd")
const ART="res://assets/adventure/zombies/joe/"
## 熔炉四条攻击行各预留一名转场巨人的真实名额。
const TAKEOVER_SUMMON_SLOTS: int = 4
var boss:ZB000Base
var p:Node2D
var game:MainGameManager
var manager:ZombieManager
var runtime:Node
var transitioning:bool=false
var committed:bool=false
var reserved:int=0
var _peer:WeakRef
var _focus:Focus=Focus.new()
## 同伴死亡到原生二阶段交接的同步生命保护。
const DamageLease=preload("res://scripts/character/zombie_boss/shared/furnace_phase_damage_lease.gd")
var _damage_lease:DamageLease=DamageLease.new()
const BattlePause=preload("res://scripts/character/zombie_boss/shared/furnace_cinematic_pause.gd")
var _batch:Batch
var _paths:=PackedStringArray()
var _cine:Takeover
var _authority:Authority
var _pending:bool=false
var _dead:bool=false
var _round:int=-1
var _restore:float=-1.
## 仅未完成的转场存档在恢复为二阶段时领取一次生命补足。
var _restore_recovery_pending:bool=false
var _start_count:int=0
## 在本场绑定 [param host]、[param presentation] 和 [param scheduler]。
## [param enrage_below_half] 为真时使用乔自己的生命门槛。
func bind(host: ZB000Base, presentation: Node2D, scheduler: Node, enrage_below_half: bool = false) -> void:
	boss=host;p=presentation;runtime=scheduler;game=Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(host) or not game.has_node("FurnaceDirector"):
		set_process(false);return
	manager=game.zombie_manager;_round=game.curr_game_round
	boss.signal_character_death.connect(_on_death)
	if enrage_below_half:
		reserved = TAKEOVER_SUMMON_SLOTS
		_damage_lease.hold_half_health_gate(boss.hp_component)
		boss.hp_component.signal_hp_loss.connect(_on_half_health_loss)
	else:
		manager.boss_member_registered.connect(_watch)
		manager.signal_living_bosses_changed.connect(_refresh)
		_refresh()
	set_process(true)
func _refresh()->void:
	if committed or transitioning or not is_instance_valid(manager):return
	for member:ZB000Base in manager.get_living_bosses():_watch(member)
func _watch(member:ZB000Base)->void:
	if committed or transitioning or not is_instance_valid(member):return
	if member.get_script().get_global_name()!=&"ZB008John":return
	if _peer!=null and is_instance_valid(_peer.get_ref()):return
	_peer=weakref(member);reserved=TAKEOVER_SUMMON_SLOTS
	member.signal_character_death.connect(_on_john_death.bind(member.get_instance_id()),CONNECT_ONE_SHOT)
	if member.is_node_ready():_watch_hp(member)
	else:member.ready.connect(_watch_hp.bind(member),CONNECT_ONE_SHOT)
func _watch_hp(member:ZB000Base)->void:
	if is_instance_valid(member) and is_instance_valid(member.hp_component):
		member.hp_component.signal_hp_loss.connect(_hp)
func _hp(hp:int,_drop:bool)->void:
	var member:ZB000Base=_peer.get_ref() as ZB000Base if _peer!=null else null
	if hp>0 and is_instance_valid(member) and hp<=member.hp_component.max_hp*.22:_prepare()
func _prepare()->void:
	if _batch!=null or _dead or committed:return
	_paths.clear()
	for action:StringName in [&"summon",&"voltage"]:
		_paths.append_array(p.get("_body").resource_paths(action))
	_paths.append_array(Summon.resource_paths(Summon.tier_for(game)))
	for path:String in [ART+"voltage.ogg",ART+"summon.ogg",ROOT+"alarm.res",ROOT+"takeover.res",ROOT+"power.res",ROOT+"sweep.res"]:_paths.append(path)
	_batch=Batch.new()
	if _batch.start(_paths)!=OK:_batch.cancel();_batch=null
func _valid()->bool:
	return is_instance_valid(boss) and not boss.is_death and not boss.is_queued_for_deletion() \
		and is_instance_valid(game) and game==Global.main_game and game.curr_game_round==_round \
		and not game.is_queued_for_deletion() and manager.is_game_running()
func _on_john_death(id:int)->void:
	if committed or transitioning or not _valid():return
	var peer:ZB000Base=instance_from_id(id) as ZB000Base
	if not is_instance_valid(peer) or not peer.is_death or not peer.forced_defeat_source.is_empty():return
	if _begin_transition(peer):
		print("JOE_AUTHORITY_TRIGGER john_dead=",id," joe=",boss.get_instance_id()," hp=",boss.hp_component.curr_hp)

## [param hp] 是实际扣血结果，[param _drop] 不参与转场判定。
func _on_half_health_loss(hp: int, _drop: bool) -> void:
	if _damage_lease.reached_half_health_gate(hp) and _begin_transition():
		print("JOE_AUTHORITY_TRIGGER half_health joe=", boss.get_instance_id(), " hp=", hp)

## 同步锁定转场并开始准备。[param peer] 用于兄弟死亡时的视觉焦点和同一炸弹事件。
func _begin_transition(peer: ZB000Base = null) -> bool:
	if committed or transitioning or not _valid():
		return false
	transitioning = true
	_pending = true
	_damage_lease.acquire(boss, peer)
	BattlePause.acquire(game, self)
	runtime.call("suspend_for_phase");p.stop();p.set_process(false)
	if is_instance_valid(peer):
		_focus.bind(boss, peer, p)
	_prepare()
	return true

func _process(delta:float)->void:
	_focus.advance(delta)
	if not _valid():
		if transitioning:_cancel()
		return
	if _restore>=0.:
		var clock:float=_restore;_restore=-1.
		var recover:bool=_restore_recovery_pending;_restore_recovery_pending=false
		_restore_live(clock,recover);return
	var work: PrepBudget.FrameWork = PrepBudget.current(game) # 资源与表现装配统一接纳。
	var batch_status:int=ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
	if _batch!=null:
		batch_status=_batch.poll(work, &"joe_phase_load")
		if batch_status in [ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE]:
			_batch.cancel();_batch=null
			if _pending:_failure()
			return
	if not _pending:return
	if _batch==null:
		_prepare()
		if _batch==null:_failure()
		return
	if batch_status!=ResourceLoader.THREAD_LOAD_LOADED:return
	# The entire registered corpse must have left, including all V6 effects.
	if _peer!=null and is_instance_valid(_peer.get_ref()):return
	if _focus._active:return
	var granted: int = PrepBudget.allowance(work, &"joe_phase_assembly") # 此帧仅一个准备步骤。
	if granted <= 0: return
	var started: int = Time.get_ticks_usec() # 当前原子准备阶段真实耗时。
	if not is_instance_valid(_cine):
		var ready:Dictionary={}
		for path:String in _paths:ready[path]=_batch.get_resource(path)
		_cine=Takeover.new();_cine.name=&"JoeAuthorityCinematic";add_child(_cine)
		_cine.finished.connect(_handover);_cine.cancelled.connect(_cancelled)
		var hold:int=reserved;reserved=0
		var ok:bool=_cine.prepare(boss,p,ready)
		reserved=hold
		PrepBudget.charge(work, started)
		if not ok:_failure()
		return # 初次构造和巨人增量装配绝不挤在同一帧。
	# Consume precisely the native slot reserved for each prepared giant.
	var old:int=int(_cine.summon.driver.metrics.prepared)
	reserved=maxi(0,TAKEOVER_SUMMON_SLOTS-1-old)
	var status:int=_cine.prepare_next(granted)
	PrepBudget.charge(work, started)
	reserved=maxi(0,TAKEOVER_SUMMON_SLOTS-int(_cine.summon.driver.metrics.prepared))
	if status==ResourceLoader.THREAD_LOAD_FAILED:_failure();return
	if status!=ResourceLoader.THREAD_LOAD_LOADED:return
	reserved=0;_pending=false;_start_count+=1
	_cine.begin()
	if _batch!=null:_batch.abandon();_batch=null
func _commit(animated:bool)->void:
	if committed:return
	committed=true;boss.call("commit_enraged_phase",animated)
func _handover()->void:
	if not _valid():_cancel();return
	_authority=_cine.authority;_cine=null
	_commit(true);transitioning=false
	# Keep the native idle breathing phase continuous after cinematic ownership ends.
	p.set("_clock",float(p.get("_body").get("_clock")))
	p.stop();p.set_process(true);_authority.continue_live(Takeover.HANDOVER)
	DamageLease.recover_health_floor(boss, game)
	_damage_lease.release_half_health_gate()
	_damage_lease.release();BattlePause.release(game,self)
	runtime.call("resume_after_phase")
	print("JOE_AUTHORITY_HANDOVER starts=",_start_count," hp=",boss.hp_component.curr_hp)
## 先于死亡信号后续清理同步转移唯一权限。
func take_death_authority()->Node:
	_damage_lease.release_half_health_gate()
	_damage_lease.release();BattlePause.release(game,self)
	_dead=true;_pending=false;transitioning=false;reserved=0;_focus.cleanup()
	if _batch!=null:_batch.cancel();_batch=null
	var result:Node=_authority
	_authority=null
	if is_instance_valid(_cine):
		result=_cine.detach_for_death();_cine=null
	if is_instance_valid(result):result.suspend_for_death()
	return result
func _on_death()->void:
	_dead=true;_cancel()
## 处理演出主动中断。仍在交战时恢复狂暴本体，战场已关闭时撤销全部过渡状态。
func _cancelled() -> void:
	_cine = null
	if not transitioning:
		return
	if _valid():
		_failure()
	else:
		_cancel()

func _cancel()->void:
	_damage_lease.release();BattlePause.release(game,self)
	_pending=false;transitioning=false;reserved=0;_focus.cleanup()
	if _batch!=null:_batch.cancel();_batch=null
	if is_instance_valid(_cine):_cine.abort();_cine=null
	_release_authority()
	if not _dead and _valid():
		p.stop();p.set_process(true);runtime.call("resume_after_phase")
	else:
		_damage_lease.release_half_health_gate()

## 撤回仍归此控制器的应急供电，死亡导演接手后的实例由死亡流程清理。
func _release_authority() -> void:
	if is_instance_valid(_authority) and not _authority.is_queued_for_deletion():
		_authority.stop()
		_authority.queue_free()
	_authority = null

func _failure()->void:
	push_error("Joe approved authority preparation failed")
	_cancel()
	# A failed preparation must not leave the actual Boss frozen forever.
	if _valid():_restore_live(Takeover.HANDOVER,true)
func save_state()->Dictionary:
	if not committed and not transitioning:return {}
	var clock:float=Takeover.HANDOVER
	if is_instance_valid(_authority):clock=maxf(clock,_authority.t)
	return {"authority":true,"clock":clock,"recovery_pending":transitioning}
func restore_state(data:Dictionary)->void:
	if bool(data.get("authority",false)):
		_restore_recovery_pending=bool(data.get("recovery_pending",false))
		_restore=maxf(Takeover.HANDOVER,float(data.get("clock",Takeover.HANDOVER)))
func _restore_live(clock:float,recover_health:bool=false)->void:
	if not _valid():return
	reserved=0;_pending=false;transitioning=false;_commit(false)
	p.stop();p.set_process(true)
	var furnace:Node=game.get_node("FurnaceDirector")
	_authority=Authority.new();_authority.name=&"JoeEmergencyAuthority";furnace.add_child(_authority);_authority.setup(boss,p)
	_authority.bind({},load(ROOT+"alarm.res"),clock);_authority.sample(clock);_authority.continue_live(clock)
	if recover_health:DamageLease.recover_health_floor(boss, game)
	_damage_lease.release_half_health_gate()
	_damage_lease.release();BattlePause.release(game,self)
	runtime.call("resume_after_phase")
	print("JOE_AUTHORITY_RESTORED clock=",clock)
func _exit_tree()->void:
	_damage_lease.release_half_health_gate()
	_damage_lease.release();BattlePause.release(game,self)
	_focus.cleanup()
	if _batch!=null:_batch.cancel();_batch=null
	_release_authority()

