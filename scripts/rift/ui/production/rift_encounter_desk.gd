## 战斗门前的温室桌。保留真实去向和原纸牌，加载失败时接回同一张牌。
extends Control

## 牌桌复用相同的安全区、背景与说明字号规则。
const Phone := preload("res://scripts/rift/ui/production/rift_mobile_desk.gd")

## 真实牌的落点及朝向，使用选关舞台坐标和弧度。
const REST := {"x":1274.0,"y":543.0,"w":514.0,"h":771.0,"rx":-.032,"ry":PI-.052,"rz":-.105}
## 镜头前收束的深度与角度。主体保留原卡尺寸，只改变相机中的大小。
const THRESHOLD := {"x":960.0,"y":548.0,"z":570.0,"rx":0.0,"ry":PI,"rz":0.0}
## 推近总时长，单位秒。画面运动持续到遮幕完全接手。
const APPROACH_SECONDS: float = .54
## 从推近开始到发出切场请求的秒数，让真实资源准备与末段动作重叠。
const COVER_START_SECONDS: float = .21

## 当前已保存遭遇的权威快照。
var _state: RiftRunState
## 所有物件、字和热区共用选关比例。
var _stage: Control
## 大厅与选关共享木纹，交接期间才改变窗光。
var _table: TextureRect
## 从选关接过的原牌，或从大厅原位接过的照片。
var _card: RiftRouteCard
## 静止时真正可见的收束姿态。
var _rest: Dictionary
## 地点、名称和简洁的单一主操作。
var _copy: Control
## 真实开始战斗，入场和退回过程中锁定。
var _enter: Button
var _accept_defeat: Button
## 按需出现的失败提示。
var _notice: Label
## 背包、试炼和返回沿用选关的工具图标。
var _chrome: RiftRouteChrome
## 承接大厅窗光的材质，落定后释放。
var _light: ShaderMaterial
## 每次只允许一段动画推动原照片。
var _motion: Tween
## 文字和控件不提前接收输入。
var _locked: bool = true
## 场景准备失败时需沿当前姿态撤回。
var _departing: bool = false

## [param state] 只有已选中的真实战斗或守关者使用这张桌。
static func accepts(state: RiftRunState) -> bool:
	return state!=null and (
		state.data.phase==RiftRunState.BOSS
		or state.data.phase==RiftRunState.ROOM and RiftRunRules.is_combat(str(state.room_definition().get("kind","")))
	)

## [param state] 确认续战后的首屏只准备实际纸面资源，不请求关卡内容。
static func arrival_resources(state: RiftRunState) -> PackedStringArray:
	return PackedStringArray([RiftRouteConfig.texture_path("table"),RiftRouteConfig.texture_path("shadow"),
		RiftRouteConfig.texture_path(_face(state)),RiftRouteConfig.ART+"RiftSerif.otf"])

## [param state] 当前遭遇。首领用已有王冠牌面，不借用其他敌人肖像。
static func _face(state: RiftRunState) -> String:
	var kind: String = str(state.room_definition().kind) # 从真实房间读取战斗品类。
	return "back_elite" if kind=="boss" else "front_"+kind

## [param state] 权威快照，[param original] 选关翻开的实物，[param requested] 玩法意图。
func setup(state: RiftRunState,original: RiftRouteCard,requested: Callable) -> void:
	_state = state
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_stage=Control.new()
	_stage.size=RiftRouteConfig.DESIGN
	_stage.clip_contents=true
	_stage.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_table=TextureRect.new()
	_table.texture=RiftRouteConfig.texture("table")
	_table.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	_table.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_table.size=RiftRouteConfig.DESIGN
	_table.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_table)
	_card=original
	if _card==null:
		_card=RiftRouteCard.new()
		_card.front_texture=RiftRouteConfig.texture(_face(state))
		_card.shadow_texture=RiftRouteConfig.texture("shadow")
		_card.set_pose({"alpha":0.0,"ry":PI})
	_stage.add_child(_card)
	_rest=RiftRouteProjection.normalized(REST)
	_build_copy(state.room_definition(),requested)
	_chrome=RiftRouteChrome.new()
	_stage.add_child(_chrome)
	_chrome.setup(state,requested,true)
	_chrome.overlay_changed.connect(_sync_button)
	_copy.modulate.a=0.0
	_chrome.modulate.a=0.0
	_lock(true)
	if Global.mobile.enabled:
		Global.mobile.use_wide(self)
		Global.mobile.layout_changed.connect(_fit)
	resized.connect(_fit)
	_fit()

