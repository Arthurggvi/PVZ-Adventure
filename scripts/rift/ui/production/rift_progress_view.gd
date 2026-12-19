## 将推进页独立为三张实体牌；大厅、背包、商店及结算继续复用既有页面。
extends RiftRunView
class_name RiftProgressView

## 已确认的大厅去向画好第一帧后，才接住原封套抽出的卡。
signal launch_prepared

## 大厅到真实游玩页的一次性镜头层。
const LaunchCrossing := preload("res://scripts/rift/ui/production/rift_launch_crossing.gd")
## 开局两轮都使用同一个实体检视舞台。
const StarterDraft := preload("res://scripts/rift/ui/production/rift_starter_draft.gd")
## 复用正式资源准备门面，按平台分帧或在后台读取。
const ResourceBatch := preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 商店与选关共享相纸取景，完成后释放一次性镜头层。
const CommerceCrossing := preload("res://scripts/rift/ui/production/rift_commerce_crossing.gd")
## 翻开的路线牌在原温室桌接入独立事件纸页。
const EventChapter := preload("res://scripts/rift/ui/production/event/rift_event_chapter.gd")
## 已选战斗用同一张牌承接续战、选关和真实切场。
const EncounterDesk := preload("res://scripts/rift/ui/production/rift_encounter_desk.gd")
## 当前房间原位展开的背包覆盖层。
const Satchel := preload("res://scripts/rift/ui/production/rift_satchel_view.gd")
## 原桌上的只读试炼册，打开前不取纸张和字体。
const TrialDesk := preload("res://scripts/rift/ui/production/rift_trial_desk.gd")
## 当前层末需要实际签署时，从同一张桌面交接契纸。
const TrialChoice := preload("res://scripts/rift/ui/production/rift_trial_choice_desk.gd")
## 照片展开的等级奖励桌，连续升级时保留实体徽记和背景。
const LevelChoice := preload("res://scripts/rift/ui/production/rift_level_choice_desk.gd")
## 以真实地图相片承接首领战后的三层章节。
const ThemeChoice := preload("res://scripts/rift/ui/production/rift_theme_choice_desk.gd")

## 当前推进页面，覆盖背包时原位保留，切换房间或前往其他子页时释放。
var _route_view: RiftRouteCanvas
## 在路线桌上保留直至弹药卡离屏的独立起手层。
var _draft_view: StarterDraft
## 只在确认后的实物交接期间持有目的页的首屏资源。
var _launch_batch: ResourceBatch
## 本次跨桌镜头独占；恢复时在释放桌面前撤销。
var _crossing: Node
## 常驻商业房间，交易后只更新同一舞台。
var _commerce_view: RiftCommerceHost
## 当前同一张书页承接选择、真实回执与继续。
var _event_view: EventChapter
## 只在已选战斗或首领房间保留真实照片和工具。
var _encounter_view: EncounterDesk
## 路线试提和实际展开共用的覆盖层；只有展开后才装入物件。
var _satchel: Satchel
## 当前保留原房间的一次试炼阅读。
var _trial_desk: TrialDesk
## 层末的试炼签署桌。
var _trial_choice: TrialChoice
## 当前已冻等级奖励。
var _level_choice: LevelChoice
## 完成首领后的下一章勘景桌。
var _theme_choice: ThemeChoice

## [param state] 已提交快照，[param checkpoint_kind] 仓库读取状态，[param ledger] 旅程记录摘要，[param message] 操作反馈。
## 大厅挂载后清除各控件的悬停说明和纸面撕封提示。
func _show_lobby(state: RiftRunState,checkpoint_kind: int,ledger: Dictionary,message: String) -> void:
	super._show_lobby(state,checkpoint_kind,ledger,message)
	for control: Control in _lobby_view.find_children("*","Control",true,false): # 大厅现场生成的控件没有场景所有者。
		control.tooltip_text = ""
	_lobby_view._hint.text = "" # 撕封提示来自独立标签。

## [param state] 已提交状态，[param lobby] 入口页，[param message] 失败反馈，[param checkpoint_kind] 仓库读取状态。
## [param keep_inventory] 保留装配中的背包，[param ledger] 既有历史摘要。
func _render_published(state: RiftRunState,lobby: bool,message: String,checkpoint_kind: int,keep_inventory: bool,ledger: Dictionary) -> void:
	_lobby=lobby
	if lobby or state==null or state.data.phase!=RiftRunState.FINISHED:
		_clear_final()
	_drop_trial_desk()
	if is_instance_valid(_satchel):
		if keep_inventory and is_instance_valid(_inventory) and state != null and not lobby and state.data.phase != RiftRunState.FINISHED and not RiftCommerceFlow.pending(state) and not RiftEventFlow.active(state) and _inventory.update_run(state):
			return
		_drop_satchel()
	if not lobby and _is_choice_phase(state):
		_show_desk_choice(state,message)
		return
	_drop_trial_choice()
	_drop_level_choice()
	_drop_theme_choice()
	if not lobby and EncounterDesk.accepts(state):
		_present_encounter(state,message,false)
		return
	_drop_encounter()
	if not lobby and state!=null and RiftEventFlow.active(state):
		_show_event(state,message)
		return
	_drop_event()
	if not lobby and state != null and state.is_starter_draft():
		_show_starter(state,message)
		return
	_drop_starter()
	if not lobby and state!=null and state.data.phase==RiftRunState.ROOM and str(state.room_definition().kind) in ["shop","blacksmith"] and not keep_inventory:
		if is_instance_valid(_commerce_view) and _commerce_view.entry_ready and _commerce_view.matches(state):
			if _commerce_view.reconcile(state,message): return
		_lobby=false
		_subpage=""
		_drop_lobby()
		_drop_route()
		_drop_surface()
		_drop_commerce()
		_commerce_view=RiftCommerceHost.new()
		add_child(_commerce_view)
		_commerce_view.requested.connect(requested.emit)
		_commerce_view.setup(state,false,message)
		return
	_drop_commerce()
	if keep_inventory and is_instance_valid(_inventory):
		super._render_published(state,lobby,message,checkpoint_kind,keep_inventory,ledger)
		return
	if not lobby and state != null and state.data.phase == RiftRunState.ROUTE:
		_lobby = false
		_subpage = ""
		_drop_lobby()
		_drop_surface()
		var visual: Dictionary = RiftRunBattleBridge.take_return_visual(get_tree(),state) # 切场的遮幕已经接到同一块木桌。
		_mount_route(state, message, not visual.is_empty())
		if not visual.is_empty():
			_accept_battle_return(_route_view,visual)
		return
	_drop_route()
	super._render_published(state,lobby,message,checkpoint_kind,keep_inventory,ledger)
	if lobby and is_instance_valid(_lobby_view) and bool(_lobby_view._model.gesture) \
			and (state == null or state.is_starter_draft() or state.data.phase == RiftRunState.FINISHED):
		_create_starter_stage()
		move_child(_draft_view,_lobby_view.get_index())
		_draft_view.warm_studio(state)

