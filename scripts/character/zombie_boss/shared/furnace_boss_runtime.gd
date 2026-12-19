## 两名熔炉僵王共用的本地调度；登记、受击、胜负仍由原生管理器负责。
extends Node
class_name FurnaceBossRuntime

## 主线熔炉数值表；非主线保持原生技能。
const MainlineBalance = preload("res://scripts/character/zombie_boss/shared/furnace_mainline_balance.gd")

## 同一战场只创建一个独立援军预算。
const Reinforcements = preload("res://scripts/character/zombie_boss/shared/furnace_boss_reinforcements.gd")
## 同场唯一混音租约，死亡和离场只撤回自己的播放器。
const BossAudio = preload("res://scripts/character/zombie_boss/shared/furnace_boss_audio.gd")
const BattlePause=preload("res://scripts/character/zombie_boss/shared/furnace_cinematic_pause.gd")
## 非主线每次完整动作结束后的游戏秒数，初次登场也保留同样的观察窗口。
const COOLDOWN: float = 4.0
## 双人配合按首招的原动作秒数接招。第一个组合固定开场，之后不连续重复。
const COMBOS: Array[Dictionary] = [
	# 屏障第 16.5 秒破碎，弹幕约在第 13.7 至 19.3 秒扫射。
	{"john_first": false, "lead": &"boundary", "reply": &"barrage", "delay": 3.8},
	# 震击第 9.42 秒引燃全场，第四名巨人落地需 2.54 秒，给玩家约两秒拦截。
	{"john_first": true, "lead": &"earthbreaker", "reply": &"summon", "delay": 9.42 - 2.54 - 2.0},
	# 先吸收阳光再砸击，落地后还留约六秒的补种压力。
	{"john_first": false, "lead": &"stellar", "reply": &"stomp", "delay": 6.0},
]
## 准备失败的独立重试间隔，不伪装成一次技能完成。
const FAILURE_RETRY: float = 2.0
## 当前真实角色，不持有另一场战斗的实例。
var _boss: ZB000Base
## 唯一动作时钟与完成信号的提供者。
var _presentation: Node
## 角色所属战场的登记器。
var _manager: ZombieManager
## 已验证的角色动作目录。
var _actions: Array[StringName] = []
## 主线熔炉由约翰抽取组合，独存或其他模式各自抽招。
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## 仅主线噩梦的两名正式成员互相登记，离场或转阶段时解除。
var _partner: FurnaceBossRuntime
## 约翰负责检查组合进度，乔保留自己的冷却与动作生命周期。
var _is_john: bool = false
## 最近一次被接纳的组合，负一表示尚未开场。
var _combo: int = -1
## 主招已接纳，等待其真实动作时钟到达接招点。
var _waiting_reply: bool = false
## 狂暴后实际开始的上一招，空值表示还没有完成首次起手。
var _last_solo_action: StringName = &""
## 剩余冷却；accepted/preparing期间不递减。
var cooldown_remaining: float = COOLDOWN
## 从接纳请求直到完成/失败保持为真。
var busy: bool = false
## 实际接纳请求数，供真实战斗验收读取。
var accepted_actions: int = 0
## 收到完整动作完成信号的次数。
var completed_actions: int = 0
## 准备失败计数，与正常完成严格分开。
var failed_actions: int = 0
## 冷却开启的处理帧，该帧的时间属于刚结束的动作。
var _cooldown_frame: int = -1
## 生命周期停止后不再重试或创建死亡补间。
var _stopped: bool = false
## 转场演出接管本体时禁止自动发起新动作。
var _phase_suspended: bool = false

