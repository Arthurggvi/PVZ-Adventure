## 开局、选关与视觉收尾的协调层；仓库和场景切换继续使用原权威入口。
extends "res://scripts/rift/ui/production/rift_run_screen.gd"

## 保存与翻牌期间的同步输入锁，不允许同一路线二次提交。
var _selecting: bool = false

## 创建兼容父类界面的专用推进视图。
func _create_view() -> RiftRunView:
	return RiftProgressView.new()

## 原场景遮幕在实物台面首次绘制后揭开，主菜单和其他页面无需准备这组材质。
func is_visual_ready() -> bool:
	var progress := _view as RiftProgressView # 仍由正式切场器控制输入及揭幕。
	return is_instance_valid(progress) and progress.is_entry_ready()

## 只有已确认的大厅动作才进入镜头；[param ritual] 为大厅意图，[param gesture] 为撕封方式。
func _begin_launch(ritual: bool, gesture: bool) -> void:
	_launching = true
	var progress := _view as RiftProgressView
	if progress != null and is_instance_valid(progress._lobby_view):
		RiftTutorialCue.complete(progress._lobby_view, "rift_lobby") # 已保存的目的地与视觉交接由同一个推进视图承接。
	if ritual and _lobby and progress.play_journey_launch(_state, gesture, _finish_journey_launch):
		return
	super._begin_launch(ritual, gesture)

## 到达已挂载的真实页面后再开启时钟和业务输入，无需重建已落稳的牌。
func _finish_journey_launch() -> void:
	_lobby = false
	_launching = false
	_sync_clock()

func _on_handoff_interrupted() -> void:
	_selecting=false
	super._on_handoff_interrupted()

## [param command] 玩家意图，[param id] 已冻结选项身份，[param args] 原业务参数。
func _request(command: String,id: String,args: Dictionary) -> void:
	if _selecting: return
	if _view.has_node("RiftTutorialBook"): return
	if command == "guide":
		if _launching or _repository == null: return
		var rules := _state.rules if _state != null else load(RiftModeAccess.RULES) as RiftRunRules
		var context = preload("res://scripts/rift/ui/tutorial/rift_tutorial_context.gd") # 重看直达当前情境，原八章仍可自由翻阅。
		RiftTutorialBook.open(_view,rules,_sync_clock,context.lesson(_state,_lobby))
		return
	var progress := _view as RiftProgressView # 事件和商业各自接住真实事务结果。
	if command!="contracts" and progress!=null and progress.close_trial_before(_request.bind(command,id,args)):
		return
	if command == "retire_confirmed":
		if not _lobby and not _launching and not _transition.busy and RiftRunFlow.can_retire(_state):
			_commit(RiftRunFlow.retire)
		return
	if command in ["level","trial","theme"] and progress!=null and progress.has_desk_choice():
		_choose_desk_offer(progress,command,id)
		return
	if command=="action" and progress!=null and is_instance_valid(progress._event_view):
		_choose_event(progress,id,args)
		return
	if command=="action" and _view is RiftProgressView and is_instance_valid((_view as RiftProgressView)._commerce_view):
		if _launching or _transition.busy or _repository==null or not _repository.is_bound():
			(_view as RiftProgressView).complete_commerce(_state,false,"当前操作暂不可用，请重试。")
			return
	if command == "starter":
		_choose_starter(id)
		return
	if command == "select":
		_select_route(id)
		return
	super._request(command,id,args)

## [param progress] 当前推进宿主，[param id] 已公开动作，[param args] 明确选择的真实目标。
func _choose_event(progress: RiftProgressView,id: String,args: Dictionary) -> void:
	if _launching or _transition.busy or _repository==null or not _repository.is_bound() \
			or _state==null or not RiftEventFlow.active(_state):
		if not progress.reject_event(_state,"当前操作暂不可用，请重试。"):
			_refresh()
		return
	_selecting = true
	_clock.set_active(false)
	var elapsed: int = _clock.elapsed() # 继续使用唯一的保存事务，不把等待动效算作耗时。
	var next: RiftRunState = _repository.transact(str(_state.data.run_id),int(_state.data.revision),RiftRunFlow.room_action.bind(id,args),elapsed) # 只有确认成功的状态才能揭晓。
	if next==null:
		_state = _repository.current()
		_finish_selection()
		if not progress.reject_event(_state,"操作未保存，请重试。"):
			_refresh("操作未保存，请重试。")
		return
	_state = next
	_clock.acknowledge(elapsed)
	if not progress.complete_event(next,_finish_selection):
		_refresh()
		_finish_selection()

