## 独立全屏大厅。仅消费真实快照，使用批准样片的环境、纸张和动画。
extends Control
class_name RiftLobbyView

## 只在玩家要求放弃时创建的纸签。
const AbandonPrompt=preload("res://scripts/rift/ui/production/rift_launch_abandon_prompt.gd")

var _profile: RiftLaunchConfig
var _design: Control
var _packet: RiftLaunchPacket
var _chrome: RiftLaunchChrome
var _gesture: RiftLaunchGesture
var _motion: RiftLaunchMotion
var _hint: Label
var _requested: Callable
var _model: Dictionary
var _pending: bool=false
var _sound: bool=true
var _hovered: bool=false
var _pull_step: int=-1
## 大厅淡入时间轴；确认后不与照片的离桌透明度叠加。
var _intro: Tween
## 当前模态确认；显示与收起期间都独占大厅输入。
var _abandon_prompt: AbandonPrompt

func setup(state: RiftRunState,checkpoint_kind: int,ledger: Dictionary,requested: Callable,message: String="") -> void:
	Global.mobile.use_wide(self)
	_requested=requested
	_model=RiftLaunchPresentation.build(state,checkpoint_kind,ledger,message)
	_profile=RiftLaunchConfig.get_profile()
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	_design=Control.new()
	_design.size=RiftLaunchConfig.DESIGN
	_design.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_design.clip_contents=true
	add_child(_design)
	var background:=TextureRect.new()
	background.texture=RiftLaunchConfig.texture("background")
	background.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode=TextureRect.STRETCH_SCALE
	background.size=RiftLaunchConfig.DESIGN
	background.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if Global.mobile.enabled:
		# 照片与信封保留原手势投影，独立铺开可裁切的桌面背景。
		add_child(background)
		move_child(background, 0)
		background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		Global.mobile.layout_changed.connect(_fit)
	else:
		_design.add_child(background)
	_chrome=RiftLaunchChrome.new()
	_chrome.size=RiftLaunchConfig.DESIGN
	_design.add_child(_chrome)
	_chrome.setup(_profile,_model)
	_chrome.primary.connect(_activate.bind(false))
	_chrome.exit_requested.connect(func(): _requested.call("exit","",{}))
	_chrome.journal.connect(func(): _requested.call("history","",{}))
	_chrome.almanac_requested.connect(func(): _requested.call("almanac","",{}))
	_chrome.guide_requested.connect(func(): _requested.call("guide","",{}))
	_chrome.last_result.connect(func(): _requested.call("continue","",{}))
	_chrome.audio_toggled.connect(_toggle_sound)
	_chrome.abandon_requested.connect(_confirm_abandon)
	_packet=RiftLaunchPacket.new()
	_packet.size=RiftLaunchConfig.DESIGN
	_design.add_child(_packet)
	_packet.setup(_profile,bool(_model.sealed))
	if not bool(_model.gesture): _packet.modulate=Color(.72,.72,.68,1)
	_gesture=RiftLaunchGesture.new()
	_gesture.position=_profile.packet_center+Vector2(-327,-338).rotated(_profile.packet_angle)*_profile.packet_scale
	_gesture.rotation=_profile.packet_angle
	_gesture.scale=Vector2.ONE*_profile.packet_scale
	_gesture.size=Vector2(654,686)
	_design.add_child(_gesture)
	_gesture.setup(_profile,bool(_model.gesture),bool(_model.sealed))
	if Global.mobile.enabled:
		Global.mobile.input_interrupted.connect(_gesture.cancel)
	_motion=RiftLaunchMotion.new(self,_packet,_profile,_visual_changed,_cue)
	_gesture.hover_changed.connect(_hover)
	_gesture.contacted.connect(func(): _pull_step=-1; _cue("launch_touch"))
	_gesture.pulled.connect(_pulled)
	_gesture.released.connect(_released)
	_hint=RiftUiStyle.label(_design,Global.localization.revision_text("ui.rift.ui.production.rift_lobby_view.setup", "向右撕开   →"),21,Color("e1dbc3"))
	_hint.theme=_chrome.theme
	_hint.size=Vector2(310,60) if Global.mobile.enabled else Vector2(210,42)
	if Global.mobile.enabled:
		_hint.add_theme_font_size_override("font_size",Global.mobile.font_size(21,31,38))
	_hint.hide()
	resized.connect(_fit)
	_fit()
	# Only initial entrance fades. No ambient loop, perpetual Tween or process callback.
	_chrome.modulate.a=0
	_packet.modulate.a=0 if bool(_model.gesture) else .72
	_intro=create_tween().set_ignore_time_scale(true).set_parallel()
	_intro.tween_property(_chrome,"modulate:a",1.0,_profile.intro_seconds).set_trans(Tween.TRANS_SINE)
	_intro.tween_property(_packet,"modulate:a",1.0 if bool(_model.gesture) else .72,_profile.intro_seconds).set_trans(Tween.TRANS_SINE)
	_intro.finished.connect(_tutorial_intro,CONNECT_ONE_SHOT)
	if not Global.mobile.touch and not Input.get_connected_joypads().is_empty() and bool(_model.enabled): _chrome._main.grab_focus.call_deferred()

