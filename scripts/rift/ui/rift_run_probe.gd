## 开发工作台控制器；每次操作由仓库 CAS 提交，UI 只展示已成功持久化的结果。
extends Control

## 当前规则、会话仓库与提交状态。
var _repository: RiftRunRepository
var _state: RiftRunState
## 开发控件与清除确认。
var _view: RiftRunProbeView
var _confirm: ConfirmationDialog
## 工作台独立前台时钟与按需历史窗口。
var _clock: RiftRunClock
var _history: RiftHistoryPanel
var _retire_confirm: ConfirmationDialog
## 原场景切换器。
@onready var _transition: Node = $SceneTransition

## 不在发行构建创建测试 Run。
func _ready() -> void:
	_view = RiftRunProbeView.new()
	add_child(_view)
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.offset_left = 18
	_view.offset_top = 18
	_view.offset_right = -18
	_view.offset_bottom = -18
	_view.setup()
	_view.requested.connect(_on_request)
	if not OS.has_feature("editor") or not Global.save_service.is_current_profile_loaded():
		_view.render(null, "开发入口不可用。", true)
		return
	var rules: RiftRunRules = load(RiftRunEntry.DEV_RULES) as RiftRunRules # 只加载显式测试资源。
	if rules == null or not rules.development_only or not rules.is_valid():
		_view.render(null, "测试内容配置无效。", true)
		return
	_repository = RiftRunRepository.new(rules)
	_state = _repository.current()
	if rules.settlement!=null:
		_clock=RiftRunClock.new()
		add_child(_clock)
		_clock.checkpoint_requested.connect(_save_time)
		_transition.transition_failed.connect(_resume_clock_after_failure)
		_clock.set_active(_state!=null and _state.data.phase!=RiftRunState.FINISHED)
		_retire_confirm=ConfirmationDialog.new()
		_retire_confirm.title="结束本局"
		_retire_confirm.dialog_text="结束本局并按当前成绩结算？已保存进度将归入历史。"
		add_child(_retire_confirm)
		_retire_confirm.confirmed.connect(func(): _commit(RiftRunFlow.retire))
	_confirm = ConfirmationDialog.new()
	_confirm.title = "清除本测试局"
	_confirm.dialog_text = "只删除当前开发 Run 的检查点，不影响冒险库存。确定？"
	add_child(_confirm)
	_confirm.confirmed.connect(_discard)
	_refresh("开发入口 · 本版本终局会向当前档案实际发奖。" if rules.settlement!=null else "所有数值、库存和房间均为测试模板。")

## [param command] 操作身份；[param id] 已冻结选项；[param args] 目标选择。
func _on_request(command: String, id: String, args: Dictionary) -> void:
	if _transition.busy:
		return
	if command == "exit":
		if not _checkpoint_time():
			_refresh("耗时保存失败，请重试。")
			return
		if _transition.change_scene("res://scenes/adventure/wonderland_map.tscn") and is_instance_valid(_clock):
			_clock.set_active(false) # 交接期间不再修改检查点；失败信号恢复。
		return
	if _repository == null or not _repository.is_bound():
		return
	match command:
		"history":
			_show_history()
		"retire":
			if _state!=null and RiftRunFlow.can_retire(_state) and is_instance_valid(_retire_confirm):
				_retire_confirm.popup_centered()
		"restart":
			if _state!=null:
				var fresh: RiftRunState=_repository.restart(str(_state.data.run_id),int(_state.data.revision))
				if fresh!=null:
					_state=fresh
					_start_clock()
				_refresh("已开启下一局。" if fresh!=null else "新局保存失败，原成绩保留。")
		"create":
			_state = _repository.create()
			if _state!=null:
				_start_clock()
			_refresh("已创建开发 Run。" if _state != null else "创建失败，原档未变更。")
		"single":
			RiftEntry.open(_transition)
		"starter":
			_commit(RiftRunFlow.choose_starter.bind(id))
		"equip":
			_commit(RiftRunFlow.equip.bind(id, int(args.get("slot", -1)), str(args.get("projectile", ""))))
		"select":
			_commit(RiftRunFlow.select_room.bind(id))
		"action":
			_commit(RiftRunFlow.room_action.bind(id, args))
		"leave":
			_commit(RiftRunFlow.leave_room)
		"level":
			_commit(RiftRunFlow.choose_level.bind(id))
		"trial":
			_commit(RiftCycleFlow.choose_trial.bind(id))
		"theme":
			_commit(RiftCycleFlow.choose_theme.bind(id))
		"payout_preview":
			_commit(RiftPayoutPlan.claim_preview.bind(Global.global_game_state.adventure_state.to_dict(), Global.global_game_state.coin_value))
		"battle":
			if not _checkpoint_time() or not RiftRunEntry.open_room(_repository,_state,_transition):
				_refresh("战斗请求未接纳或耗时保存失败。")
			elif is_instance_valid(_clock):
				_clock.set_active(false) # 已绑定战斗CAS版本，加载时不再提交旧场景计时。
		"discard":
			if _state != null:
				_confirm.popup_centered()