## 复用 SceneTransition 的首帧就绪契约，点击时只给画外实体换入本局权威印面。
func is_entry_ready() -> bool:
	return not is_instance_valid(_draft_view) or not _draft_view.warming

## [param state] 直接进入或从失败恢复时的已存手牌，[param message] 原导航或保存提示。
func _show_starter(state: RiftRunState,message: String) -> void:
	_lobby = false
	_subpage = ""
	if is_instance_valid(_draft_view) and _draft_view.matches(state):
		_draft_view.reconcile(state,message)
		return
	_drop_lobby()
	_drop_surface()
	_drop_commerce()
	_drop_starter()
	_mount_route(state,"")
	_mount_starter(state)
	_draft_view.reveal(_draft_view.set_notice.bind(message))

## [param state] 当前已冻手牌。画外准备的实体会在路线牌落稳后从上方落下。
func _mount_starter(state: RiftRunState) -> void:
	if not is_instance_valid(_draft_view):
		_create_starter_stage()
	if not _draft_view.matches(state):
		_draft_view.prepare_round(state)

## 初始化唯一的布光和抓取舞台，可在大厅遮幕下开始预热。
func _create_starter_stage() -> void:
	_draft_view = StarterDraft.new()
	add_child(_draft_view)
	_draft_view.setup(requested.emit)

## [param state] 保存失败之后读回的快照，[param message] 原提示。候选仍一致则留在当前检视。
func reject_starter(state: RiftRunState,message: String) -> bool:
	if not is_instance_valid(_draft_view) or not _draft_view.matches(state) or not _publish_state(state):
		return false
	_draft_view.reject(message)
	return true

## [param state] 成功提交的新阶段，[param id] 已入账的卡，[param finished] 视觉收尾回调。
func complete_starter(state: RiftRunState,id: String,finished: Callable) -> bool:
	if not is_instance_valid(_draft_view) or not _begin_handoff(state,finished):
		return false
	var epoch: RefCounted=_presentation_epoch
	if not _draft_view.play_committed(id,_after_starter_toss.bind(state,epoch)):
		_presentation_epoch.revoke()
		return false
	if state.is_starter_draft():
		_draft_view.prepare_round(state)
	return true

## [param state] 新阶段，[param finished] 获得下一次操作权限时通知。
func _after_starter_toss(state: RiftRunState,epoch: RefCounted) -> void:
	if not _claim_handoff(state,epoch,"starter_toss"): return
	if not is_instance_valid(_draft_view):
		_recover_handoff(state,epoch)
		return
	if state.is_starter_draft():
		_draft_view.reveal(_finish_handoff.bind(state,epoch))
	else:
		_draft_view.dismiss(_open_confirmed_route.bind(state,epoch))

## [param state] 已正式冻结的路线，[param finished] 交还原路线操作。
func _open_confirmed_route(state: RiftRunState,epoch: RefCounted) -> void:
	if not _claim_handoff(state,epoch,"starter_route"): return
	if not is_instance_valid(_route_view):
		_recover_handoff(state,epoch)
		return
	_drop_starter()
	if not _route_view.reveal_after_draft(state,_finish_handoff.bind(state,epoch)):
		_mount_route(state,"")
		_finish_handoff(state,epoch)

## 回城或进入真正路线时释放整组实体、印面和原有检视捕获。
func _drop_starter() -> void:
	if is_instance_valid(_draft_view):
		remove_child(_draft_view)
		_draft_view.queue_free()
	_draft_view = null

## [param state] 已接受的检查点，[param gesture] 撕封方式，[param finished] 交还控制器的回调。
## 有大厅时才消费请求；新局与续局都使用已保存的真实目的地。
func play_journey_launch(state: RiftRunState, gesture: bool, finished: Callable) -> bool:
	if not _lobby or not is_instance_valid(_lobby_view) or state == null or _handoff_pending() or not ViewRevision.accepts(_state,state,true):
		return false
	var encounter: bool = EncounterDesk.accepts(state) # 续战直接把旅程照交给真实遭遇。
	var choice: bool = _is_choice_phase(state) # 原检查点照片可被任一实体选择桌接住。
	if not encounter and not choice and state.data.phase != RiftRunState.ROUTE and not state.is_starter_draft():
		# 继续房间等页面沿用原揭幕，只让照片停留在纸张尺度。
		var lens := _lobby_view._packet.config.duplicate() as RiftLaunchConfig # 仅适用于本次揭幕。
		lens.final_zoom = lens.packet_scale * 1.14
		_lobby_view._packet.config = lens
		return false
	# 抽卡期间先装配发牌桌，避免纹理首显与接手纸卡挤在同一帧。
	if not _begin_handoff(state,finished,true): return false
	var epoch: RefCounted=_presentation_epoch
	_prepare_launch_destination.call_deferred(state,encounter,choice,epoch)
	var crossing := LaunchCrossing.new() # 一次性纸张交接，不参与存档或路线抽选。
	_crossing=crossing
	add_child(crossing)
	crossing.play(_lobby_view, gesture, _show_launch_destination.bind(state,encounter,choice,epoch))
	return true

