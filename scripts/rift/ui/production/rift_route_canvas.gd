## 中性温室桌上的三个时空去向；绘制、输入与业务提交严格分开。
extends Control
class_name RiftRouteCanvas
## 牌桌复用相同的安全区、背景与说明字号规则。
const Phone := preload("res://scripts/rift/ui/production/rift_mobile_desk.gd")
## 桌面扩展到牌局外侧时，镜头推拉仍以这个左上角为起点。
var _table_origin := Vector2.ZERO

## 只在大厅来桌时沿共同木纹推移窗光。
const TABLE_LIGHT := preload("res://shaders/rift/rift_table_arrival.gdshader")
## 用与进桌相同的加载门面准备即将接手的房间插画。
const ResourceBatch := preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 相邻两张牌离手的真实时间差，单位为秒。
const DEAL_STAGGER := 0.14
## 触桌余震的秒数，短于原牌移交前的收势。
const IMPACT_SECONDS: float = 0.22
## 相同桌面上的重量差异，用于调整回震幅度和拟音音高。
const IMPACT_WEIGHT := {"combat":1.0,"elite":1.21,"event":.90,"shop":.82,"blacksmith":1.16}

## 唯一设计坐标宿主，窗口变化只修改这一层缩放。
var _stage: Control
## 短震只移动裁剪区里的桌面与实物，画布外沿不会露缝。
var _camera: Control
## 入场时做小幅横移与焦距变化，最后回到原桌面构图。
var _table: TextureRect
## 本次跟拍用的暖色桌面与窗光参数，落稳后立即释放。
var _table_light: ShaderMaterial
## 无框边角工具与主动展开信息。
var _chrome: RiftRouteChrome
## 三张牌的视觉对象，顺序与冻结路线保持一致。
var _cards: Array[RiftRouteCard] = []
## 落桌的原牌可交给事件或战斗，携带真实姿态与插画。
var _selected_card: RiftRouteCard
## 只持有实际选项在翻面时使用的正面图案。
var _faces: Dictionary = {}
## 离开路线桌即可结束等待。
var _face_batch: ResourceBatch
## 对应的原生输入区域。
var _hits: Array[RiftRouteHit] = []
## 试炼册摊开后桌侧的稳定牌位。空数组时使用原路线牌位。
var _trial_poses: Array[Dictionary] = []
## 只读的选项身份、类型与短标题。
var _choices: Array[Dictionary] = []
## 只管理视觉 Tween 的局部动画器。
var _motion: RiftRouteMotion
## 随页面释放的拟音播放器。
var _sound: RiftRouteSound
## 原控制器意图回调。
var _request: Callable
## 点击后同步锁定，直到控制器接受或重建页面。
var _pending: bool = false
## 起手阶段只展示原位的首轮路线牌，选完子弹才开放交互。
var _draft_preview: bool = false
## 当前指针所在牌；负一表示无。
var _mouse: int = -1
## 当前键盘焦点牌；负一表示无。
var _focus: int = -1
## 已呈现的悬停牌，用于避免重复动画和声音。
var _active: int = -1
## 遵守现有的可选渲染开关，静态压印不依赖这个设置。
var _effects: bool = true
## 真实触桌才画的一小撮桌面粉尘。
var _dust: Node2D
## 接触瞬间的四个牌角，后续粉尘沿这四条纸边散开。
var _impact_outline: PackedVector2Array
## 纸牌触桌的中心点，供纸边粉尘计算散开的方向。
var _impact_center: Vector2
## 为 1 时已静止，无绘制和逐帧回调。
var _impact_progress: float = 1.0

