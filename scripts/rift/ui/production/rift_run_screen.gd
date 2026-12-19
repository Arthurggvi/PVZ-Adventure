## 正式乱流场景控制器；UI仅发意图，唯一Run仓库提交后才换页或切场。
extends Control

## 地图入口先显示大厅；战斗返回同一壳的运行态。
@export var entry_screen: bool=false
## 当前正式会话、只读快照及独立时钟。
var _repository: RiftRunRepository
var _checkpoint_read: RiftCheckpointRead
var _state: RiftRunState
var _clock: RiftRunClock
var _view: RiftRunView
var _retire: ConfirmationDialog
var _lobby: bool
var _launching: bool=false
## 原有切场器。
@onready var _transition: Node=$SceneTransition

## 只加载本模式纯配置与首屏；不预建任何房间或战场。
func _ready() -> void:
	SoundManager.enter_rift_music()
	_lobby=entry_screen
	_view=_create_view()
	add_child(_view)
	_view.setup()
	_view.requested.connect(_request)
	_view.handoff_interrupted.connect(_on_handoff_interrupted)
	if not RiftModeAccess.available():
		var status: String = "完成传送事故剧情后，可前往时空乱流。" if Global.save_service.is_current_profile_loaded() else "请先选择玩家档案。" # 直接进入模式场景也校验真实许可。
		_view.render(null,true,status,RiftCheckpointRead.Kind.UNAVAILABLE)
		return
	var rules: RiftRunRules=load(RiftModeAccess.RULES) as RiftRunRules # 切场器已准备当前资源。
	if rules==null or rules.development_only or not rules.is_valid():
		_view.render(null,true,"旅程配置暂时不可用。",RiftCheckpointRead.Kind.UNAVAILABLE)
		return
	_repository=RiftRunRepository.new(rules)
	_state=null if _lobby else _repository.current()
	_clock=RiftRunClock.new()
	add_child(_clock)
	_clock.checkpoint_requested.connect(_save_time)
	_transition.transition_failed.connect(_transition_failed)
	_retire=ConfirmationDialog.new()
	_retire.title="结束旅程"
	_retire.dialog_text=Global.localization.revision_text("ui.rift.ui.production.rift_run_screen._ready", "按目前成绩结算，本局将不可继续。")
	add_child(_retire)
	Global.mobile.style_dialog(_retire, Vector2(650, 226), true)
	_retire.confirmed.connect(func(): _commit(RiftRunFlow.retire))
	_sync_clock()
	_refresh()

## 视图创建扩展点；专用推进表现可替换视图而不复制事务控制器。
func _create_view() -> RiftRunView:
	return RiftRunView.new()

## 权威刷新已替换旧交接，不再执行旧的开战、领奖或离店回调。
func _on_handoff_interrupted() -> void:
	_launching=false
	_lobby=_view._lobby
	_sync_clock()

## [param command] UI意图，[param id] 选择身份，[param args] 实际目标。
func _request(command: String,id: String,args: Dictionary) -> void:
	if _launching: return
	# 恢复/废弃是当前大厅的同步保存事务，不申请切场。入场揭幕不能吞掉已经确认的意图。
	# 真正离场时仍拒绝提交；仓库还会核对原始恢复令牌和当前档案身份。
	var local_recovery: bool = _lobby and command in ["recover", "discard_checkpoint"]
	if _transition.busy and not (local_recovery and _transition.permits_local_commit()):
		if bool(args.get("ritual",false)) or command in ["restart","exit"]: _refresh("正在准备旅程，请重试。")
		return
	if command=="exit":
		_exit_mode()
		return
	if _repository==null or not _repository.is_bound():
		if bool(args.get("ritual",false)) or command=="restart": _refresh("玩家档案暂不可用。")
		return
	match command:
		"history":
			_view.show_history(_repository.history_page)
		"almanac":
			if _lobby:
				_view.show_almanac(_repository.almanac_snapshot())
		"retry_checkpoint":
			if _lobby:
				_refresh()
		"recover", "discard_checkpoint":
			if _lobby:
				_resolve_checkpoint(command == "discard_checkpoint")
		"continue":
			if _state!=null:
				_begin_launch(bool(args.get("ritual",false)),false)
		"create","restart":
			_new_run(command=="restart",bool(args.get("ritual",false)),bool(args.get("gesture",false)))
		"inventory":
			_view.show_inventory()
		"contracts":
			_view.show_contracts()
		"close_page":
			if not _view.close_lobby_page():
				_refresh()
		"retire":
			if _state!=null and RiftRunFlow.can_retire(_state):
				_retire.popup_centered()
		"abandon":
			if _lobby and _state!=null and RiftRunFlow.can_retire(_state):
				_commit(RiftRunFlow.retire,false,"abandon")
			elif _lobby:
				_refresh("请先继续旅程，完成待处理的选择。")
		"return_abandon":
			if _state!=null and _state.data.phase==RiftRunState.FINISHED:
				_return_from_abandon()
		"rewind":
			_commit(RiftEventJourney.decide_rewind.bind(id=="use"),false,"page")
		"battle":
			_open_battle()
		"select":
			if _commit(RiftRunFlow.select_room.bind(id),false,"select") and RiftRunRules.is_combat(str(_state.room_definition().get("kind",""))):
				_open_battle() # 一次点击进入真实备战，无重复确认。
		"equip":
			_commit(RiftRunFlow.equip.bind(id,int(args.get("slot",-1)),str(args.get("projectile",""))),true,"equip")
		"action":
			_commit(RiftRunFlow.room_action.bind(id,args),false,id)
		"leave":
			_commit(RiftRunFlow.leave_room,false,"leave")
		"level":
			_commit(RiftRunFlow.choose_level.bind(id),false,"level")
		"trial":
			_commit(RiftCycleFlow.choose_trial.bind(id),false,"trial")
		"theme":
			_commit(RiftCycleFlow.choose_theme.bind(id),false,"theme")