## [param state] 冻结去向，[param encounter] 是否续战，[param choice] 是否接到领奖或签契。先画在大厅下方。
func _prepare_launch_destination(state: RiftRunState,encounter: bool,choice: bool,epoch: RefCounted) -> void:
	if not _claim_handoff(state,epoch,"prepare_launch"): return
	if not is_instance_valid(_lobby_view):
		_recover_handoff(state,epoch)
		return
	var batch := ResourceBatch.new()
	_launch_batch = batch
	var paths: PackedStringArray = (
		EncounterDesk.arrival_resources(state) if encounter
		else _choice_resources(state) if choice
		else RiftRouteConfig.arrival_resources(RiftRoutePresentation.choices(state))
	) # 只取本次接手要用的桌面。
	if batch.start(paths, 2400) == OK:
		while batch.poll() == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
			if not _handoff_current(state,epoch) or _launch_batch!=batch or not is_instance_valid(_lobby_view):
				batch.abandon()
				return
	if not _handoff_current(state,epoch) or not is_instance_valid(_lobby_view): return
	if encounter:
		_mount_encounter(state,null)
		move_child(_encounter_view,_lobby_view.get_index())
	elif choice:
		var desk: Variant = _mount_choice_desk(state,{}) # 各桌面共用一个相纸交接入口。
		move_child(desk,_lobby_view.get_index())
		desk.prepare_table_light(RiftLaunchConfig.texture("background"))
	else:
		_mount_route(state, "", true)
		move_child(_route_view, _lobby_view.get_index())
		_route_view.prepare_table_light(RiftLaunchConfig.texture("background"))
	if not encounter and state.is_starter_draft():
		_mount_starter(state)
		# 大厅预热的舞台最初压在底下；现在画在路线前、封套后。
		var lobby_index := _lobby_view.get_index() # 如果舞台在前，移动它时大厅索引也会前移。
		move_child(_draft_view,lobby_index-int(_draft_view.get_index()<lobby_index))
	# 留出一帧让已装好的桌面在大厅下方先完成提交。
	await get_tree().process_frame
	if not _handoff_current(state,epoch) or _launch_batch!=batch: return
	_launch_batch = null
	launch_prepared.emit()

## [param pose] 抽出时的实际纸卡姿态，[param artwork] 纸卡的正面插画。
## [param state] 已接受的去向，[param encounter] 是否战斗房间，[param choice] 是否接到选择桌，[param finished] 真实牌面落稳后的回调。
func _show_launch_destination(pose: Dictionary, artwork: Texture2D,
		state: RiftRunState, encounter: bool, choice: bool, epoch: RefCounted) -> void:
	if not _claim_handoff(state,epoch,"land_launch"): return
	var destination: Control = _encounter_view if encounter else (_desk_at(state) if choice else _route_view)
	while _launch_batch != null or not is_instance_valid(destination):
		await get_tree().process_frame
		if not _handoff_current(state,epoch): return
		destination = _encounter_view if encounter else (_desk_at(state) if choice else _route_view)
	var finished: Callable=_finish_handoff.bind(state,epoch)
	_lobby = false
	_subpage = ""
	if encounter:
		_encounter_view.receive_photo(pose,artwork,finished)
	elif choice:
		_desk_at(state).enter({"pose":pose,"art":artwork},finished)
	else:
		var landed := _draft_view.reveal.bind(finished) if state.is_starter_draft() else finished # 运镜完成再真正放下实体候选。
		_route_view.play_deal(pose, artwork, landed)
	_drop_lobby()

## 离开场景就撤销未交付的资源准备，避免过时桌面在之后出现。
func _exit_tree() -> void:
	if _presentation_epoch!=null: _presentation_epoch.revoke()
	_presentation_epoch=null
	_presentation_replaced()

func _presentation_replaced() -> void:
	if _launch_batch != null:
		_launch_batch.abandon()
		_launch_batch = null

## 重读权威检查点时，整组旧演出及其输入一起撤销。
func _reset_interrupted_presentation() -> void:
	if is_instance_valid(_crossing):
		if _crossing.get_parent()==self: remove_child(_crossing)
		_crossing.queue_free()
	_crossing=null
	_drop_trial_desk()
	_drop_satchel()
	_drop_starter()
	_drop_trial_choice()
	_drop_level_choice()
	_drop_theme_choice()
	_drop_encounter()
	_drop_event()
	_drop_commerce()
	_drop_route()
	super._reset_interrupted_presentation()

## [param state] 冻结路线，[param message] 短反馈，[param deal_in] 是否等待开局镜头发牌。
func _mount_route(state: RiftRunState, message: String, deal_in: bool = false) -> void:
	_drop_route()
	_route_view = RiftRouteCanvas.new()
	add_child(_route_view)
	_route_view.setup(state, requested.emit, message, deal_in)
	_route_view._chrome.bag_hovered.connect(_peek_satchel)
	_route_view._chrome.before_pause = close_trial_before


## [param desk] 已建好但锁定的真实路线桌，[param visual] 同一张画卡在战场的最终姿态。
func _accept_battle_return(desk: RiftRouteCanvas,visual: Dictionary) -> void:
	var art: Texture2D = RiftRouteConfig.texture(str(visual.face)) # 与淡出阶段完全相同的印面。
	var card := RiftRouteCard.new() # 遮幕揭开前预置原姿态，正式发牌时无缝交换。
	card.back_texture = art
	card.shadow_texture = RiftRouteConfig.texture("shadow")
	card.set_pose(visual.pose)
	desk._camera.add_child(card)
	var transition: Node = get_parent().get_node_or_null("SceneTransition") # 揭幕与输入继续由正式切场器持有。
	if transition!=null and bool(transition.get("busy")):
		transition.revealed.connect(_play_battle_return.bind(desk,card,visual.pose,art),CONNECT_ONE_SHOT)
	else:
		_play_battle_return(desk,card,visual.pose,art)