## [param state] 冻结路线，[param requested] 控制器意图，[param message] 失败反馈。
## [param deal_in] 大厅交接时等待运镜和发牌，其他进入方式沿用短淡入。
func setup(state: RiftRunState,requested: Callable,message: String="",deal_in: bool=false) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_request = requested
	_draft_preview = state.is_starter_draft()
	_pending = deal_in or _draft_preview
	_stage = Control.new()
	_stage.size = RiftRouteConfig.DESIGN
	_stage.clip_contents = not Global.mobile.enabled
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_camera=Control.new()
	_camera.size=RiftRouteConfig.DESIGN
	_camera.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_camera)
	_table = TextureRect.new()
	_table.texture = RiftRouteConfig.texture("table")
	_table.size = RiftRouteConfig.DESIGN
	_table.pivot_offset = _table.size * 0.5
	_table.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_table.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camera.add_child(_table)
	_dust=Node2D.new()
	_dust.draw.connect(_draw_dust)
	_camera.add_child(_dust)
	_sound = RiftRouteSound.new()
	add_child(_sound)
	_motion = RiftRouteMotion.new(_stage)
	if Global.config_service!=null:
		_effects=not Global.config_service.optional_rendering_disabled
		Global.config_service.optional_rendering_changed.connect(_set_effects)
	_choices = RiftRoutePresentation.choices(state)
	for index: int in range(mini(_choices.size(),3)): _add_card(index,deal_in) # 正式规则最多三个去向。
	_chrome = RiftRouteChrome.new()
	_camera.add_child(_chrome)
	_chrome.setup(state,requested)
	_chrome.overlay_changed.connect(_overlay_changed)
	if not message.is_empty():
		var error := RiftRouteConfig.caption(_camera,message,Vector2(500,990),Vector2(920,48),23) # 只在失败时出现，不成为常驻状态栏。
		error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if Global.mobile.enabled:
		Global.mobile.use_wide(self)
		Global.mobile.layout_changed.connect(_fit)
	resized.connect(_fit)
	_fit()
	if _pending:
		_chrome.modulate.a = 0.0
		_chrome.set_locked(true)
	else:
		_sound.cue("materialize")
	_prepare_faces()
	if not _pending: _tutorial_route.call_deferred()

## 正面不占路线显示的首帧，也不在翻牌的保存回调里首次解码。
func _prepare_faces() -> void:
	var paths: Dictionary = {} # 一个品类只占用一份纹理；只取真实路线里的候选。
	for choice: Dictionary in _choices: # 需要复用原牌的房间提前备好插画。
		if choice.kind in ["combat","elite","event","shop","blacksmith"]:
			paths[choice.kind]=RiftRouteConfig.texture_path("front_"+str(choice.kind))
	if paths.is_empty():
		return
	var batch := ResourceBatch.new() # 插画没有和战斗场景一起加载。
	if batch.start(PackedStringArray(paths.values()),1800)!=OK:
		return
	_face_batch = batch
	while batch.poll()==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		if _face_batch!=batch:
			return
	for kind: String in paths: # 仅持有本桌剩下的实际插画。
		_faces[kind]=batch.get_resource(paths[kind]) as Texture2D
	_face_batch = null

## 路线提前切出时释放加载批次，已交接的牌保留自己的纹理引用。
func _exit_tree() -> void:
	if _face_batch!=null:
		_face_batch.abandon()
		_face_batch = null

## 在后台画好与大厅相同的 [param launch_table]，接手时窗框和木纹保持连续。
func prepare_table_light(launch_table: Texture2D) -> void:
	if launch_table == null:
		return
	_table_light = ShaderMaterial.new()
	_table_light.shader = TABLE_LIGHT
	_table_light.set_shader_parameter(&"before_light", launch_table)
	_table.material = _table_light