## [param room] 已确认的遭遇，[param requested] 同一战斗意图。
func _build_copy(room: Dictionary,requested: Callable) -> void:
	_copy=Control.new()
	_copy.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_copy)
	var title: String = str(room.label).trim_prefix("战斗 · ") # 精英和守关者身份仍按真实名字显示。
	var region: String = AdventureStageRegistry.display_name(int(room.get("stage",0))) # 与将进入的实际地点一致。
	var boss: bool = str(room.kind)=="boss" # 只有实际会终结旅程的遭遇显示风险。
	if not region.is_empty():
		var location: Label=RiftRouteConfig.caption(_copy,region,Vector2(226,375),Vector2(650,48),Global.mobile.font_size(30,36,41)) # 印在主标题上方的地名。
		location.add_theme_color_override("font_color",RiftRouteConfig.MUTED.lightened(.17))
	var heading: Label=RiftRouteConfig.caption(_copy,title,Vector2(220,425),Vector2(686,98),76) # 大标题留出完整的中文行宽。
	heading.add_theme_color_override("font_color",Color("ede8d4"))
	if boss:
		var warning: Label=RiftRouteConfig.caption(_copy,"战败将结束旅程",Vector2(226,537),Vector2(630,46),Global.mobile.font_size(27,33,37)) # 唯一需要提前确认的额外规则。
		warning.add_theme_color_override("font_color",Color("e1b5a2"))
	_enter=Button.new()
	_enter.position=Vector2(218,608 if boss else 575)
	_enter.size=Vector2(344,96) if Global.mobile.enabled else Vector2(269,72)
	_enter.text=Global.localization.revision_text("ui.rift.ui.production.rift_encounter_desk._build_copy", "挑战首领     →") if boss else Global.localization.revision_text("ui.rift.ui.production.rift_encounter_desk._build_copy", "进入战场     →")
	_enter.alignment=HORIZONTAL_ALIGNMENT_LEFT
	_enter.accessibility_name=Global.localization.revision_text("ui.rift.ui.production.rift_encounter_desk._build_copy", "挑战首领") if boss else Global.localization.revision_text("ui.rift.ui.production.rift_encounter_desk._build_copy", "进入战场")
	_enter.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	_enter.add_theme_font_override("font",RiftRouteConfig.font())
	_enter.add_theme_font_size_override("font_size",Global.mobile.font_size(36,41,47))
	for mode: String in ["font_color","font_hover_color","font_focus_color","font_pressed_color","font_disabled_color"]: # 等待时同一行不会切换成另一种字面。
		_enter.add_theme_color_override(mode,Color("eee7cf") if mode=="font_hover_color" else RiftRouteConfig.INK)
	_enter.add_theme_stylebox_override("normal",_edge(Color.TRANSPARENT,Color("#b8bc9670")))
	_enter.add_theme_stylebox_override("disabled",_edge(Color.TRANSPARENT,Color("#b8bc9650")))
	_enter.add_theme_stylebox_override("hover",_edge(Color("#a5b09f15"),Color("b9c3a3")))
	_enter.add_theme_stylebox_override("pressed",_edge(Color("#a5b09f27"),Color("d0d4b6")))
	_enter.add_theme_stylebox_override("focus",_edge(Color.TRANSPARENT,Color("d0d4b6")))
	_copy.add_child(_enter)
	if RiftEventJourney.pending_rewind(_state):
		_enter.text=Global.localization.revision_text("ui.rift.ui.production.rift_encounter_desk._build_copy", "使用回溯     →")
		_enter.accessibility_name=Global.localization.revision_text("ui.rift.ui.production.rift_encounter_desk._build_copy", "使用回溯")
		_enter.pressed.connect(requested.bind("rewind","use",{}))
		_accept_defeat=_enter.duplicate(0) as Button
		_accept_defeat.position=_enter.position+Vector2(370 if Global.mobile.enabled else 285,0)
		_accept_defeat.text=Global.localization.revision_text("ui.rift.ui.production.rift_encounter_desk._build_copy", "接受失败")
		_accept_defeat.accessibility_name=Global.localization.revision_text("ui.rift.ui.production.rift_encounter_desk._build_copy", "接受失败")
		_copy.add_child(_accept_defeat)
		_accept_defeat.pressed.connect(requested.bind("rewind","accept",{}))
		var info: Label=RiftRouteConfig.caption(_copy,"回溯剩余 %d 次 · 当前战败尚未扣命"%int(_state.data.event_perks.rewinds),Vector2(226,537),Vector2(650,46),Global.mobile.font_size(27,33,37)) # 在决定接受战败前展示实际可用的回溯次数。
		info.add_theme_color_override("font_color",Color("e1b5a2"))
	else:
		_enter.pressed.connect(requested.bind("battle","",{}))
	_notice=RiftRouteConfig.caption(_copy,"",Vector2(226,_enter.position.y+104),Vector2(637,65),25)
	_notice.add_theme_color_override("font_color",Color("e1b5a2"))
	_notice.hide()