## [param desk] 现有选关桌，[param card] 首帧承接的旧牌，[param pose] 同一牌姿，[param art] 同一颜色的纸面。
func _play_battle_return(desk: RiftRouteCanvas,card: RiftRouteCard,pose: Dictionary,art: Texture2D) -> void:
	if not is_instance_valid(desk) or desk!=_route_view:
		return
	card.hide()
	card.queue_free()
	desk.play_deal(pose,art,func(): pass)

## [param state] 已保存的选择检查点，[param message] 暂时失败时的短反馈。
func _show_desk_choice(state: RiftRunState,message: String) -> void:
	_lobby=false
	_subpage=""
	var desk: Variant=_desk_at(state) # 各实体选择桌共享相纸接入协议。
	if is_instance_valid(desk) and desk.matches(state):
		desk.reconcile(state,message)
		return
	_drop_lobby()
	_drop_route()
	_drop_starter()
	_drop_commerce()
	_drop_encounter()
	_drop_event()
	if not LevelChoice.accepts(state): _drop_level_choice()
	if not TrialChoice.accepts(state): _drop_trial_choice()
	if not ThemeChoice.accepts(state): _drop_theme_choice()
	var visual: Dictionary = RiftRunBattleBridge.take_return_visual(get_tree(),state) # 同一笔战果相纸只领取一次。
	var underlay: Control = _canvas # 兼容从旧公共页面进入的短交接。
	desk=_mount_choice_desk(state,visual)
	if is_instance_valid(underlay):
		underlay.mouse_behavior_recursive=Control.MOUSE_BEHAVIOR_DISABLED
		underlay.focus_behavior_recursive=Control.FOCUS_BEHAVIOR_DISABLED
		desk.cover_layout()
	var transition: Node = get_parent().get_node_or_null("SceneTransition") # 原切场器保持输入权。
	var enter: Callable = desk.enter.bind({},_drop_choice_underlay.bind(underlay)) # 揭幕完成才打开原实物。
	if transition!=null and bool(transition.get("busy")):
		transition.revealed.connect(enter,CONNECT_ONE_SHOT)
	else:
		enter.call()
	if not message.is_empty(): desk.reconcile(state,message)

## [param source] 被保留的旧页面。已替换的覆盖层不受影响。
func _drop_choice_underlay(source: Control) -> void:
	if is_instance_valid(source) and source==_canvas:
		_drop_surface()

## [param state] 已保存阶段。任意桌面选择都沿原件交接。
func _is_choice_phase(state: RiftRunState) -> bool:
	return LevelChoice.accepts(state) or TrialChoice.accepts(state) or ThemeChoice.accepts(state)

## [param state] 当前冻结候选。后台只准备实际会出现的面材。
func _choice_resources(state: RiftRunState) -> PackedStringArray:
	if ThemeChoice.accepts(state): return ThemeChoice.arrival_resources(state)
	if LevelChoice.accepts(state): return LevelChoice.arrival_resources(state)
	return TrialChoice.arrival_resources()

## [param state] 选择页的已存阶段。返回实现同一相纸协议的实际选择桌。
func _desk_at(state: RiftRunState) -> Variant:
	if LevelChoice.accepts(state): return _level_choice
	if TrialChoice.accepts(state): return _trial_choice
	if ThemeChoice.accepts(state): return _theme_choice
	return null

## 控制器只在当前桌面正在处理这笔选择时使用实物提交。
func has_desk_choice() -> bool:
	return is_instance_valid(_desk_at(_state))

## [param state] 已保存的选择阶段，[param visual] 接到手中时的原纸位置。
func _mount_choice_desk(state: RiftRunState,visual: Dictionary) -> Variant:
	if LevelChoice.accepts(state):
		_drop_level_choice()
		_level_choice=LevelChoice.new()
	elif ThemeChoice.accepts(state):
		_drop_theme_choice()
		_theme_choice=ThemeChoice.new()
	else:
		_drop_trial_choice()
		_trial_choice=TrialChoice.new()
	var desk: Variant = _desk_at(state) # 只创建实际被冻结的那一种桌。
	add_child(desk)
	desk.setup(state,requested.emit,visual)
	desk._chrome.bag_hovered.connect(_peek_satchel)
	desk._chrome.before_pause=close_trial_before
	return desk

## [param state] 真实已保存的去向，[param id] 已发放的奖励或已签的试炼，[param done] 接手后恢复输入。
func complete_desk_choice(state: RiftRunState,id: String,done: Callable) -> bool:
	var desk: Variant = _desk_at(_state) # 先捕获原选择桌，再发布已提交的下一份快照。
	if not is_instance_valid(desk) or not _begin_handoff(state,done):
		return false
	var epoch: RefCounted=_presentation_epoch
	if not desk.play_committed(state,id,_land_desk_choice.bind(desk,state,epoch)):
		_presentation_epoch.revoke()
		return false
	_prepare_choice_arrival(state,desk,epoch)
	return true

