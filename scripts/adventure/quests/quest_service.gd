## 任务规则和领奖事务。玩法仅上报事实；UI 读取投影，所有写入由调用方统一保存。
extends RefCounted
class_name AdventureQuestService

## 激活条件和任务依赖。
const Progress = preload("res://scripts/adventure/quests/quest_progress.gd")
## 可靠存档证据补认。
const History = preload("res://scripts/adventure/quests/quest_history.gd")
## 列表投影与可领取提示共用发行门槛。
const Display = preload("res://scripts/adventure/quests/quest_rows.gd")
## 独立书目资格和追加包。
const Rewards = preload("res://scripts/adventure/quests/quest_reward_plan.gd")
## 带回滚的单次同步保存。
const Transaction = preload("res://scripts/adventure/quests/quest_reward_transaction.gd")

## 同步领奖期间阻止资产变化信号引起重入；调用结束即释放，不写入存档。
static var _claiming := false

## 统一经济日（固定 UTC+8）；日界先持久化时钟锚，失败返回空串。
static func today() -> String:
	return GameTimeService.period_day()

## 日常领奖/交易前确认时钟锚，失败不退回墙钟。
static func checkpoint_today() -> String:
	return GameTimeService.date_at(GameTimeService.checkpoint_unix_seconds())

## 查询 [param id] 是否已完成；领奖后的任务仍满足前置条件。
static func completed(state: AdventureState, id: String) -> bool:
	return Progress.completed(state, id)

## 查询 [param state] 中 [param id] 的奖励是否已成功提交；完成不等同领奖。
static func claimed(state: AdventureState, id: String) -> bool:
	return Progress.claimed(state, id)

## 查询 [param state] 的任务入口是否已由首关进度或修改器开放。
static func quests_unlocked(state: AdventureState) -> bool:
	return state.facilities_unlocked_by_cheat or completed(state, "first_expedition") or AdventureStageCatalog.is_cleared(
		state, &"zombie_island.lawn", StagePhaseDefinition.Kind.NORMAL)

## 查询 [param state] 是否存在当前周期可领取奖励；调用方先同步日常周期。
static func has_claimable(state: AdventureState) -> bool:
	return Display.has_claimable(state)

## 判断 [param task] 对 [param state] 的生效条件；玩法可用性独立于等级与前置任务的组合条件。
## 等级与前置任务默认全部满足，any 模式仅需满足其中一项。
static func eligible(state: AdventureState, task: Dictionary) -> bool:
	return Progress.eligible(state, task)

## 在 [param day] 刷新周期并按前置依赖收敛生效状态；返回是否修改了存档数据。
## 收集任务分别记录已找到的物品；历史通关补记须显式启用 accept_history。
static func synchronize(state: AdventureState, day: String) -> bool:
	return Progress.synchronize(state, day)

## 接收 [param event]、[param target]，按 [param day] 计入当时已生效的任务；自身不写磁盘。
## [param played_plants] 为本次获胜阶段中实际使用的植物卡物种；其他事件留空。
## 同一次事件完成前置后，后继任务从下一次事件开始计数，允许补记的历史目标仍可在同步时完成。
static func record_event(state: AdventureState, event: String, target: String, day: String,
		played_plants: PackedInt32Array = PackedInt32Array()) -> bool:
	return Progress.record_event(state, event, target, day, played_plants)

## 将真实战斗击杀计入 [param state] 的「横扫千军」，有进度或周期变化时返回 true。
## [param day] 为已确认的经济日；同日连杀直接更新计数，失败不修改日常。
static func record_zombie_defeat(state: AdventureState, day: String) -> bool:
	return Progress.record_zombie_defeat(state, day)

## 为 [param state] 在经济日 [param day] 的一次正式入场扣除双倍次数，成功时返回 true。
## 只由新一局调用。胜场和领奖状态不影响剩余额度，时钟不可用或回拨时不扣次也不加成。
static func consume_daily_double_battle(state: AdventureState, day: String) -> bool:
	if state == null or day.is_empty() or day < state.quests.day:
		return false
	var task: Dictionary = AdventureQuestCatalog.DAILY_ASCENT # 双倍额度和任务胜场共用同一周期。
	if day != state.quests.day or state.quests.records.get(task.id, {}).get("period", "") != day:
		Progress.synchronize(state, day)
	var record: Dictionary = state.quests.records.get(task.id, {}) # 日常刷新时整条替换，旧档首次入场也能使用。
	var used := int(record.get("double_battles_used", 0)) # 仅记录已消耗的名额，满额后不再写入。
	if record.get("period", "") != day or used >= int(task.double_battles):
		return false
	record["double_battles_used"] = used + 1
	return true