## [param origin] 抽出时的原姿态，[param artwork] 纸卡插画，[param finished] 真实操作开放时执行。
## 先接住画卡翻成中央路线牌，再从它下方将其余牌送向两侧。
## [param tempo] 真实秒时间轴的倍率；从同室回来可略快于开封发牌。
func play_deal(origin: Dictionary, artwork: Texture2D, finished: Callable,tempo: float=1.0) -> void:
	if _cards.is_empty():
		_finish_deal(finished)
		return
	var lead_index := floori(_cards.size() * 0.5) # 让中央牌承接视线，两侧牌沿原路线排序。
	var lead := _cards[lead_index] # 同一实体承接画卡正面与实际房间牌背。
	var lead_pose := RiftRouteConfig.POSES[lead_index] # 也是其余牌开始时的叠放位置。
	var resting_back := lead.back_texture # 交互开放前恢复原来的选关贴图关系。
	lead.front_texture = resting_back
	if artwork != null:
		lead.back_texture = artwork
	lead.set_pose(origin)
	_camera.move_child(lead, _camera.get_child_count() - 1)

	var arrival := create_tween().set_ignore_time_scale(true).set_parallel() # 与游戏倍速解耦，离页自动结束。
	arrival.set_speed_scale(tempo)
	arrival.tween_method(_turn_lead.bind(lead, origin, lead_pose), 0.0,
		RiftRouteTrajectory.TURN_SECONDS, RiftRouteTrajectory.TURN_SECONDS)
	arrival.tween_method(_track_table, 0.0, 1.0, RiftRouteTrajectory.TURN_SECONDS + 0.14)
	arrival.tween_callback(_sound.cue.bind("flip", -9.0, 0.96)).set_delay(0.31)
	arrival.tween_callback(_restore_lead.bind(lead, resting_back, lead_pose, lead_index)).set_delay(RiftRouteTrajectory.TURN_SECONDS)
	var last_contact := RiftRouteTrajectory.TURN_SECONDS # 只有实际牌接触木桌后才显现工具。
	var offset := RiftRouteTrajectory.TURN_SECONDS # 左、右依次从已经落稳的首牌下方滑出。
	for index: int in range(_cards.size()): # 使用冻结的牌序和实际张数。
		if index == lead_index:
			continue
		arrival.tween_method(_deal_card.bind(index, lead_pose), 0.0, RiftRouteTrajectory.DEAL_SECONDS,
			RiftRouteTrajectory.DEAL_SECONDS).set_delay(offset)
		last_contact = offset + RiftRouteTrajectory.DEAL_CONTACT
		arrival.tween_callback(_deal_contact.bind(index)).set_delay(last_contact)
		offset += DEAL_STAGGER
	arrival.tween_property(_chrome, "modulate:a", 0.0 if _draft_preview else 1.0, 0.23).from(0.0).set_delay(last_contact).set_trans(Tween.TRANS_SINE)
	arrival.chain().tween_callback(_finish_deal.bind(finished))

## [param progress] 从接手到落牌的比例。桌面保持统一构图，曝光变化随运镜平滑展开。
func _track_table(progress: float) -> void:
	var dolly := sin(PI * progress) * sin(PI * progress) # 两端速度为零，接手和落座时位置相同。
	_table.scale = Vector2.ONE * (1.0 + 0.047 * dolly)
	_table.position = _table_origin + Vector2(17.0, -12.0) * dolly
	if _table_light != null:
		_table_light.set_shader_parameter(&"light_travel", smoothstep(0.05, 0.95, progress))

## [param elapsed] 跟拍秒数，[param card] 焦点刚体，[param origin] 抽卡姿态，[param target] 原路线牌位。
func _turn_lead(elapsed: float, card: RiftRouteCard, origin: Dictionary, target: Dictionary) -> void:
	card.set_pose(RiftRouteTrajectory.turn_pose(elapsed, origin, target))

## [param card] 中央牌，[param back] 实际牌背，[param target] 终点姿态，[param index] 冻结下标。
## 翻转后的正面与恢复后的反面构图一致，交还原有悬停与选牌逻辑。
func _restore_lead(card: RiftRouteCard, back: Texture2D, target: Dictionary, index: int) -> void:
	card.back_texture = back
	card.front_texture = null
	card.set_pose(target)
	_deal_contact(index)

## [param elapsed] 从中央出发后的秒数，[param index] 冻结下标，[param origin] 叠在首牌下方的起点。
func _deal_card(elapsed: float, index: int, origin: Dictionary) -> void:
	_cards[index].set_pose(RiftRouteTrajectory.deal_pose(elapsed, origin, RiftRouteConfig.POSES[index]))

## [param index] 首次接触的牌；沿用纸牌落桌声，降低发牌的音量并略微错开音高。
func _deal_contact(index: int) -> void:
	_sound.cue("slam", -13.0, 1.06 + 0.05 * index)

## [param finished] 控制器在交还输入的同一帧开始累计操作时间。
func _finish_deal(finished: Callable) -> void:
	_table.material = null
	_table_light = null
	if not _draft_preview:
		_unlock_route()
	finished.call()