## [param progress] 实体桌宿主，[param command] 领奖、签署或选战场，[param id] 原冻结候选。
func _choose_desk_offer(progress: RiftProgressView,command: String,id: String) -> void:
	if _launching or _lobby or _transition.busy or _repository==null or not _repository.is_bound() or _state==null:
		_refresh("暂时无法确认，请重试。")
		return
	_selecting = true
	_clock.set_active(false)
	var elapsed: int = _clock.elapsed() # 收纸动作不计入旅程用时。
	var choose: Callable # 各类冻结候选仍由原仓库验证和发放。
	match command:
		"level": choose=RiftRunFlow.choose_level
		"trial": choose=RiftCycleFlow.choose_trial
		"theme": choose=RiftCycleFlow.choose_theme
	var next: RiftRunState = _repository.transact(str(_state.data.run_id),int(_state.data.revision),choose.bind(id),elapsed)
	if next==null:
		_state = _repository.current()
		_refresh("未能保存，请重试。")
		_finish_selection()
		return
	_state = next
	_clock.acknowledge(elapsed)
	if not progress.complete_desk_choice(next,id,_finish_selection):
		_refresh()
		_finish_selection()

## 新段落或下一张桌面落定后，恢复旅程计时与实际输入。
func _finish_selection() -> void:
	_selecting = false
	_sync_clock()

## [param id] 检视时明确确认的冻结牌；原仓库保存成功后才通知原位抛牌。
func _choose_starter(id: String) -> void:
	var progress := _view as RiftProgressView # 唯一持有当前实体候选的视图。
	if _launching or _lobby or _transition.busy or _repository == null or not _repository.is_bound() \
			or _state == null or not _state.is_starter_draft():
		progress.reject_starter(_state,"当前选择暂不可用，请重试。")
		return
	_selecting = true
	_clock.set_active(false)
	var elapsed: int = _clock.elapsed() # 连同权威选择一次保存；强制抛牌不计耗时。
	var next: RiftRunState = _repository.transact(str(_state.data.run_id),int(_state.data.revision),
		RiftRunFlow.choose_starter.bind(id),elapsed) # 克隆候选由原事务完整校验。
	if next == null:
		_state = _repository.current()
		_finish_starter()
		if not progress.reject_starter(_state,"选择未保存，请重试。"):
			_refresh("选择未保存，请重试。")
		return
	_state = next
	_clock.acknowledge(elapsed)
	if not progress.complete_starter(next,id,_finish_starter):
		_refresh()
		_finish_starter()

## 新一手或正式路线可操作后，才恢复业务输入和计时。
func _finish_starter() -> void:
	_selecting = false
	_sync_clock()

## [param id] 仅允许已冻结路线中的身份；持久化失败不播放成功翻牌。
func _select_route(id: String) -> void:
	if _launching or _transition.busy:
		_refresh("正在准备旅程，请稍后重试。")
		return
	if _repository == null or not _repository.is_bound() or _state == null:
		_refresh("玩家档案暂不可用。")
		return
	if _state.data.phase != RiftRunState.ROUTE or not id in _state.data.route:
		_refresh("路线已更新，请重新选择。")
		return
	_selecting = true
	_clock.set_active(false)
	var elapsed: int = _clock.elapsed() # 不将强制视觉动画计入玩家操作时间。
	var next: RiftRunState = _repository.transact(str(_state.data.run_id),int(_state.data.revision),RiftRunFlow.select_room.bind(id),elapsed) # 唯一的真实提交。
	if next == null:
		_selecting = false
		_state = _repository.current()
		_sync_clock()
		_refresh("选择未保存，请重试。")
		return
	_state = next
	_clock.acknowledge(elapsed)
	var progress: RiftProgressView = _view as RiftProgressView # 视图只接收提交成功信号。
	if progress == null or not progress.complete_route(id,_finish_route,next):
		_finish_route()

## 同一牌面完成落桌后才进入已保存的目的地；失败重试仍是该房间。
func _finish_route() -> void:
	if not is_inside_tree(): return
	_selecting = false
	if _state != null and RiftRunRules.is_combat(str(_state.room_definition().get("kind",""))):
		var progress := _view as RiftProgressView # 将选关明确翻开的同一张牌交给进战镜头。
		progress.show_encounter(_state,"",true)
		_open_battle()
	else:
		_sync_clock()
		_refresh()

