## 房间结算/中断计时桥；只保留当前检查点身份，不引用离场UI或重复生成遭遇。
extends RefCounted
class_name RiftRunBattleBridge

## 只在原生切场受理后写入、目标桌第一次渲染时消费的牌姿。
const RETURN_VISUAL := &"rift_battle_return_visual"
## 只在抵达层末签署时预取这组纸张和近场声音。
const TrialChoice := preload("res://scripts/rift/ui/production/rift_trial_choice_desk.gd")
## 待领取等级时才准备实际的印纸。
const LevelChoice := preload("res://scripts/rift/ui/production/rift_level_choice_desk.gd")
## 共用桌面转手期间的相纸保留层。
const DeskPhoto := preload("res://scripts/rift/ui/production/rift_desk_photo_transfer.gd")

## 原Run仓库、稳定身份、当前CAS版本。
var _repository: RiftRunRepository
var _id: String
var _revision: int
## 仅在仓库确认持久化后发布。重试复用同一冻结战果。
var _receipt: Dictionary = {}
## 已落盘的战果或主动结束决定的返回阶段。空值表示只中断了战斗。
var _next_phase: String = ""

## [param phase] 已提交的下一阶段。各实体桌接住同一张战果相纸。
static func returns_to_desk(phase: String) -> bool:
	return phase in [RiftRunState.ROUTE,RiftRunState.LEVEL,RiftRunState.FLOOR,RiftRunState.FINISHED]

## [param tree] 同一场景树，[param state] 目标已读回的检查点。每次切场只消费一次，其他局不接牌。
static func take_return_visual(tree: SceneTree,state: RiftRunState) -> Dictionary:
	if not tree.has_meta(RETURN_VISUAL):
		return {}
	var entry: Dictionary = tree.get_meta(RETURN_VISUAL) # 仅值类型，不持有旧战场节点。
	tree.remove_meta(RETURN_VISUAL)
	if str(entry.id)!=str(state.data.run_id) or int(entry.revision)!=int(state.data.revision):
		return {}
	return entry.visual

## [param repository] 档案仓库，[param state] 当前已提交房间。
func _init(repository: RiftRunRepository,state: RiftRunState) -> void:
	_repository=repository
	_id=str(state.data.run_id)
	_revision=int(state.data.revision)

## [param victory]、[param build]、[param affix_sun]、[param classic_rewards] 原战果，[param facts] 真实统计。
func settle(victory: bool,build: Dictionary,affix_sun: int,classic_rewards: Dictionary,facts: Dictionary) -> bool:
	# 首次时间观测失败时保留原战果；恢复后只冻结一次有效时刻。
	if int(facts.get("ended_at", -1)) <= 0:
		facts["ended_at"] = GameTimeService.now_unix_seconds()
	if int(facts.ended_at) <= 0:
		return false
	var record: RiftBattleReceipt = RiftBattleReceipt.new() # 失败候选的奖励不会被展示。
	var next: RiftRunState=_repository.transact(_id,_revision,RiftRunFlow.settle_battle.bind(victory,build,affix_sun,classic_rewards,facts,record),0,int(facts.ended_at))
	if next==null:
		return false
	_revision=int(next.data.revision)
	_receipt = record.committed(next)
	if RiftEventJourney.pending_rewind(next):
		_receipt["legacy"]="战败尚未扣除容错。返回遭遇桌选择回溯或接受失败。"
	_next_phase = str(next.data.phase)
	return true

## 按已保存成绩主动结束旅程，合并当前战场用时。返回是否已保存终局回执。
func retire() -> bool:
	if not is_formal() or not is_instance_valid(_clock) or not _clock.is_active():
		return false
	# 先冻结时钟，落盘后的离场请求不再追加用时。
	stop()
	var elapsed: int = _clock.elapsed() # 截至确认时尚未保存的前台毫秒。
	var next: RiftRunState = _repository.transact(_id, _revision, RiftRunFlow.retire, elapsed) # 终局与奖励沿原仓库一次保存。
	if next == null:
		_resume_clock()
		return false
	_revision = int(next.data.revision)
	_next_phase = str(next.data.phase)
	_clock.acknowledge(elapsed)
	return true

## [param elapsed_ms] 中断战斗回退前仅保存时长，不扣容错或发奖励。
func checkpoint(elapsed_ms: int) -> bool:
	if elapsed_ms<=0:
		return true
	var next: RiftRunState=_repository.transact(_id,_revision,RiftRunStatistics.add_time.bind(elapsed_ms))
	if next==null:
		return false
	_revision=int(next.data.revision)
	return true

## 本场唯一前台计时节点，随战场释放。
var _clock: RiftRunClock

## [param host] 已初始化的本场运行时。
func attach(host: Node) -> void:
	_clock=RiftRunClock.new()
	host.add_child(_clock)
	_clock.checkpoint_requested.connect(_save_on_pause)
	_clock.set_active(true)

## 终局停止累计。
func stop() -> void:
	if is_instance_valid(_clock):
		_clock.set_active(false)