## [param state] 已保存的下一阶段，[param source] 正在收起的原选择桌。只预取接手所需的资源。
func _prepare_choice_arrival(state: RiftRunState,source: Control,epoch: RefCounted) -> void:
	if not _claim_handoff(state,epoch,"prepare_choice"): return
	var paths := PackedStringArray() # 双签同页等分支已经持有全部纸件。
	if state.data.phase==RiftRunState.ROUTE:
		paths=RiftRouteConfig.arrival_resources(RiftRoutePresentation.choices(state))
		for sound: String in ["hover","flip","slam","materialize"]: # 原发牌音色也提前取好。
			paths.append(RiftRouteConfig.ART+"route_"+sound+".ogg")
	elif EncounterDesk.accepts(state):
		paths=EncounterDesk.arrival_resources(state)
	elif _is_choice_phase(state) and (LevelChoice.accepts(state) or _desk_at(state)!=source):
		paths=_choice_resources(state)
	if paths.is_empty(): return
	var batch := ResourceBatch.new() # 与选中牌收合同时分帧读取，最后交接时持有强引用。
	_launch_batch=batch
	if batch.start(paths,1400)!=OK:
		_launch_batch=null
		return
	while batch.poll()==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		if _launch_batch!=batch or not is_instance_valid(source) or not _handoff_current(state,epoch):
			batch.abandon()
			return
	if not _handoff_current(state,epoch) or not is_instance_valid(source): return
	if state.data.phase==RiftRunState.ROUTE:
		_mount_route(state,"",true)
		move_child(_route_view,source.get_index())
	elif EncounterDesk.accepts(state):
		_mount_encounter(state,null)
		move_child(_encounter_view,source.get_index())
	elif _is_choice_phase(state) and _desk_at(state)!=source:
		move_child(_mount_choice_desk(state,{}),source.get_index())

## [param pose] 原来收好的物件姿态，[param art] 实物背面，[param source] 交接前的桌。
## [param state] 唯一已保存的下一阶段，[param done] 落定后恢复时钟。
func _land_desk_choice(pose: Dictionary,art: Texture2D,source: Control,state: RiftRunState,epoch: RefCounted) -> void:
	if not _claim_handoff(state,epoch,"land_choice"): return
	if not is_instance_valid(source):
		_recover_handoff(state,epoch)
		return
	if pose.is_empty():
		_finish_handoff(state,epoch)
		return
	while _launch_batch!=null and _launch_batch.is_running():
		await get_tree().process_frame
		if not _handoff_current(state,epoch) or not is_instance_valid(source): return
	var settled: Callable=_finish_handoff.bind(state,epoch)
	var carry := {"pose":pose,"art":art} # 位置、尺寸和同一张纸交给目的地。
	if LevelChoice.accepts(state) and source==_level_choice:
		_level_choice.next_round(state,carry,settled)
		_launch_batch=null
		return
	if state.data.phase==RiftRunState.ROUTE:
		if not is_instance_valid(_route_view): _mount_route(state,"",true)
		_route_view.play_deal(pose,art,settled,1.43)
	elif EncounterDesk.accepts(state):
		if not is_instance_valid(_encounter_view): _mount_encounter(state,null)
		_encounter_view.receive_photo(pose,art,settled)
	elif _is_choice_phase(state) and _desk_at(state)!=source:
		var successor: Variant = _desk_at(state) # 接住旧契纸时，新桌可能已在原图下面预备。
		if not is_instance_valid(successor): successor=_mount_choice_desk(state,carry)
		successor.enter(carry,settled)
	else:
		_launch_batch=null
		_recover_handoff(state,epoch)
		return
	if source==_level_choice:
		_drop_level_choice()
	elif source==_theme_choice:
		_drop_theme_choice()
	else:
		_drop_trial_choice()
	_launch_batch=null # 交给实际场景后才释放合板用的背景资源。

## 页面切换时释放签署桌及其一次性动效。
func _drop_trial_choice() -> void:
	if is_instance_valid(_trial_choice):
		remove_child(_trial_choice)
		_trial_choice.queue_free()
	_trial_choice=null

## 页面切换时释放奖励桌及其选中热区。
func _drop_level_choice() -> void:
	if is_instance_valid(_level_choice):
		remove_child(_level_choice)
		_level_choice.queue_free()
	_level_choice=null

## 换章完成后释放较大的原画；路线暂时持有选中的一张直至落稳。
func _drop_theme_choice() -> void:
	if is_instance_valid(_theme_choice):
		remove_child(_theme_choice)
		_theme_choice.queue_free()
	_theme_choice=null

## [param id] 已保存房间身份，[param done] 交接完毕后的回调，[param destination] 已提交的房间。
func complete_route(id: String,done: Callable,destination: RiftRunState) -> bool:
	if not is_instance_valid(_route_view) or destination==null or not _begin_handoff(destination,done):
		return false
	var epoch: RefCounted=_presentation_epoch
	var kind: String = str(destination.room_definition().get("kind",""))
	var commercial: bool=kind in ["shop","blacksmith"]
	var complete: Callable=_continue_commerce.bind(_route_view,destination,epoch) if commercial else _finish_handoff.bind(destination,epoch)
	if not _route_view.play_committed(id,complete):
		_presentation_epoch.revoke()
		return false
	if not commercial: return true
	_prepare_commerce(destination,_route_view,epoch)
	return true

## [param source] 已保存的房间，[param route] 仍在翻牌的路线桌。画外装配同一个正式可交易的房间。
func _prepare_commerce(source: RiftRunState,route: RiftRouteCanvas,epoch: RefCounted) -> void:
	if not _claim_handoff(source,epoch,"prepare_commerce"): return
	var host := RiftCommerceHost.new() # 翻面和入场期间保持输入关闭。
	_commerce_view=host
	host.process_mode=Node.PROCESS_MODE_DISABLED
	add_child(host)
	move_child(host,route.get_index())
	host.requested.connect(requested.emit)
	await host.setup(source,true)
	if _handoff_current(source,epoch) and (not is_instance_valid(host) or not host.entry_ready):
		_recover_handoff(source,epoch)