## 返回 [param feature] 是否已由 [param state] 的任务、剧情或修改器开放。
static func feature_unlocked(state: AdventureState, feature: String) -> bool:
	return Progress.feature_unlocked(state, feature)

## 生成窗口显示数据；[param state] 已由外部同步周期，查询不会修改状态。
static func rows(state: AdventureState) -> Array[Dictionary]:
	return Display.rows(state)

## 通过 [param persist] 同时保存 [param id] 在 [param period] 的普通奖励与待领的 [param book_id]。
## 成功返回空字符串，失败返回可显示的原因。
## [param state]、[param inventory] 和 [param wallet] 必须属于同一档案。[param day] 为当前自然日。
## [param force] 仅供修改器强制发放固定奖励，仍按当前周期防止重复领取。
static func claim(state: AdventureState, inventory: AdventureInventoryService, wallet: GlobalGameState,
		persist: Callable, id: String, period: String, day: String, force: bool = false, book_id: String = "") -> String:
	if _claiming:
		return "正在领取奖励，请稍候。"
	_claiming = true
	var issue := Transaction.claim(state, inventory, wallet, persist, id, period, day, force, book_id) # 同步事务无 await。
	_claiming = false
	return issue

## [param state] 的已加载成长事实和主档 [param ladder_checkpoint]、[param rift_checkpoint] 可分别补认。
## 这里只同步模式；不写盘，不采用其他玩家的全局检查点。
static func observe_modes(state: AdventureState, ladder_checkpoint: Dictionary, rift_checkpoint: Dictionary) -> bool:
	return state != null and History.observe_modes(state, ladder_checkpoint, rift_checkpoint)

## 将已验证的当日天梯战果投影到任务域；结算候选与重新载入共用同一入口。
## 旧日、未完成挑战及已领任务均不重复计数，不直接发放奖励。
static func reconcile_ladder_daily(state: AdventureState, checkpoint: Dictionary, day: String) -> bool:
	if state == null or day.is_empty() or day < state.quests.day or checkpoint.is_empty():
		return false
	var record: Dictionary = state.quests.records.get("daily_ladder_clear", {})
	if record.get("period", "") == day and record.get("status", "") in ["complete", "claimed"]:
		return false
	var evidence: Script = load("res://scripts/ladder/progression/ladder_quest_evidence.gd")
	if not evidence.has_daily_win(checkpoint, day):
		return false
	return Progress.record_event(state, "ladder_floor_cleared", "", day)

## 返回 [param state] 的任务 [param id] 可选书目；不消费、也不绑定具体卡片。
static func choice_options(state: AdventureState, id: String) -> Array[Dictionary]:
	return Rewards.choice_options(state, id)

## 在 [param state] 和 [param wallet] 对应的档案保存 [param id]、[param manual] 和 [param collapsed]。
## [param persist] 失败则恢复原偏好；空目标允许主动取消。返回是否成功。
static func set_tracking(state: AdventureState, wallet: GlobalGameState, persist: Callable, id: String,
		manual: bool = true, collapsed: bool = false) -> bool:
	if _claiming or state == null or not is_instance_valid(wallet) or wallet.adventure_state != state or not persist.is_valid():
		return false
	var task: Dictionary = AdventureQuestCatalog.definition(id) # 空串表示只保存收起或取消。
	var keep_target: bool = id == state.quests.tracked_id and manual == state.quests.tracking_manual # 历史目标暂时下架时仍可只收起面板。
	if not id.is_empty() and not keep_target and (task.is_empty() or not Display.visible(state, task)):
		return false
	var quests: AdventureQuestState = state.quests # 捕获当前对象，避免回滚到已切换的档案。
	var before: Array = [quests.tracked_id, quests.tracking_manual, quests.tracking_collapsed] # 三项偏好一起变更。
	if before == [id, manual, collapsed]:
		return true
	_claiming = true
	quests.tracked_id = id
	quests.tracking_manual = manual
	quests.tracking_collapsed = collapsed
	var saved: bool = persist.call() == true and wallet.adventure_state == state # 复核回调后的身份。
	if not saved:
		quests.tracked_id = before[0]
		quests.tracking_manual = before[1]
		quests.tracking_collapsed = before[2]
	_claiming = false
	return saved