## [param battle] 为本次战斗，[param host] 为已死亡的原生僵王。只有正式遭遇的最终成员可接管终场。
static func ends_battle(battle:MainGameManager,host:ZB000Base)->bool:
	if not is_instance_valid(battle) or not is_instance_valid(host) or not host.is_death:return false
	var manager:ZombieManager=battle.zombie_manager # 复用本轮的登记及失败判定。
	if not manager.allows_boss_defeat_presentation(host) or not manager.get_living_bosses().is_empty():return false
	if battle.curr_game_round!=battle.game_para.game_round:return false
	if battle.game_para.win_on_boss_death and battle.main_game_progress==MainGameManager.E_MainGameProgress.GAME_OVER:
		return true
	if not is_instance_valid(battle.adventure_runtime):
		return false
	var encounter: AdventureBossEncounter = battle.adventure_runtime.boss_runtime # 仅检查仍由当前遭遇持有的原生角色。
	if not is_instance_valid(encounter) or not encounter.active or encounter.boss != host:
		return false
	var policy: BattleModePolicy = battle.game_para.battle_policy # 独立模式可显式启用熔炉终场。
	if policy != null and policy.uses_terminal_boss_presentation():
		return encounter.config.require_defeat
	if not AdventureSession.owns_battle(battle.game_para) or AdventureSession.active_stage_number!=AdventureStageRegistry.JOHN_FURNACE:
		return false
	return manager.is_end_wave

## [param boss] 必须已由所属Manager登记；[param presentation] 提供原动作信号。
## [param actions] 是该角色四招名称；展示实例返回null，不补造登记或血量。
static func install(boss: ZB000Base, presentation: Node, actions: Array[StringName]) -> Node:
	if not is_instance_valid(boss) or boss.character_init_type != Character000Base.E_CharacterInitType.IsNorm:
		return null
	var game: Node = boss.get_parent() # 只沿本角色祖先找战场，避免读取切关中的全局指针。
	while game != null and not game is MainGameManager:
		game = game.get_parent()
	if game == null or not is_instance_valid(presentation) or actions.is_empty(): return null
	var manager: ZombieManager = (game as MainGameManager).zombie_manager # 已有权威登记器。
	if not is_instance_valid(manager) or not manager.get_living_bosses().has(boss): return null
	var prior: Node = boss.get_node_or_null(^"FurnaceBossRuntime") # 重复安装不能启动第二套AI。
	if prior != null: return prior
	if not presentation.has_signal(&"action_started") or not presentation.has_signal(&"action_finished"):
		push_error("熔炉僵王缺少动作生命周期信号。")
		return null
	var runtime: FurnaceBossRuntime = FurnaceBossRuntime.new() # 唯一随本体释放的调度节点。
	runtime.name = &"FurnaceBossRuntime"
	runtime._boss = boss; runtime._presentation = presentation; runtime._manager = manager
	runtime._actions.assign(actions)
	boss.add_child(runtime)
	return runtime

## 只订阅现有时钟，不在调度器中制造动作时长或关键帧。
func _ready() -> void:
	_rng.randomize()
	if MainlineBalance.active(_manager.main_game):
		_is_john = _boss.get_script().get_global_name() == &"ZB008John"
		_link_partner()
	cooldown_remaining = _action_cooldown()
	_cooldown_frame = Engine.get_process_frames()
	_presentation.connect(&"action_started", _on_started)
	_presentation.connect(&"action_finished", _on_finished)
	if _presentation.has_signal(&"action_failed"):
		_presentation.connect(&"action_failed", _on_failed)
	_boss.signal_character_death.connect(_on_death)
	var support: Node = _manager.get_node_or_null(^"FurnaceBossReinforcements") # 两Boss共用同一预算与资源准备。
	if support == null:
		support = Reinforcements.new()
		support.name = &"FurnaceBossReinforcements"
		_manager.add_child(support)
		support.call("configure", _manager)
	support.call("track", _boss)
	BossAudio.install(_manager, _boss, _presentation)

## [param delta] 是随场景暂停的游戏秒数；准备和演出期间完全暂停冷却。
func _process(delta: float) -> void:
	if _stopped or _phase_suspended: return
	if not is_instance_valid(_boss) or _boss.is_death or _boss.is_queued_for_deletion():
		_stop(); return
	if not is_instance_valid(_manager) or not _manager.is_game_running():
		_stop(); return
	if busy and is_instance_valid(_partner) and _presentation.get("action") == &"idle":
		# 外部直接取消动作时没有完整结束信号，避免双方一直等待已经撤销的首招。
		busy = false
		cooldown_remaining = FAILURE_RETRY
		_cooldown_frame = Engine.get_process_frames()
	if not busy and _presentation.get("action") == &"idle" and _cooldown_frame != Engine.get_process_frames():
		cooldown_remaining = maxf(0.0, cooldown_remaining - delta)
	if is_instance_valid(_partner):
		if _is_john:
			_advance_pair(_partner)
		return
	if _can_request():
		_request(_pick_action())