## [param state] 弹药选择后正式冻结的路线，[param finished] 路线操作出现后交还控制器。
## 若实际候选与预览不符，交给宿主直接绘制真实路线。
func reveal_after_draft(state: RiftRunState,finished: Callable) -> bool:
	var actual := RiftRoutePresentation.choices(state) # 校对完整冻结身份，预览无权决定去向。
	if not _draft_preview or actual != _choices:
		return false
	_draft_preview = false
	_chrome.update_state(state)
	var reveal := create_tween().set_ignore_time_scale(true) # 走同样的角落控件淡入，桌面和牌均留原位。
	reveal.tween_property(_chrome,"modulate:a",1.0,.23).set_trans(Tween.TRANS_SINE)
	reveal.tween_callback(_unlock_route)
	reveal.tween_callback(finished)
	return true

## 恢复原来的点击、悬停和键盘命中区。
func _unlock_route() -> void:
	_chrome.modulate.a = 1.0
	_pending = false
	_chrome.set_locked(false)
	_overlay_changed(false)
	_tutorial_route()

## [param index] 对应路线下标，[param deal_in] 是否等原入场镜头发牌。
func _add_card(index: int,deal_in: bool) -> void:
	var choice: Dictionary = _choices[index] # 不在此处改变或重抽房间。
	var card := RiftRouteCard.new() # 绘制层不处理业务输入。
	card.back_texture = RiftRouteConfig.texture("back_"+str(choice.kind))
	card.shadow_texture = RiftRouteConfig.texture("shadow")
	var pose := RiftRouteConfig.POSES[index].duplicate() # 待发牌时不提前露出原位置的轮廓。
	if deal_in:
		pose["alpha"] = 0.0
	card.set_pose(pose)
	_camera.add_child(card)
	card.configure_finish(str(choice.kind),str(choice.title),_effects)
	_cards.append(card)
	var hit := RiftRouteHit.new() # 命中区停在静止位置，避免抬牌后悬停来回跳动。
	_place_hit(hit, pose)
	hit.accessibility_name = str(choice.title)
	hit.disabled = _pending
	hit.focus_mode = Control.FOCUS_NONE if _pending else Control.FOCUS_ALL
	_camera.add_child(hit)
	_hits.append(hit)
	hit.mouse_entered.connect(_point.bind(index))
	hit.mouse_exited.connect(_point.bind(-1))
	hit.focus_entered.connect(_focus_card.bind(index))
	hit.focus_exited.connect(_focus_card.bind(-1))
	hit.inspected.connect(_focus_card.bind(index))
	hit.chosen.connect(_pick.bind(index))
	hit.gui_input.connect(_pointer_motion.bind(index))
	if _pending:
		return
	card.modulate.a = 0.0
	var entrance := _stage.create_tween() # 透明度与刚体姿态独立，快速悬停不会争抢同一属性。
	entrance.tween_property(card,"modulate:a",1.0,0.45).set_delay(float(index)*0.12)

## [param poses] 书册开合落定后的实际牌位。空数组复位，再交还鼠标和键盘。
func set_trial_layout(poses: Array[Dictionary]) -> void:
	_trial_poses = poses
	for index: int in _hits.size(): # 原生按钮始终跟着这一张牌。
		_place_hit(_hits[index], _idle_pose(index))
	_overlay_changed(false)

## [param index] 冻结路线下标；悬停与命中区使用同一静止姿态。
func _idle_pose(index: int) -> Dictionary:
	return _trial_poses[index] if index < _trial_poses.size() else RiftRouteConfig.POSES[index]

## [param hit] 原生可点击、可聚焦的按钮，[param pose] 已落定的牌姿。
func _place_hit(hit: RiftRouteHit, pose: Dictionary) -> void:
	hit.size = Vector2(float(pose.get("w", RiftRouteProjection.CARD_SIZE.x)), float(pose.get("h", RiftRouteProjection.CARD_SIZE.y)))
	hit.pivot_offset = hit.size*0.5
	hit.position = Vector2(float(pose.x),float(pose.y))-hit.pivot_offset
	hit.rotation = float(pose.rz)