## [param route] 保有选中相纸的路线桌，[param done] 实景到位后的回调。
func _continue_commerce(route: RiftRouteCanvas,state: RiftRunState,epoch: RefCounted) -> void:
	if not _claim_handoff(state,epoch,"enter_commerce"): return
	var host: RiftCommerceHost=_commerce_view # 翻牌期间已开始布置实景，等实际首帧可用再交接。
	var tree: SceneTree=get_tree() # 页面提前离开时，不再尝试挂接过渡控件。
	while _handoff_current(state,epoch) and is_instance_valid(host) and _commerce_view==host and not host.entry_ready:
		await tree.process_frame
	if not _handoff_current(state,epoch): return
	if not is_instance_valid(host) or _commerce_view!=host or not is_instance_valid(route) or _route_view!=route:
		_recover_handoff(state,epoch)
		return
	var photo: RiftRouteCard=route.take_landed_card() # 展开过的同一张牌带着原位置、角度和印画继续走。
	var crossing := CommerceCrossing.new() # 双向使用同一条运镜曲线与桌面灯光。
	_crossing=crossing
	add_child(crossing)
	crossing.enter(route,host,photo,_finish_commerce_entry.bind(host,state,epoch))

## [param host] 接住相纸的同一房间，[param done] 此时恢复旅程计时并交还输入。
func _finish_commerce_entry(host: RiftCommerceHost,state: RiftRunState,epoch: RefCounted) -> void:
	if not _claim_handoff(state,epoch,"commerce_entered"): return
	if not is_instance_valid(host) or _commerce_view!=host:
		_recover_handoff(state,epoch)
		return
	_crossing=null
	_drop_route()
	host.process_mode=Node.PROCESS_MODE_INHERIT
	_finish_handoff(state,epoch)

## [param source] 离开后的存档，[param done] 下一手可操作时恢复控制器。已有待付费决定由事务层拒绝离开。
func leave_commerce(source: RiftRunState,done: Callable) -> bool:
	if not is_instance_valid(_commerce_view) or not _commerce_view.entry_ready or source==null or source.data.phase!=RiftRunState.ROUTE or not _begin_handoff(source,done):
		return false
	var host: RiftCommerceHost=_commerce_view # 已提交的房间保留实际画面，直到下一张桌准备完毕。
	host.mouse_behavior_recursive=Control.MOUSE_BEHAVIOR_DISABLED
	host.focus_behavior_recursive=Control.FOCUS_BEHAVIOR_DISABLED
	if host.room is RiftForgeRoom: (host.room as RiftForgeRoom).prepare_departure()
	host.physical.stop_inspect()
	host.physical.director.exit()
	_prepare_commerce_route(source,host,_presentation_epoch)
	return true

## [param source] 已冻结的下一手牌，[param host] 仍在屏幕上的房间，[param done] 发牌落稳后的回调。
func _prepare_commerce_route(source: RiftRunState,host: RiftCommerceHost,epoch: RefCounted) -> void:
	if not _claim_handoff(source,epoch,"prepare_departure"): return
	var tree: SceneTree=get_tree() # 即使页面提前结束，仍能取消当前局部加载批次。
	var batch := ResourceBatch.new() # 仅准备下一张桌马上要用的纹理及离场相纸。
	var paths: PackedStringArray=RiftRouteConfig.arrival_resources(RiftRoutePresentation.choices(source)) # 候选从真实存档读取。
	paths.append(RiftRouteConfig.texture_path("front_"+host.kind))
	if batch.start(paths,2400)==OK:
		while batch.poll()==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await tree.process_frame
			if not _handoff_current(source,epoch) or not is_instance_valid(host) or _commerce_view!=host:
				batch.abandon()
				return
	while _handoff_current(source,epoch) and is_instance_valid(host) and _commerce_view==host and host.physical.director.is_close:
		await tree.process_frame
	if not _handoff_current(source,epoch) or not is_instance_valid(host) or _commerce_view!=host:
		return
	_mount_route(source,"",true)
	var route: RiftRouteCanvas=_route_view # 相纸回到桌上以后才开始发新手牌。
	move_child(route,host.get_index())
	await RenderingServer.frame_post_draw
	if not _handoff_current(source,epoch) or not is_instance_valid(host) or _commerce_view!=host or _route_view!=route:
		return
	host.process_mode=Node.PROCESS_MODE_DISABLED
	var crossing := CommerceCrossing.new() # 保留相纸和真实场景的几何关系，沿入场取景反向退回。
	_crossing=crossing
	add_child(crossing)
	crossing.depart(route,host,_finish_commerce_route.bind(source,epoch))

## [param pose] 相纸真实末帧，[param art] 同一印画，[param source] 新路线存档，[param done] 发牌落稳后执行。
func _finish_commerce_route(pose: Dictionary,art: Texture2D,source: RiftRunState,epoch: RefCounted) -> void:
	if not _claim_handoff(source,epoch,"commerce_departed"): return
	if not is_instance_valid(_route_view):
		_recover_handoff(source,epoch)
		return
	_crossing=null
	_drop_commerce()
	_route_view.play_deal(pose,art,_finish_handoff.bind(source,epoch),1.4)

## [param state] 已存遭遇，[param message] 必要提示，[param transferring] 已从选关确认，直接承接进战动作。
func show_encounter(state: RiftRunState,message: String="",transferring: bool=false) -> void:
	if not EncounterDesk.accepts(state) or not _publish_state(state,_state==null): return
	_present_encounter(state,message,transferring)

func _present_encounter(state: RiftRunState,message: String,transferring: bool) -> void:
	_drop_satchel()
	_lobby=false
	_subpage=""
	if is_instance_valid(_encounter_view) and _encounter_view.matches(state):
		_encounter_view.reconcile(state,message)
		return
	var card: RiftRouteCard = _route_view.take_landed_card() if is_instance_valid(_route_view) else null # 同一翻开牌面保留实际姿势。
	_drop_lobby()
	_drop_starter()
	_drop_event()
	_drop_commerce()
	_drop_surface()
	_drop_route()
	_mount_encounter(state,card)
	if not transferring or card==null:
		_encounter_view.reveal(message)