func _fit() -> void:
	if _design==null or not is_inside_tree(): return
	if Global.mobile.enabled:
		Global.mobile.fit(_design,RiftLaunchConfig.DESIGN,0)
		return
	var factor: float=minf(size.x/RiftLaunchConfig.DESIGN.x,size.y/RiftLaunchConfig.DESIGN.y)
	_design.scale=Vector2.ONE*factor
	_design.position=(size-RiftLaunchConfig.DESIGN*factor)*.5

func _hover(value: bool) -> void:
	if _pending or is_instance_valid(_abandon_prompt): return
	_hovered=value
	_motion.hover(value)
	_visual_changed()

func _pulled(value: float) -> void:
	if _pending or is_instance_valid(_abandon_prompt): return
	_motion.pull(value)
	var step: int=floori(value*5.0)
	if step>_pull_step and value>.015:
		_cue("launch_tension" if step==0 else "launch_tear")
		_pull_step=step

func _released(commit: bool,gesture: bool) -> void:
	if _pending or is_instance_valid(_abandon_prompt): return
	if commit:
		_activate(gesture)
	else:
		_hovered=false
		_motion.cancel()
		_visual_changed()

func _activate(gesture: bool) -> void:
	if _pending or is_instance_valid(_abandon_prompt) or not bool(_model.enabled): return
	_pending=true
	_gesture.enabled=false
	_chrome.lock()
	_hint.hide()
	if not gesture: _cue("launch_touch")
	_requested.call(str(_model.command),"",{"ritual":true,"gesture":gesture})

## 显示放弃确认；收起前锁住原照片和导航，尚未向仓库提交。
func _confirm_abandon() -> void:
	if _pending or is_instance_valid(_abandon_prompt) or not bool(_model.can_abandon): return
	_abandon_prompt=AbandonPrompt.new()
	_chrome.lock()
	_gesture.enabled=false
	_gesture.cancel()
	_hovered=false
	_motion.hover(false)
	_hint.hide()
	_design.add_child(_abandon_prompt)
	_abandon_prompt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_abandon_prompt.answered.connect(_answer_abandon)
	_abandon_prompt.present(_chrome.abandon_anchor(),_chrome.theme,str(_model.abandon_command)=="discard_checkpoint")
	_cue("launch_touch")

## [param abandon] 保留会恢复原输入，确认会等待控制器完成唯一事务。
func _answer_abandon(abandon: bool) -> void:
	_abandon_prompt=null
	if abandon:
		_pending=true
		_requested.call(str(_model.abandon_command),"",{"ritual":true})
		return
	_gesture.enabled=bool(_model.gesture)
	_chrome.unlock()
	_chrome.focus_abandon()

## 结算首帧复制原相片所在的画幅，交还相片前保持同一桌面和输入锁。
func take_abandon_photo() -> Dictionary:
	_pending=true
	_gesture.enabled=false
	_chrome.lock()
	_hint.hide()
	if _intro.is_valid(): _intro.kill()
	_chrome.modulate.a=1.0
	_chrome.fade_journey(0.0)
	if not is_instance_valid(_packet): return {}
	var center: Vector2=_packet.pack_point(Vector2(0,14)) # 使用旧照片真实纸心与缩放。
	var factor: float=_profile.packet_scale # 同一 1920 × 1080 设计坐标。
	var carry: Dictionary={"art":_packet._card,"pose":{"x":center.x,"y":center.y,"w":572.0*factor,"h":608.0*factor,"rz":_packet.angle(),"alpha":_packet.modulate.a}} # 接收侧使用同一张原始相纸。
	_packet.hide()
	_packet.queue_free()
	_packet=null
	_motion=null
	return carry