## [param index] 鼠标所在牌，负一代表离开。
func _point(index: int) -> void:
	_mouse = index
	_refresh_hover()

## [param index] 键盘或长按目标，与鼠标共用牌面反馈。
func _focus_card(index: int) -> void:
	_focus = index
	_mouse = -1
	_refresh_hover()

## [param event] 输入事件，[param index] 命中区域；实际移动恢复鼠标优先。
func _pointer_motion(event: InputEvent,index: int) -> void:
	if not _hits[index].disabled and event is InputEventMouseMotion:
		_point(index)
		_cards[index].light_at(event.position/_hits[index].size)

## 只改变当前与上一张牌，静止时没有持续重绘或光照呼吸。
func _refresh_hover() -> void:
	if _pending: return
	var next: int = _mouse if _mouse>=0 else _focus # 同一时刻只有一个明确焦点。
	if next == _active: return
	if _active>=0:
		_cards[_active].sweep(false)
		_motion.hover(_cards[_active],_idle_pose(_active),0.0)
	_active = next
	if next<0: return
	var light: Vector2=_hits[next].get_local_mouse_position()/_hits[next].size if _mouse>=0 else Vector2(.46,.48) # 手柄与触摸用品质一致的默认窗光落点。
	_cards[next].light_at(light)
	_cards[next].sweep(true)
	_motion.hover(_cards[next],_idle_pose(next),1.0)
	_sound.cue("hover",-3.0)

## [param index] 冻结路线下标；点击当下关闭所有后续输入。
func _pick(index: int) -> void:
	if _pending: return
	_pending = true
	_chrome.set_locked(true)
	for hit: RiftRouteHit in _hits: hit.disabled = true # 阻止鼠标、触摸与键盘重复提交。
	_request.call("select",str(_choices[index].id),{})

## [param id] 持久化成功的身份，[param done] 交还控制器；失败不应调用本函数。
func play_committed(id: String,done: Callable) -> bool:
	var selected: int = -1 # 必须找到与真实提交相同的牌，不能猜测位置。
	for index: int in range(_choices.size()): # 保留真实选择身份映射。
		if str(_choices[index].id) == id: selected = index
	if selected<0 or selected>=_cards.size(): return false
	RiftTutorialCue.complete(self,"rift_route")
	RiftTutorialCue.complete(self,"rift_elite")
	RiftTutorialCue.clear(self)
	_pending = true
	_chrome.set_locked(true)
	for index: int in range(_cards.size()): # 未选卡在落桌前退出，避免压牌残边。
		_hits[index].disabled = true
		_cards[index].sweep(false)
		if index == selected: continue
		_motion.cancel(_cards[index])
		var fade := _stage.create_tween() # 宿主销毁会中止退场。
		fade.tween_method(_withdraw.bind(_cards[index],_cards[index].get_pose(),index-selected),0.0,1.0,0.55).set_delay(0.13)
	_camera.move_child(_cards[selected],_camera.get_child_count()-1)
	_selected_card = _cards[selected]
	var kind: String = str(_choices[selected].kind) # 用真实去向选择正面，已预取的插画直接承接。
	var face: Texture2D = _faces.get(kind) # 错过预取时仍使用已选房间的对应插画。
	_cards[selected].front_texture = face if face!=null else RiftRouteConfig.texture("front_"+kind)
	var cues := _stage.create_tween() # 翻转开始时播放纸片声，落桌声由精确接触回调播放。
	cues.tween_interval(RiftRouteTrajectory.FLIP_START)
	cues.tween_callback(_sound.cue.bind("flip"))
	var chrome_fade := _stage.create_tween() # 工具和标题随选择退去，不遮挡抬牌。
	chrome_fade.tween_property(_chrome,"modulate:a",0.0,0.25)
	return _motion.select(_cards[selected],RiftRouteConfig.POSES[selected],_impact.bind(selected,kind),done)