## [param fill] 纸下的轻压底色，[param ink] 同大厅主操作的细下划线。
func _edge(fill: Color,ink: Color) -> StyleBoxFlat:
	var style:=StyleBoxFlat.new() # 沿用大厅的细线热区，只有指向时出现淡底。
	style.bg_color=fill
	style.border_color=ink
	style.border_width_bottom=1
	style.content_margin_left=8.0
	return style

## [param state] 比较实际房间身份；存档版本变化不会重建纸牌。
func matches(state: RiftRunState) -> bool:
	return (
		accepts(state) and state.data.run_id==_state.data.run_id and state.data.phase==_state.data.phase
		and state.data.floor==_state.data.floor and state.data.room==_state.data.room
		and state.data.selected==_state.data.selected and state.data.get("boss_id")==_state.data.get("boss_id")
		and RiftEventJourney.pending_rewind(state)==RiftEventJourney.pending_rewind(_state)
	)

## [param state] 当前真实存档，[param message] 必要失败说明。
func reconcile(state: RiftRunState,message: String) -> void:
	if not matches(state) or not preload("res://scripts/rift/ui/production/rift_view_revision.gd").accepts(_state,state): return
	_state=state
	_chrome.update_state(state)
	_notice.text=message
	_notice.visible=not message.is_empty()
	if _departing and not message.is_empty():
		_departing=false
		_land(.38)

## [param message] 返回战场检查点时的提示。保持牌面以同一桌边姿态入场。
func reveal(message: String="") -> void:
	reconcile(_state,message)
	if float(_card.pose.alpha)==0.0:
		var placed: Dictionary=_rest.duplicate() # 直接恢复的存档没有上张路线牌。
		placed.y=float(placed.y)+66.0
		placed.z=55.0
		placed.alpha=0.0
		_card.set_pose(placed)
	_land(.45)

## [param pose] 大厅照片的真实姿态，[param artwork] 第一帧的原插画，[param done] 交还游玩输入。
func receive_photo(pose: Dictionary,artwork: Texture2D,done: Callable) -> void:
	_card.back_texture=artwork
	_card.set_pose(pose)
	_light=ShaderMaterial.new()
	_light.shader=RiftRouteCanvas.TABLE_LIGHT
	_light.set_shader_parameter(&"before_light",RiftLaunchConfig.texture("background"))
	_table.material=_light
	_motion=_animation()
	_motion.tween_method(_turn.bind(pose),0.0,RiftRouteTrajectory.TURN_SECONDS,RiftRouteTrajectory.TURN_SECONDS)
	_show_copy(.34)
	_motion.chain().tween_callback(_finish_photo.bind(done))

## [param elapsed] 转腕秒数，[param origin] 画卡离开大厅时的同位置。
func _turn(elapsed: float,origin: Dictionary) -> void:
	var pose: Dictionary=RiftRouteTrajectory.turn_pose(elapsed,origin,_rest) # 翻过侧面时从照片宽度收成路线牌宽度。
	var amount: float=elapsed/RiftRouteTrajectory.TURN_SECONDS # 桌面光色和静止倾角连续接上。
	pose.rx=float(pose.rx)+float(_rest.rx)*amount
	pose.ry=float(pose.ry)+(float(_rest.ry)-PI)*amount
	_card.set_pose(pose)
	_light.set_shader_parameter(&"light_travel",amount)

## [param done] 只有原照片翻完、工具淡入后才恢复游玩。
func _finish_photo(done: Callable) -> void:
	_card.set_pose(_rest)
	_card.back_texture=null
	_table.material=null
	_light=null
	_lock(false)
	done.call()

## [param done] 以剩余推进时长请求原切场器的遮幕，牌继续向前移动。
func approach(done: Callable) -> void:
	_departing=true
	_lock(true)
	_notice.hide()
	_stop_motion()
	var origin: Dictionary=_card.get_pose() # 新选中的房间直接用翻开后实际位置。
	var targeted: Dictionary=origin.duplicate() # 继续使用原牌厚度和尺寸，只推近镜头。
	targeted.merge(THRESHOLD,true)
	_motion=_animation()
	_motion.tween_method(_blend.bind(origin,targeted),0.0,1.0,APPROACH_SECONDS)
	_motion.tween_property(_copy,"modulate:a",0.0,.26)
	_motion.tween_property(_chrome,"modulate:a",0.0,.22)
	_motion.tween_callback(done.bind(APPROACH_SECONDS-COVER_START_SECONDS)).set_delay(COVER_START_SECONDS)
	RiftUiFeedback.cue(self,"card")