## [param operation] 只修改纯数据候选；失败不替换当前视图。
func _commit(operation: Callable) -> void:
	if _state == null:
		return
	var elapsed: int=_clock.elapsed() if is_instance_valid(_clock) and _state.data.phase!=RiftRunState.FINISHED else 0 # 本段未提交毫秒。
	var next: RiftRunState=_repository.transact(str(_state.data.run_id),int(_state.data.revision),operation,elapsed)
	if next == null:
		_state = _repository.current() # 旧界面请求失效时同步最新已保存状态。
		_refresh("事务拒绝或保存失败，未扣费。")
		return
	_state = next
	if is_instance_valid(_clock):
		_clock.acknowledge(elapsed)
		if _state.data.phase==RiftRunState.FINISHED:
			_clock.set_active(false)
	_refresh("已提交并保存。")

## 仅清除已明确确认的当前测试 Run。
func _discard() -> void:
	if _state != null and _repository.discard(str(_state.data.run_id), int(_state.data.revision)):
		_state = null
		_refresh("开发 Run 已清除。")
	else:
		_refresh("清除失败，保留原状态。")

## [param message] 已提交结果或失败反馈。
func _refresh(message: String) -> void:
	_view.render(_state, message, _repository != null and _repository.has_checkpoint())

## 开始独立新局计时，清掉上一终局阅读时间。
func _start_clock() -> void:
	if is_instance_valid(_clock):
		_clock.set_active(false)
		_clock.acknowledge(_clock.elapsed())
		_clock.set_active(true)

## 正常离开或后台化时提交时间，不改变房间、战果和经济。
func _checkpoint_time() -> bool:
	if not is_instance_valid(_clock) or _state==null or _state.data.phase==RiftRunState.FINISHED:
		return true
	var elapsed: int=_clock.elapsed() # 本段未提交毫秒。
	if elapsed<=0:
		return true
	var next: RiftRunState=_repository.transact(str(_state.data.run_id),int(_state.data.revision),RiftRunStatistics.add_time.bind(elapsed))
	if next==null:
		return false
	_state=next
	_clock.acknowledge(elapsed)
	return true

## 后台或关闭通知只做必要的同步存档；失败保留未确认时长。
func _save_time() -> void:
	if not _checkpoint_time():
		push_warning("Rift time checkpoint deferred")

## 历史页面惰性建立，关闭释放，不持有历史卡组。
func _show_history() -> void:
	if is_instance_valid(_history):
		return
	_history=RiftHistoryPanel.new()
	add_child(_history)
	_history.setup(_repository)
	_history.confirmed.connect(_history.queue_free)
	_history.canceled.connect(_history.queue_free)
	_history.popup_centered_ratio(0.85)

## 原生切场异步失败时重新接管计时，不修改刚才绑定的战斗版本。
func _resume_clock_after_failure() -> void:
	if is_instance_valid(_clock) and _state!=null and _state.data.phase!=RiftRunState.FINISHED and _repository.is_bound():
		_clock.set_active(true)