## 把已翻开的原件交给同一桌面的事件或战斗。调用方在落桌后立即接管。
func take_landed_card() -> RiftRouteCard:
	if not is_instance_valid(_selected_card) or not _selected_card.is_front_visible():
		return null
	var card: RiftRouteCard = _selected_card # 从路线舞台移交，保留本帧的真实姿态。
	_selected_card = null
	_cards.erase(card)
	_camera.remove_child(card)
	return card

## [param finished] 三张下一站牌真正落稳时交还操作。
func deal_after_chapter(finished: Callable) -> void:
	var reveal: Tween = create_tween().set_parallel(true).set_ignore_time_scale(true) # 沿用正常发牌轨迹和触桌拟音。
	for index: int in _cards.size(): # 只为实际存在的下一站发牌。
		var origin: Dictionary = RiftRouteConfig.POSES[index].duplicate() # 合页后从落点下沿滑出。
		origin.y = float(origin.y)+38.0
		origin.alpha = 0.0
		_cards[index].set_pose(origin)
		var delay: float = .09*index # 保持三次接触的纸声间隔。
		reveal.tween_method(_deal_card.bind(index,origin),0.0,RiftRouteTrajectory.DEAL_SECONDS,RiftRouteTrajectory.DEAL_SECONDS).set_delay(delay)
		reveal.tween_callback(_deal_contact.bind(index)).set_delay(delay+RiftRouteTrajectory.DEAL_CONTACT)
	reveal.tween_property(_chrome,"modulate:a",1.0,.26).set_delay(.23)
	reveal.chain().tween_callback(_finish_deal.bind(finished))

## [param open] 暂停或书册移位期间暂借牌的输入，保留选关提交锁。
func _overlay_changed(open: bool) -> void:
	for hit: RiftRouteHit in _hits: # 模态与提交锁共同决定可用性，Tab也不能穿透。
		hit.disabled = open or _pending
		hit.mouse_filter = Control.MOUSE_FILTER_IGNORE if hit.disabled else Control.MOUSE_FILTER_STOP
		hit.focus_mode = Control.FOCUS_NONE if hit.disabled else Control.FOCUS_ALL
	if open:
		if _active>=0:
			_cards[_active].sweep(false)
			_motion.hover(_cards[_active],_idle_pose(_active),0.0)
		_active = -1
	elif not _pending and _focus>=0:
		_hits[_focus].grab_focus()
		_refresh_hover()

## [param fraction] 退场比例，[param card] 未选牌，[param initial] 起始姿态，[param direction] 横向轻退方向。
func _withdraw(fraction: float,card: RiftRouteCard,initial: Dictionary,direction: int) -> void:
	var pose: Dictionary = initial.duplicate() # 不影响仍在落桌的选中牌。
	pose.alpha = 1.0-fraction
	pose.x = float(initial.x)+float(direction)*25.0*fraction
	card.set_pose(pose)

## [param index] 原冻结位置，[param kind] 已确认的房型。碰撞声、光和镜头都在同一落点产生。
func _impact(index: int,kind: String) -> void:
	var weight: float=IMPACT_WEIGHT.get(kind,1.0) # 较重的包边压低音高，也让桌面反应略重。
	_sound.cue("slam",-.9,1.0-.085*weight)
	if not _effects:
		return
	var pose: Dictionary=_selected_card.get_pose() # 此时第一帧已经真正落桌。
	_impact_outline=RiftRouteProjection.corners(pose)
	_impact_center=Vector2(pose.x,pose.y)
	var direction: float=-1.0 if index>=_cards.size()/2.0 else 1.0 # 反冲与实物原来的入桌方向相反。
	_strike(0.0,weight,direction)
	var strike:=create_tween().set_ignore_time_scale(true) # 整组反馈一条短时间轴，完成后不会继续更新。
	strike.tween_method(_strike.bind(weight,direction),0.0,1.0,IMPACT_SECONDS)