## [param seconds] 原地入场或失败回推，始终使用当前这张牌。
func _land(seconds: float) -> void:
	_stop_motion()
	_lock(true)
	_motion=_animation()
	_motion.tween_method(_blend.bind(_card.get_pose(),_rest),0.0,1.0,seconds)
	_show_copy(.10)
	_motion.chain().tween_callback(_card.set_pose.bind(_rest))
	_motion.tween_callback(_lock.bind(false))

## [param delay] 标题在牌已进入画面后出现，操作请求等到全程结束。
func _show_copy(delay: float) -> void:
	_motion.tween_property(_copy,"modulate:a",1.0,.28).set_delay(delay)
	_motion.tween_property(_chrome,"modulate:a",1.0,.25).set_delay(delay+.06)

## [param progress] 归一化比例，[param origin] 实际牌姿，[param finish] 目标姿态。
## 先平滑插值屏幕上的位置和尺寸，再还原到舞台坐标，保持透视与跟随牌高的阴影。
func _blend(progress: float,origin: Dictionary,finish: Dictionary) -> void:
	var start: Vector3=Vector3(origin.x,origin.y,origin.z) # 真正离桌时的旧牌心。
	var end: Vector3=Vector3(finish.x,finish.y,finish.z) # 目标牌心在同一个透视舞台。
	var focal: float=RiftRouteProjection.FOCAL_LENGTH # 与实体牌实际绘制的焦距一致。
	var start_zoom: float=focal/maxf(80.0,focal-start.z) # 旧牌的屏幕尺寸倍率。
	var end_zoom: float=focal/maxf(80.0,focal-end.z) # 目标尺寸倍率。
	var zoom: float=lerpf(start_zoom,end_zoom,progress) # 屏幕放大速度由同一缓动曲线控制。
	var point: Vector2=RiftRouteProjection.project(start).lerp(RiftRouteProjection.project(end),progress) # 实际画面中平滑归中。
	var center: Vector2=RiftRouteProjection.CENTER # 逆投影使用同一个镜头中心。
	var deck_point: Vector2=center+(point-center)/zoom # 还原实体平面的横纵坐标。
	var pose: Dictionary=origin.duplicate() # 沿同一物理姿态更新牌身和投影。
	pose.x=deck_point.x
	pose.y=deck_point.y
	pose.z=focal*(1.0-1.0/zoom)
	pose.w=lerpf(float(origin.w)*start_zoom,float(finish.w)*end_zoom,progress)/zoom
	pose.h=lerpf(float(origin.h)*start_zoom,float(finish.h)*end_zoom,progress)/zoom
	for field: String in ["rx","ry","rz","alpha"]: # 轻转牌面，同时保留整体画面透明度。
		pose[field]=lerpf(float(origin[field]),float(finish[field]),progress)
	_card.set_pose(pose)

## [param locked] 同步约束键盘、鼠标与桌角工具。
func _lock(locked: bool) -> void:
	_locked=locked
	_chrome.set_locked(locked)
	if not locked and _state.data.phase==RiftRunState.BOSS:
		RiftTutorialCue.offer(self,"rift_boss","首领战败 → 终局",[_enter],false,func(): return not _locked and not _departing)
	_sync_button(is_instance_valid(_chrome._overlay))

## [param open] 暂停菜单展开时，底下的主入口一同让出焦点。
func _sync_button(open: bool) -> void:
	_enter.disabled=_locked or open
	_enter.focus_mode=Control.FOCUS_NONE if _enter.disabled else Control.FOCUS_ALL
	if is_instance_valid(_accept_defeat):
		_accept_defeat.disabled=_enter.disabled
		_accept_defeat.focus_mode=_enter.focus_mode

## 页面适配只变换一次真实设计画布。
func _fit() -> void:
	if not is_instance_valid(_stage) or not _stage.is_inside_tree():
		return
	Phone.fit_photo(self, _stage, _table)

## 停止上一段移牌，从当前坐标继续。
func _stop_motion() -> void:
	if _motion!=null and _motion.is_valid():
		_motion.kill()

## 所有动画使用真实时间，只在切换期间更新投影。
func _animation() -> Tween:
	return create_tween().set_parallel(true).set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