## [param statistics] 真实战果；已停止时钟提供固定耗时。
func facts(statistics: RiftBattleStatistics) -> Dictionary:
	var result: Dictionary=statistics.facts(_clock.elapsed()) # 真实战果第一次确认时冻结UTC秒。
	result["ended_at"]=GameTimeService.now_unix_seconds()
	return result

## [param pending] 唯一冻结结算快照；成功才确认已保存时间。
func submit(pending: Dictionary) -> bool:
	if not settle(pending.victory,pending.build,int(pending.affix_sun),pending.classic_rewards,pending.facts):
		return false
	_clock.acknowledge(int(pending.facts.elapsed_ms))
	return true

## 正常中断或后台保存前合并耗时，不提交战果。
func checkpoint_clock() -> bool:
	if not is_instance_valid(_clock):
		return true
	var elapsed: int=_clock.elapsed() # 尚未提交的前台毫秒。
	if not checkpoint(elapsed):
		return false
	_clock.acknowledge(elapsed)
	return true

## 应用后台保存失败保留未确认时长，恢复后可再提交。
func _save_on_pause() -> void:
	if is_instance_valid(_clock) and _clock.is_active() and not checkpoint_clock():
		push_warning("Rift time checkpoint deferred")

## [param transition] 原生切场器，[param scene] 返回目标，[param visual] 战果退场姿态。保存成功才请求离场。
func leave(transition: Node,scene: String,visual: Dictionary={}) -> bool:
	if not checkpoint_clock():
		return false
	var running: bool=is_instance_valid(_clock) and _clock.is_active() # 只有未结束的中断战斗才恢复计时。
	var phase: String = _next_phase # 仅凭成功保存的阶段决定要交接的纸件。
	var to_play: bool = is_formal() and scene==RiftModeAccess.PLAY_SCENE # 原生桌面只接正式存档。
	var arrival: Dictionary = {} # 选关、领奖、签契与终局都使用同一张战果相纸。
	if to_play and returns_to_desk(phase) and not visual.is_empty():
		arrival = {"id":_id,"revision":_revision,"visual":visual}
	var dependencies: PackedStringArray=RiftModeAccess.dependencies() if is_formal() else PackedStringArray() # 保留原入口准备，终局的纸件也趁遮幕就绪。
	if to_play:
		match phase:
			RiftRunState.FINISHED:
				dependencies.append_array(RiftFinalView.presentation_paths())
			RiftRunState.FLOOR:
				dependencies.append_array(TrialChoice.arrival_resources())
			RiftRunState.LEVEL:
				var snapshot: RiftRunState = _repository.current() # 只读取权威快照中的冻结候选纸料。
				if LevelChoice.accepts(snapshot):
					dependencies.append_array(LevelChoice.arrival_resources(snapshot))
	var accepted: bool=transition.change_scene(scene,_enter_return.bind(transition.get_tree(),arrival),dependencies) # 同一切场器仍独占状态。
	if accepted and not arrival.is_empty() and phase in [RiftRunState.LEVEL,RiftRunState.FLOOR] and transition is CanvasLayer:
		var transfer := DeskPhoto.new() # 两张同材质暂挂到目标揭幕，未改动切场输入与超时规则。
		transition.get_tree().root.add_child(transfer)
		transfer.start(transition,visual)
	if accepted and running:
		stop()
		transition.transition_failed.connect(_resume_clock,CONNECT_ONE_SHOT)
	return accepted


## [param tree] 目标即将入树的同一场景树，[param arrival] 本次真实切场的临时牌姿。
## 原生异步切场已接受时才设置一次性元数据，同时解除战斗暂停。
static func _enter_return(tree: SceneTree,arrival: Dictionary) -> void:
	TreePauseManager.end_tree_pause_clear_all_pause_factors()
	if not arrival.is_empty() and is_instance_valid(tree):
		tree.set_meta(RETURN_VISUAL,arrival)
## 原生切场失败后仅恢复未结束战斗的计时。
func _resume_clock() -> void:
	if is_instance_valid(_clock) and _repository.is_bound():
		_clock.set_active(true)

## 正式战斗只由当前档案的正式仓库授权。
func is_formal() -> bool:
	return _repository.is_formal()

## 已成功持久化的物品、经济及生命回执。视图获得独立副本。
func battle_receipt() -> Dictionary:
	return _receipt.duplicate(true)

## 旧文案接口使用同一份已提交记录。
func result_message() -> String:
	if _receipt.is_empty():
		return ""
	if not bool(_receipt.victory):
		if _receipt.get("next_phase","")==RiftRunState.ROOM and not str(_receipt.get("legacy","")).is_empty():
			return "战败 · 等待回溯决定"
		return "旅途终结" if bool(_receipt.terminal) else "失败 · 生命 -%d" % (int(_receipt.lives_before) - int(_receipt.lives_after))
	return "胜利 · 阳光 %+d · 经验 +%d" % [int(_receipt.sun), int(_receipt.xp)]