## 后入树的角色与同场另一名兄弟配对，不跨战场保存状态。
func _link_partner() -> void:
	var sibling: CharacterRegistry.ZombieBossType = CharacterRegistry.ZombieBossType.ZB009Joe if _is_john else CharacterRegistry.ZombieBossType.ZB008John # 同场另一名兄弟的登记类型。
	var member: ZB000Base = _manager.get_living_boss_of_type(sibling) # 登记时双方的入树顺序不限。
	if member == null or member == _boss or member.boss_phase >= 2 or _boss.boss_phase >= 2:
		return
	var peer: FurnaceBossRuntime = member.get_node_or_null(^"FurnaceBossRuntime") as FurnaceBossRuntime # 仅复用已初始化的调度器。
	if peer == null or peer._stopped or peer._phase_suspended or is_instance_valid(peer._partner):
		return
	_partner = peer
	peer._partner = self

## 同步撤销双方尚未发出的接招，转场后的狂暴行动不继承双人状态。
func _unlink_partner() -> void:
	if is_instance_valid(_partner):
		_partner._partner = null
		_partner._waiting_reply = false
	_partner = null
	_waiting_reply = false

## 双方都必须使用各自的待机、冷却及暂停门禁，不能由同伴强行中断当前动作。
func _can_request() -> bool:
	return not _stopped and not _phase_suspended and is_processing() and not busy \
		and cooldown_remaining <= 0.0 and _presentation.get("action") == &"idle" \
		and is_instance_valid(_boss) and not _boss.is_death and not _boss.is_queued_for_deletion()

## 仅约翰调用。读取 [param joe] 和本体的原动作时钟，资源准备时间不计入招式间隔。
func _advance_pair(joe: FurnaceBossRuntime) -> void:
	var index: int = _combo # 等待接招期间始终读取同一组。
	if not _waiting_reply:
		# 乔先完成入场，开场护盾可在约翰收势时准备。后续等两人都结束冷却。
		if not joe._can_request() or (_combo >= 0 and not _can_request()):
			return
		index = 0 if _combo < 0 else (_combo + _rng.randi_range(1, COMBOS.size() - 1)) % COMBOS.size()
	var plan: Dictionary = COMBOS[index] # 只读本轮首招、接招与时差。
	var leader: FurnaceBossRuntime = self if plan.john_first else joe # 首招使用本人的动作轨道。
	if not _waiting_reply:
		if leader._request(plan.lead):
			_combo = index
			_waiting_reply = true
		return
	if not leader.busy or leader._presentation.get("action") != plan.lead:
		_waiting_reply = false # 首招失败或中断时不补发孤立的接招。
		return
	var follower: FurnaceBossRuntime = joe if plan.john_first else self # 接招方也须完成自己的冷却。
	if float(leader._presentation.get("elapsed")) >= plan.delay and follower._can_request():
		_waiting_reply = false
		follower._request(plan.reply)

## 主线独存优先反扑，乔不能连续开盾。其他模式保留完整的随机技能池。
func _pick_action() -> StringName:
	var pool: Array[StringName] = _actions # 仅排除上一招时复制候选表。
	if _boss.boss_phase >= 2 and MainlineBalance.active(_manager.main_game):
		if _last_solo_action.is_empty():
			return &"barrage" if _is_john else &"voltage"
		if _last_solo_action == &"boundary":
			pool = _actions.duplicate()
			pool.erase(&"boundary")
	return pool[_rng.randi_range(0, pool.size() - 1)]

## 只向本体提交 [param request]，接纳后由真实动作信号结束，拒绝时独立退避。
func _request(request: StringName) -> bool:
	busy = true # 同步action_started回调也看到已接纳中的状态。
	if bool(_boss.call("play_action", request)):
		accepted_actions += 1
		return true
	busy = false
	cooldown_remaining = FAILURE_RETRY
	return false

## 由转场接管当前角色，双方停止准备组合。
func suspend_for_phase()->void:
	if _stopped:return
	_unlink_partner()
	_phase_suspended=true;busy=true;set_process(false)