## 返回时纸套与大厅静态封套使用同一比例、角度和落点。
func fresh_envelope_pose() -> Dictionary:
	return {"center":_profile.packet_center,"scale":_profile.packet_scale,"angle":_profile.packet_angle}

## [param state] 已结算旅程，[param ledger] 已更新账本，[param done] 封套落桌后的回调。
## [param already_landed] 结算上的同一只封套已滑到大厅定位，直接接住它。
func play_abandon_delivery(state: RiftRunState,ledger: Dictionary,done: Callable,already_landed: bool=false) -> void:
	_pending=true
	_gesture.enabled=false
	_chrome.lock()
	if _intro.is_valid(): _intro.kill()
	_chrome.modulate.a=1.0
	var model: Dictionary=RiftLaunchPresentation.build(state,RiftCheckpointRead.Kind.FINISHED,ledger,"") # 根据持久化结果生成新的拆封状态。
	if not is_instance_valid(_packet):
		_packet=RiftLaunchPacket.new()
		_packet.size=RiftLaunchConfig.DESIGN
		_packet.setup(_profile,true)
		_design.add_child(_packet)
		_design.move_child(_packet,_gesture.get_index())
	_packet.modulate.a=1.0
	_motion=RiftLaunchMotion.new(self,_packet,_profile,_visual_changed,_cue)
	if already_landed:
		_receive_packet(model,done)
	else:
		_motion.deliver_packet(_receive_packet.bind(model,done))

## [param model] 落桌后的呈现状态，[param done] 释放控制器的提交锁。
func _receive_packet(model: Dictionary,done: Callable) -> void:
	_model=model
	_gesture.sealed=bool(_model.sealed)
	_gesture.enabled=bool(_model.gesture)
	_pending=false
	_chrome.apply_model(_model)
	_chrome.unlock()
	_chrome.fade_journey(1.0)
	if not Input.get_connected_joypads().is_empty(): _chrome._main.grab_focus()
	done.call()

## 控制器确认保存之后才播放完成动作，时间轴结束后才启动真实页面时钟。
func play_committed(gesture: bool,done: Callable) -> void:
	_pending=true
	_gesture.enabled=false
	_chrome.lock()
	_hint.hide()
	_motion.finish(gesture,done)

func _visual_changed() -> void:
	if _hint==null: return
	_chrome.modulate.a=(1-.80*_packet.extract)*(1-_packet.enter)
	_hint.visible=not has_node(RiftTutorialCue.KEY) and _hovered and bool(_model.sealed) and not _pending and _packet.tear<.035 and _packet.tension<.01
	_hint.position=_packet.pack_point(Vector2(-200,-360))-Vector2(0,21)

func _toggle_sound() -> void:
	_sound=not _sound
	_chrome.set_sound(_sound)
	if not _sound:
		var fx:=RiftUiFeedback.find_for(self)
		if fx!=null: fx.stop_active()

func _cue(key: String) -> void:
	if _sound: RiftUiFeedback.cue(self,key)

## 动画结束后才在真实信封上提示手势。
func _tutorial_intro() -> void:
	if _pending or not bool(_model.gesture) or not bool(_model.sealed): return
	var guide_available := func(): return not _pending and not is_instance_valid(_abandon_prompt) and not _gesture.is_holding() # 实际按住封套时让出动画。
	RiftTutorialCue.offer(self, "rift_lobby", "按住封条向右拖", [_gesture], false, guide_available, _seal_trace)
	_visual_changed()

## 投影当前信封真实的封条，纳入悬浮时改变的角度和位置。两个端点均使用视口坐标。
func _seal_trace() -> PackedVector2Array:
	var seam := Vector2(RiftLaunchPacket.L, RiftLaunchPacket.TEAR) # 从封条左侧开始。
	var stroke: float = _profile.drag_distance * _profile.commit_threshold # 足以撕开封条的拖动距离。
	var to_viewport: Transform2D = _packet.get_global_transform_with_canvas() # 纸面位置先由其自身的实物变换计算。
	return PackedVector2Array([
		to_viewport * _packet.pack_point(seam),
		to_viewport * _packet.pack_point(seam + Vector2(stroke, 0)),
	])