## [param state] 已存遭遇，[param card] 原选关牌；预备时保持输入锁，等待大厅照片送达。
func _mount_encounter(state: RiftRunState,card: RiftRouteCard) -> void:
	_drop_encounter()
	_encounter_view=EncounterDesk.new()
	add_child(_encounter_view)
	_encounter_view.setup(state,card,requested.emit)
	_encounter_view._chrome.bag_hovered.connect(_peek_satchel)
	_encounter_view._chrome.before_pause = close_trial_before

## [param done] 接收遮幕接管时长的切场回调。只有当前真实遭遇拥有进战演出。
func approach_encounter(done: Callable) -> bool:
	if not is_instance_valid(_encounter_view):
		return false
	_encounter_view.approach(done)
	return true

## 离开遭遇时释放纸面和未完成的页内动作。
func _drop_encounter() -> void:
	if is_instance_valid(_encounter_view):
		remove_child(_encounter_view)
		_encounter_view.queue_free()
	_encounter_view=null

## [param state] 仓库已接纳的事件，[param message] 必要提示。由旧选关页交来真实纸牌。
func _show_event(state: RiftRunState,message: String) -> void:
	var same_room: bool=is_instance_valid(_event_view) and _event_view.matches(state)
	if same_room and _event_view.reconcile(state,message): return
	# 读回已提交回执或同房间新修订时，直接构建真实纸页，不重播领奖。
	var restored: bool=same_room or str(state.data.event.stage)!="choice"
	var card: RiftRouteCard = _route_view.take_landed_card() if is_instance_valid(_route_view) else null # 续局可以直接在桌上打开。
	_drop_event()
	_drop_lobby()
	_drop_starter()
	_drop_commerce()
	_drop_surface()
	_drop_route()
	_lobby = false
	_subpage = ""
	_event_view = EventChapter.new()
	add_child(_event_view)
	_event_view.setup(state,card,requested.emit,restored,message)

## [param state] 已提交的下一阶段，[param finished] 真实接合后的解锁回调。
func complete_event(state: RiftRunState,finished: Callable) -> bool:
	if not is_instance_valid(_event_view) or state==null or not ViewRevision.advances(_event_view._state,state):
		return false
	if RiftEventFlow.active(state) and not _event_view.matches(state): return false
	if not _begin_handoff(state,finished): return false
	var epoch: RefCounted=_presentation_epoch
	if RiftEventFlow.active(state):
		if _event_view.accept(state,_finish_handoff.bind(state,epoch)): return true
		_presentation_epoch.revoke()
		return false
	if state.data.phase==RiftRunState.ROUTE:
		_prepare_event_route(state,epoch)
	else:
		_event_view.depart(_close_event.bind(state,epoch))
	return true

## [param state] 读回的真实快照，[param message] 失败反馈。
func reject_event(state: RiftRunState,message: String) -> bool:
	if message.is_empty() or not is_instance_valid(_event_view) or _handoff_pending() or not ViewRevision.accepts(_state,state): return false
	if not _event_view.reconcile(state,message): return false
	return _publish_state(state)

## [param state] 已保存的下一条路线，[param finished] 发牌结束时交还输入。
## 纸页承接资源准备，收纸和发牌之间只交换已装好的桌面。
func _prepare_event_route(state: RiftRunState,epoch: RefCounted) -> void:
	if not _claim_handoff(state,epoch,"prepare_event_route"): return
	var chapter: EventChapter = _event_view # 退出此章时丢弃未交付的批次。
	var batch := ResourceBatch.new() # 与大厅到路线共用有限加载门面。
	var paths: PackedStringArray = RiftRouteConfig.arrival_resources(RiftRoutePresentation.choices(state)) # 只预取已冻结路线会用的牌背。
	if batch.start(paths,2400)==OK:
		while batch.poll()==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
			if not _handoff_current(state,epoch) or not is_instance_valid(chapter) or _event_view!=chapter:
				batch.abandon()
				return
	if not _handoff_current(state,epoch) or not is_instance_valid(chapter) or _event_view!=chapter: return
	_mount_route(state,"",true)
	move_child(_route_view,chapter.get_index())
	await get_tree().process_frame
	if _handoff_current(state,epoch) and is_instance_valid(chapter) and _event_view==chapter:
		chapter.depart(_close_event.bind(state,epoch))

## [param state] 已完成本房后的正式去向，[param finished] 接合结束才开放输入。
func _close_event(state: RiftRunState,epoch: RefCounted) -> void:
	if not _claim_handoff(state,epoch,"event_departed"): return
	_drop_event()
	if state.data.phase==RiftRunState.ROUTE and is_instance_valid(_route_view):
		_route_view.deal_after_chapter(_finish_handoff.bind(state,epoch))
	else:
		_recover_handoff(state,epoch)

## 放下阅读区及其一次性动效，不影响已保存回执。
func _drop_event() -> void:
	if is_instance_valid(_event_view):
		remove_child(_event_view)
		_event_view.queue_free()
	_event_view = null

## 选关试提与实际开包沿用同一组访问条件。
func _can_present_satchel() -> bool:
	return not _handoff_pending() and _state != null and not _lobby and not _state.is_starter_draft() \
		and _state.data.phase != RiftRunState.FINISHED and not RiftCommerceFlow.pending(_state) and not RiftEventFlow.active(_state)

## [param active] 路线工具的悬停状态；鼠标移走时原位收回。
func _peek_satchel(active: bool) -> void:
	if active:
		var has_table: bool = is_instance_valid(_route_view) or is_instance_valid(_encounter_view) or has_desk_choice() # 共享桌角的背包试提。
		if is_instance_valid(_trial_desk) or not has_table or not _can_present_satchel():
			return
		_ensure_satchel()
	if is_instance_valid(_satchel):
		_satchel.peek(active)

## 第一次试提或开包时挂载袋体，后续鼠标交接维持同一物件。
func _ensure_satchel() -> void:
	if is_instance_valid(_satchel):
		return
	_satchel = Satchel.new()
	_satchel.closed.connect(_close_satchel)
	add_child(_satchel)