## 演出交还或恢复狂暴存档时，从当前阶段冷却开始行动。
func resume_after_phase()->void:
	if _stopped:return
	if _boss.boss_phase >= 2:
		_unlink_partner()
	_phase_suspended=false;busy=false;cooldown_remaining=_action_cooldown()
	_cooldown_frame=Engine.get_process_frames();set_process(true)

## 返回当前战场与阶段的原生技能冷却，不改动调度状态机。
func _action_cooldown() -> float:
	if MainlineBalance.active(_manager.main_game):
		return MainlineBalance.SOLO_COOLDOWN if _boss.boss_phase >= 2 else MainlineBalance.PAIR_COOLDOWN
	return COOLDOWN

## [param action] 真实起手后才记入狂暴顺序，入场和准备失败不消耗首招。
func _on_started(action: StringName) -> void:
	if _stopped or action == &"entrance":
		return
	busy = true
	if _boss.boss_phase >= 2:
		_last_solo_action = action
	if action == &"earthbreaker" and _waiting_reply and is_instance_valid(_partner):
		_partner._boss.call("prepare_action", &"summon") # 蓄力期间分帧准备巨人，到接招点才播放。

## 只有完整动作的 [param action] 完成信号才能开启当前模式和阶段的冷却。
func _on_finished(action: StringName) -> void:
	if _stopped or action == &"entrance": return
	completed_actions += 1; busy = false; cooldown_remaining = _action_cooldown()
	_cooldown_frame = Engine.get_process_frames()

## [param _action] 准备失败独立计数，有限退避后再请求，不占完成次数。
func _on_failed(_action: StringName) -> void:
	if _stopped: return
	failed_actions += 1; busy = false; cooldown_remaining = FAILURE_RETRY
	_cooldown_frame = Engine.get_process_frames()

## 原生死亡已完成扣数；仅停止当招并保持身体一秒淡出，之后请求原生奖杯。
func _on_death() -> void:
	if _stopped: return
	# Capture the active source before stop() releases native pose/skill resources.
	var custom:bool=false
	if is_instance_valid(_boss) and _boss.has_method("begin_furnace_death"):
		custom=bool(_boss.call("begin_furnace_death",_presentation))
	_stop()
	if custom:
		# Hold through the actual death, including the resource preparation tail.
		BattlePause.acquire(_manager.main_game,self)
		return
	if not is_instance_valid(_boss) or _boss.is_queued_for_deletion(): return
	var fade: Tween = _boss.create_tween() # 随场景暂停和本体释放自动取消。
	fade.tween_property(_boss, "modulate:a", 0.0, 1.0)
	fade.tween_callback(_finish_death)

## 结算请求经过Manager原有全部Boss与阶段检查，不直接生成奖励。
func _finish_death() -> void:
	if not is_instance_valid(_boss) or _boss.is_queued_for_deletion() or not _boss.is_death: return
	_boss.request_trophy()
	_boss.queue_free()

## 仅撤回本角色调度和演出；普通援军已登记后继续由原生战场清理。
func _stop() -> void:
	if _stopped: return
	_unlink_partner()
	_stopped = true; busy = false; set_process(false)
	if is_instance_valid(_presentation):
		if _presentation.has_method(&"stop"): _presentation.call(&"stop")
		_presentation.process_mode = Node.PROCESS_MODE_DISABLED
	if is_instance_valid(_manager):
		var support: Node = _manager.get_node_or_null(^"FurnaceBossReinforcements") # 停止时立即撤回自己的资格。
		if support != null and is_instance_valid(_boss): support.call("untrack", _boss.get_instance_id())
		var audio: Node = _manager.get_node_or_null(^"FurnaceBossAudio") # 及时撤回音量租约，不等待一秒死亡淡出。
		if audio != null and is_instance_valid(_boss): audio.call("untrack", _boss.get_instance_id())

## 直接离场、切关与正常死亡共享清理，不保留跨战斗引用。
func _exit_tree() -> void:
	_stop()
	if is_instance_valid(_manager):BattlePause.release(_manager.main_game,self)
	_boss = null; _presentation = null; _manager = null; _actions.clear()