## [param progress] 归一化撞击余势，[param weight] 牌的相对重量，[param direction] 横向反冲方向。
func _strike(progress: float,weight: float,direction: float) -> void:
	_impact_progress=progress if _effects else 1.0
	var t: float=_impact_progress # 关闭可选渲染立即归位。
	var loss: float=(1.0-t)*(1.0-t) # 两次短反冲逐次衰减。
	var offset: Vector2=Vector2(direction*sin(t*TAU*1.5)*11.0,sin(t*TAU*1.82)*12.5)*weight*loss # 设计像素。
	_camera.position=offset
	var safety: float=maxf(absf(offset.x)/RiftRouteConfig.DESIGN.x,absf(offset.y)/RiftRouteConfig.DESIGN.y) # 木纹向内多铺一圈，避免裁剪区闪黑。
	_table.scale=Vector2.ONE*(1.0+2.08*safety)
	if is_instance_valid(_selected_card):
		_selected_card.contact_amount(loss*.83)
	_dust.queue_redraw()

## 纸边挤开的少量粉尘，保持木灰色与自然散射。
func _draw_dust() -> void:
	if _impact_progress>=1.0:
		return
	var t: float=_impact_progress # 粉尘与盘面震动共用衰减。
	var alpha: float=.38*(1.0-t)*(1.0-t) # 接触瞬间即开始消散。
	for index: int in 10: # 少量轻粒子集中在实际边沿，没有场景粒子系统。
		var edge: int=index%4 # 四边按物理顺序取点。
		var start: Vector2=_impact_outline[edge].lerp(_impact_outline[(edge+1)%4],.22+.24*float(floori(index/4.0))) # 留出角上的纸边高光。
		var outward: Vector2=(start-_impact_center).normalized() # 沿桌面从牌身向外。
		var point: Vector2=start+outward*(8.0+float(19+3*(index%3))*sqrt(t)) # 二十余设计像素的短距离。
		_dust.draw_circle(point,1.65+.4*float(index%3),Color(.86,.78,.63,alpha),true,-1.0,true)

## [param disabled] 原设置中的可选渲染开关。手动关闭时复位正在发生的附加反馈。
func _set_effects(disabled: bool) -> void:
	_effects=not disabled
	for card: RiftRouteCard in _cards: # 静态牌面和键鼠选择保留。
		card.enable_effects(_effects)
	if disabled and _impact_progress<1.0:
		_strike(1.0,1.0,0.0)

## 等比适配真实窗口，输入区和绘制共用同一变换。
func _fit() -> void:
	if not is_instance_valid(_stage) or not _stage.is_inside_tree(): return
	if Global.mobile.enabled:
		var bounds := Phone.fit(_stage, RiftRouteConfig.DESIGN) # 整张桌面在牌局原稿中的可视范围。
		_table_origin = bounds.position
		Phone.cover(_table, bounds)
		return
	var factor: float = minf(size.x/RiftRouteConfig.DESIGN.x,size.y/RiftRouteConfig.DESIGN.y) # 保持牌形与字体比例。
	_stage.scale = Vector2.ONE*factor
	_stage.position = (size-RiftRouteConfig.DESIGN*factor)*0.5

## [param event] 取消键优先关闭临时信息，否则打开已有操作菜单。
func _unhandled_input(event: InputEvent) -> void:
	if not _pending and event.is_action_pressed("ui_cancel"):
		_chrome.toggle_pause()
		get_viewport().set_input_as_handled()

## 真实候选均可选择；首次说明不改变路线或随机结果。
func _tutorial_route() -> void:
	if _draft_preview or _pending or not is_instance_valid(_chrome): return
	var gate := func(): return not _pending and not _draft_preview and not is_instance_valid(_chrome._overlay) and mouse_behavior_recursive!=Control.MOUSE_BEHAVIOR_DISABLED
	var state := RiftTutorialProgress.profile()
	if RiftTutorialProgress.pending(state,"rift_route"):
		RiftTutorialCue.offer(self,"rift_route","选一个房间",_hits,false,gate)
	elif RiftTutorialProgress.pending(state,"rift_bag") and _chrome._buttons.size()>2:
		RiftTutorialCue.offer(self,"rift_bag","打开背包",[_chrome._buttons[2]],false,gate)
	elif RiftTutorialProgress.pending(state,"rift_elite"):
		for i: int in _choices.size():
			if str(_choices[i].kind)=="elite":
				RiftTutorialCue.offer(self,"rift_elite","精英 · 高收益",[_hits[i]],false,gate)
				break