## 续战由主入口发起，选关则沿原一次点击直接进场。
func _open_battle() -> void:
	if _selecting or _launching or _transition.busy:
		return
	var progress := _view as RiftProgressView # 只把镜头交给当前遭遇页。
	_selecting=true
	_clock.set_active(false)
	if not progress.approach_encounter(_handoff_battle):
		_handoff_battle(_transition.cover_seconds)

## [param cover_seconds] 原切场器本次遮幕的时长。卡牌仍在推进，失败沿原页退回。
func _handoff_battle(cover_seconds: float) -> void:
	_selecting=false
	var normal_cover: float = _transition.cover_seconds # 切场器在接受请求时捕获时间，随后恢复普通导航时长。
	_transition.cover_seconds=cover_seconds
	super._open_battle()
	_transition.cover_seconds=normal_cover
	if not _transition.busy:
		_sync_clock()
	elif is_instance_valid((_view as RiftProgressView)._encounter_view):
		RiftTutorialCue.complete((_view as RiftProgressView)._encounter_view,"rift_boss")

## 翻牌期间即使收到其他通知也维持计时暂停。
func _sync_clock() -> void:
	if _selecting:
		if is_instance_valid(_clock): _clock.set_active(false)
		return
	super._sync_clock()

## 修改器打开时，将 [param operation] 交给当前正式旅程的存档事务。
## [param route_only] 要求正在显示可交互的选关桌。返回可显示的失败原因，成功返回空字符串。
func commit_cheat_change(operation: Callable, route_only: bool) -> String:
	if not PVZCheat.is_open() or _lobby or _repository == null or not _repository.is_formal() or _state == null:
		return "请先进入当前时空乱流旅程。"
	if _selecting or _launching or _transition.busy or _retire.visible:
		return "当前页面正在切换或确认，请稍后重试。"
	if _state.is_starter_draft() or _state.data.phase == RiftRunState.FINISHED:
		return "请在完成初始选卡后的旅程中使用。"
	if RiftCommerceFlow.pending(_state) or RiftEventFlow.active(_state):
		return "请先完成当前房间的选择。"
	var progress := _view as RiftProgressView # 正式旅程当前显示的实体页面。
	var route: RiftRouteCanvas = progress._route_view # 淡入、翻牌或弹层打开时暂停路线修改。
	if route_only and (_state.data.phase != RiftRunState.ROUTE or not is_instance_valid(route) \
			or is_instance_valid(progress._inventory) or is_instance_valid(progress._trial_desk) \
			or is_instance_valid(route._chrome._overlay)):
		return "请在时空乱流选关界面使用一键下一关。"
	if is_instance_valid(route) and route._pending:
		return "路线桌正在发牌，请稍后重试。"
	return "" if _commit(operation) else "操作未保存，原进度已保留。"

## [param operation] 权威事务，[param keep_inventory] 背包选态，[param command] 命令。商业回执更新同一房间，声音由接触帧触发。
func _commit(operation: Callable,keep_inventory: bool=false,command: String="page") -> bool:
	var progress: RiftProgressView=_view as RiftProgressView # 唯一正式推进视图。
	if (not command in RiftCommerceHost.ACTIONS and command!="leave") or progress==null or not is_instance_valid(progress._commerce_view):
		return super._commit(operation,keep_inventory,command)
	if _state==null: return false
	var elapsed: int=_clock.elapsed() # 本次前台计时仍由原仓库一次保存。
	var next: RiftRunState=_repository.transact(str(_state.data.run_id),int(_state.data.revision),operation,elapsed) # 不改变报价、成功率和持久化逻辑。
	if next==null:
		_state=_repository.current()
		if not progress.complete_commerce(_state,false,"操作未完成，请重试。"):
			_refresh("操作未完成，原进度已保留。",keep_inventory)
		return false
	_state=next
	_clock.acknowledge(elapsed)
	var room: RiftCommerceHost=progress._commerce_view
	if is_instance_valid(room):
		RiftTutorialCue.complete(room,"rift_shop" if room.kind=="shop" else "rift_forge")
	if command=="leave":
		_selecting=true
		_clock.set_active(false)
		if progress.leave_commerce(next,_finish_commerce_departure):
			return true
		_selecting=false
	_sync_clock()
	if not progress.complete_commerce(_state,true): _refresh("",keep_inventory)
	return true

## 离开商业房间后，下一手相纸落稳时恢复旅程时钟和输入。
func _finish_commerce_departure() -> void:
	_selecting=false
	_sync_clock()