## 异常处置不进入结算演出，不累计时间或发奖；仅已保存结果能改变大厅身份。
func _resolve_checkpoint(discard_run: bool) -> void:
	_launching = true
	var accepted: bool = _repository.resolve_checkpoint(_checkpoint_read, discard_run)
	_launching = false
	_clock.acknowledge(_clock.elapsed())
	var notice: String = "处置未保存，原进度已保留，请重试。"
	if accepted:
		notice = "已放弃异常旅程，其他进度保留。" if discard_run else "旅程已修复，原存档已备份。"
	_refresh(notice)

## [param restart] 已结束才允许重开，原历史和日负荷不清除。
func _new_run(restart: bool,ritual: bool=false,gesture: bool=false) -> void:
	var from_final: bool=restart and not _lobby # 区分结算直接重开与大厅启动。
	if from_final and not is_instance_valid(_view.final_for_navigation(_state)):
		return
	_launching=true
	var previous: RiftRunState=_state # 仓库重开前的终局身份，仅供本次交接授权。
	var next: RiftRunState=_repository.restart(str(_state.data.run_id),int(_state.data.revision)) if restart and _state!=null else _repository.create()
	if next==null:
		_launching=false
		_state=_repository.current()
		# 其他权威变化已替换旧终局时，只重读大厅，不能留下失去合法导航身份的结算。
		if from_final and not is_instance_valid(_view.final_for_navigation(_state)):
			_lobby=true
		_refresh("无法开启旅程，原进度已保留。")
		return
	_state=next
	_clock.set_active(false)
	_clock.acknowledge(_clock.elapsed())
	if from_final:
		# 先发布已保存的新局，再允许收起旧结算；演出结束后才交还操作权。
		if _view.complete_final_restart(previous,next,_finish_launch):
			return
		# 旧展示身份已经失效；只恢复已落盘的新局入口，不重复发奖或重开。
		_lobby=true
		_launching=false
		_refresh("新旅程已保存，请继续。")
		return
	_begin_launch(ritual,gesture)

## 唯一已提交入口：完成动效之前不累计玩家耗时，不接受第二次提交。
func _begin_launch(ritual: bool,gesture: bool) -> void:
	_launching=true
	if ritual and _lobby and _view.complete_launch(gesture,_finish_launch):
		return
	_finish_launch()

func _finish_launch() -> void:
	_lobby=false
	_launching=false
	_sync_clock()
	_refresh()

## [param operation] 只修改候选的权威操作，[param keep_inventory] 保留装配页面。
func _commit(operation: Callable,keep_inventory: bool=false,command: String="page") -> bool:
	if _state==null:
		return false
	var elapsed: int=_clock.elapsed()
	var next: RiftRunState=_repository.transact(str(_state.data.run_id),int(_state.data.revision),operation,elapsed)
	if next==null:
		_state=_repository.current()
		_refresh("操作未完成，原进度已保留。",keep_inventory)
		RiftUiFeedback.cue(_view,"error")
		var status: Control=_view.get("_status") as Control # 独立大厅没有公共游戏状态栏。
		if is_instance_valid(status): RiftUiFeedback.pulse(status,false)
		return false
	_state=next
	_clock.acknowledge(elapsed)
	_sync_clock()
	if command=="abandon":
		_launching=true
		if not _view.play_abandon_departure(_open_abandon_settlement):
			_open_abandon_settlement()
		return true
	_refresh("",keep_inventory)
	RiftUiFeedback.cue(_view,RiftUiFeedback.transaction_cue(command))
	return true