## 从路线牌、商业桌或房间页原位打开背包，装配仍提交给游玩控制器。
func show_inventory() -> void:
	if is_instance_valid(_trial_desk) or is_instance_valid(_inventory) or not _can_present_satchel():
		return
	if is_instance_valid(_commerce_view) and not _commerce_view.entry_ready: return
	var source: Control = _canvas # 普通房间沿用原台面。
	if is_instance_valid(_route_view):
		source = _route_view
	elif is_instance_valid(_encounter_view):
		source = _encounter_view
	elif is_instance_valid(_commerce_view):
		source = _commerce_view
	elif has_desk_choice():
		source = _desk_at(_state)
	_ensure_satchel()
	_satchel.setup(_state, source, _equip_from_satchel)
	_inventory = _satchel.inventory
	RiftTutorialCue.complete(source,"rift_bag")

## [param uid] 基座身份，[param slot] 零基槽索引，[param projectile] 空值卸下。
func _equip_from_satchel(uid: String, slot: int, projectile: String) -> void:
	requested.emit("equip", uid, {"slot": slot, "projectile": projectile})

## 收合后只更新原商业桌的真实构筑，路线牌留在原姿态。
func _close_satchel() -> void:
	_drop_satchel()
	if is_instance_valid(_route_view) and _state!=null:
		_route_view._chrome.update_state(_state)
	if is_instance_valid(_commerce_view) and _commerce_view.matches(_state):
		_commerce_view.reconcile(_state, "")
	if is_instance_valid(_encounter_view) and _encounter_view.matches(_state):
		_encounter_view.reconcile(_state,"")
	var desk: Variant = _desk_at(_state) # 关闭背包时更新正在读的真实选择。
	if is_instance_valid(desk) and desk.matches(_state):
		desk.reconcile(_state,"")

## 切换页或收合完成时同步释放弹层与它的输入锁。
func _drop_satchel() -> void:
	if not is_instance_valid(_satchel):
		return
	_satchel.release_source()
	remove_child(_satchel)
	_satchel.queue_free()
	_satchel = null
	_inventory = null

## 只读试炼与奇遇合同在原地点展开，关闭后继续操作同一房间。
func show_contracts() -> void:
	if _state == null or _lobby or _state.is_starter_draft() or _state.data.phase == RiftRunState.FINISHED:
		return
	if is_instance_valid(_trial_desk):
		_trial_desk.dismiss()
		return
	if is_instance_valid(_inventory):
		return
	_drop_satchel()
	var source: Control = _canvas # 常规房间直接保留它的公共画布。
	if is_instance_valid(_route_view):
		if _route_view._pending:
			return
		source = _route_view
	elif is_instance_valid(_encounter_view):
		source = _encounter_view
	elif is_instance_valid(_commerce_view):
		source = _commerce_view
	elif has_desk_choice():
		source = _desk_at(_state)
	elif not is_instance_valid(source):
		source = get_child(-1) as Control # 事件原位页没有公共画布，当前章节是最后挂载的前景。
	if not is_instance_valid(source):
		return
	_trial_desk = TrialDesk.new()
	_trial_desk.closed.connect(_drop_trial_desk)
	add_child(_trial_desk)
	_trial_desk.setup(_state, source)
	RiftTutorialCue.offer(_trial_desk,"rift_contracts","试炼持续生效")

## [param action] 原页面的操作。返回是否已经交给试炼册，收回时才执行。
func close_trial_before(action: Callable) -> bool:
	if not is_instance_valid(_trial_desk):
		return false
	_trial_desk.dismiss(action)
	return true

## 复位原来的房间控制与卡片，无需重建或再次读取存档。
func _drop_trial_desk() -> void:
	if not is_instance_valid(_trial_desk):
		return
	_trial_desk.release_source()
	remove_child(_trial_desk)
	_trial_desk.queue_free()
	_trial_desk = null

## [param page] 切换其它子页时先释放临时前景与旧房间。
func _open_page(page: String) -> void:
	_drop_trial_desk()
	_drop_satchel()
	_drop_trial_choice()
	_drop_level_choice()
	_drop_theme_choice()
	_drop_encounter()
	_drop_event()
	_drop_commerce()
	_drop_route()
	super._open_page(page)

## 页面切换释放旧牌与按页纹理，不把下一房资源滞留在公共壳。
func _drop_route() -> void:
	if is_instance_valid(_satchel) and not is_instance_valid(_inventory):
		_drop_satchel()
	if is_instance_valid(_route_view):
		remove_child(_route_view)
		_route_view.queue_free()
	_route_view = null

## 推进页不承接旧公共状态栏、中央进度格和底部胶囊操作栏。
func _drop_surface() -> void:
	_release_inventory()
	if is_instance_valid(_canvas):
		remove_child(_canvas)
		_canvas.queue_free()
	_canvas = null
	_header = null
	_body = null
	_status = null
	_footer = null
	_assembly_shell = null
	theme = null

## [param source] 已提交快照，[param accepted] 事务结果，[param message] 失败说明。只在商业房间原位承接。
func complete_commerce(source: RiftRunState,accepted: bool,message: String="") -> bool:
	if not is_instance_valid(_commerce_view) or not _commerce_view.entry_ready or source==null: return false
	if not _commerce_view.matches(source) or not ViewRevision.accepts(_commerce_view.state,source): return false
	if accepted and not ViewRevision.advances(_state,source): return false
	if not _publish_state(source): return false
	_drop_satchel()
	return _commerce_view.receive(source,accepted,message)

## 进入其他页面释放房间的工具和底景，已保存的加工结果不会随之丢失。
func _drop_commerce() -> void:
	if is_instance_valid(_commerce_view):
		remove_child(_commerce_view)
		_commerce_view.queue_free()
	_commerce_view=null