## 延续原桌相片打开已保存的结算回执，并切换到结算音乐。
func _open_abandon_settlement() -> void:
	_lobby=false
	_sync_clock()
	_view.show_abandon_settlement(_state,_finish_abandon_transition)

## 关闭放弃结算，回到桌面。新封套到位前保持提交锁和暂停计时。
func _return_from_abandon() -> void:
	_launching=true
	if not _view.return_from_abandon(_repository.history_page(0,1),_finish_abandon_transition):
		_launching=false
		return
	_lobby=true
	_sync_clock()

## 结算页叠化完成或封套落桌后，允许玩家操作现在可见的页面。
func _finish_abandon_transition() -> void:
	_launching=false

## 正常离开/后台时合并时间，不额外改变房间。
func _checkpoint_time() -> bool:
	if _state==null or not is_instance_valid(_clock) or _state.data.phase==RiftRunState.FINISHED:
		return true
	var elapsed: int=_clock.elapsed()
	if elapsed<=0:
		return true
	var next: RiftRunState=_repository.transact(str(_state.data.run_id),int(_state.data.revision),RiftRunStatistics.add_time.bind(elapsed))
	if next==null:
		return false
	_state=next
	_clock.acknowledge(elapsed)
	return true

## 场景交接沿用原切场器；成功接纳后停止旧场景时钟。
func _open_battle() -> void:
	if not _checkpoint_time() or not RiftRunEntry.open_room(_repository,_state,_transition):
		_refresh("战场暂时无法进入，请重试。")
	elif is_instance_valid(_clock):
		_clock.set_active(false)

## 返回真实城镇；先受理原生切场，之后才能收合终局，拒绝时不隐藏原页面。
func _exit_mode() -> void:
	var from_final: bool=not _lobby and _state!=null and _state.data.phase==RiftRunState.FINISHED # 仅结算桌需要离场收合。
	var departure: RiftFinalView=_view.final_for_navigation(_state) if from_final else null # 保留受理切场时的确切来源。
	if from_final and not is_instance_valid(departure):
		return
	if not _checkpoint_time():
		_refresh("保存失败，请重试返回。")
		return
	if not _transition.change_scene(RiftModeAccess.TOWN,SoundManager.leave_rift_music,PackedStringArray(),.5 if from_final else 0.0):
		_refresh("暂时无法返回城镇，请重试。")
		return
	if is_instance_valid(_clock):
		_clock.set_active(false)
	if is_instance_valid(departure):
		departure.fold_away()

## 后台通知只提交时间；失败保留未确认段。
func _save_time() -> void:
	if not _checkpoint_time():
		push_warning("Rift time checkpoint deferred")

## 原生切场失败恢复原页面时钟和匹配的结算桌，不依赖文案触发回滚。
func _transition_failed() -> void:
	_view.cancel_final_departure(_state)
	_sync_clock()
	_refresh("场景加载失败，请重试。")

## 读取本页面已持久化的房间和阶段；历史、背包、构筑等子页沿用宿主。
func _music_state() -> StringName:
	if _lobby or _state == null: return &"lobby"
	if _state.data.phase == RiftRunState.FINISHED: return &"final"
	if _state.data.phase == RiftRunState.BOSS: return &"prep"
	if _state.data.phase != RiftRunState.ROOM: return &"route"
	var kind := String(_state.room_definition().get("kind", "")) # 冻结的真实房型。
	if RiftRunRules.is_combat(kind): return &"prep"
	return {"shop": &"shop", "blacksmith": &"forge", "event": &"event"}.get(kind, &"route")

## 只有正式游玩页面累计前台时间。
func _sync_clock() -> void:
	SoundManager.set_rift_music_state(_music_state())
	if is_instance_valid(_clock):
		_clock.set_active(not _lobby and _state!=null and _state.data.phase!=RiftRunState.FINISHED)

## [param message] 失败反馈，[param keep_inventory] 装配时不关闭背包。
func _refresh(message: String="",keep_inventory: bool=false) -> void:
	# 战斗返回或事务失败时也必须切回真实大厅身份，不能出现仅渲染大厅而控制器仍在房间的死锁。
	if _state == null:
		_lobby = true
	var kind: int = RiftCheckpointRead.Kind.UNAVAILABLE
	if _lobby and _repository != null:
		_checkpoint_read = _repository.inspect()
		_state = _checkpoint_read.state
		kind = _checkpoint_read.kind
		if not _checkpoint_read.reason.is_empty():
			push_warning("Rift checkpoint status: " + _checkpoint_read.reason)
		_sync_clock()
	var ledger: Dictionary = _repository.history_page(0,1) if _lobby and _repository != null else {}
	_view.render(_state,_lobby,message,kind,keep_inventory,ledger)
