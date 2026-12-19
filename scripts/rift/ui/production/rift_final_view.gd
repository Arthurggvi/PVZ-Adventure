## 已落盘终局的单次演出。不计算奖励，只按权威回执组织计分和颁奖。
extends Control
class_name RiftFinalView

## 牌桌复用相同的安全区、背景与说明字号规则。
const Phone := preload("res://scripts/rift/ui/production/rift_mobile_desk.gd")

## 结算沿用路线桌坐标；战果相纸可在原位置接住。
const DESIGN := RiftRouteConfig.DESIGN
## 桌面陈列与计分使用独立层，离开后一起释放。
const Display := preload("res://scripts/rift/ui/production/rift_final_display.gd")
## 单页音色与金木拟音。
const Sound := preload("res://scripts/rift/ui/production/rift_final_sound.gd")
## 实际大厅纸套的前后两层，给战果相纸和记分印件提供同一开口。
const Sleeve := preload("res://scripts/rift/ui/production/rift_final_sleeve.gd")
## 每个阶段的输入契约。
enum Step { WAIT, SCORE, REWARDS, DONE, LEAVING }

## 桌面受光换完且相纸进套，旧大厅才能被隐藏。
signal entered

## 当前是否接收跳分，并保证只进入一次颁奖。
var _step: Step = Step.WAIT
## 已冻结回执的 CAS 身份。保存或场景失败保持原演出。
var _run_id: String
## 已冻结回执的修订号。
var _revision: int
## 服务端公式的终局整数。
var _final_score: int
## 四次累计前后的分差；有符号，最终相加严格等于真实总分。
var _deltas: Array[int] = []
## 本局比先前最高分高，平分和旧回执不盖章。
var _new_record: bool
## 实际到账物件，由低到高。
var _goods: Array[Dictionary] = []
## 承接前后场景的同一块桌面。
var _stage: Control
## 背景原画载入后保持静止，受光随演出轻微改变。
var _table: TextureRect
## 非宽屏留边单独叠合，避免遮住原桌上的第一帧相纸。
var _surround: ColorRect
## 战果切场过来的同一张相纸，也可能没有携带相纸。
var _photo: RiftRouteCard
## 承接相片的纸套，和回大厅的信封保持材质与入场方向一致。
var _sleeve: Sleeve
## 实体、题签与交互的唯一宿主。
var _display: Display
## 当前分段的排程，跳过时整段取消。
var _timeline: Tween
## 入场叠合和相纸动作与计分分离，跳过时收至同一位置。
var _entry_motion: Tween
## 单页音效池。
var _sound: Sound
## 快进图形热区，只在评分过程出现。
var _skip: Button
## 上帧真正显示的整数，避免重复塑形。
var _shown: int = 0
## 计数拟音节流，单位为单调毫秒。
var _last_tick: int = 0
## 记住上一枚触桌的印件，每个分项有且只有一次触桌拟音。
var _last_contact: int = -1
## 收分期间已有多少位机械止动，用来保证每个音符只响一次。
var _digits_locked: int = 0

## 只在确认进入终局后准备桌面、纸件和短音色，让原生批次和上一段镜头重叠。
static func presentation_paths() -> PackedStringArray:
	var paths := PackedStringArray([RiftRouteConfig.texture_path("table"),RiftRouteConfig.texture_path("shadow"),RiftRouteConfig.ART+"RiftSerif.otf",RiftRouteConfig.ART+"icon_journey.svg",RiftRouteConfig.ART+"final_chime.ogg","res://assets/rift/ui/commerce/v3/sfx/stamp.ogg"]) # 背景及评分会用到的实物。
	for key: String in ["front","back","top","shadow","card"]: # 旧资源包在拿不到大厅稿时走同构图纸面。
		var path: String = Sleeve.ART+key+".webp" # 已打包的对应切片。
		if ResourceLoader.exists(path): paths.append(path)
	for tier: int in range(4): # 仅在当前终局阶段预取可能出现的四件小纹理。
		var art: String = Display.prize_art(tier) # 空路径有通用标记，不交给批次。
		if not art.is_empty(): paths.append(art)
	for key: String in ["hover","flip","slam","materialize"]: # 与路线拟音门面共用小型源音。
		paths.append(RiftRouteConfig.ART+"route_"+key+".ogg")
	return paths

## [param state] 已落盘状态，[param requested] 导航，[param from_abandon] 回到原大厅，
## [param carry] 已接纳切场的一次性战果相纸。布置首帧，等原过渡揭幕。
func setup(state: RiftRunState, requested: Callable, from_abandon: bool=false, carry: Dictionary={}) -> void:
	_run_id = str(state.data.run_id)
	_revision = int(state.data.revision)
	var receipt: Dictionary = state.data.payout_receipt # 展示、奖件和纪录都以这张冻结回执为准。
	_final_score = int(receipt.get("score",0))
	_new_record = receipt.has("previous_best") and _final_score>int(receipt.previous_best)
	_deltas = _score_beats(receipt)
	_goods = _earned_goods(receipt)
	mouse_filter = Control.MOUSE_FILTER_STOP

	_surround = ColorRect.new()
	_surround.color = Color("171c16")
	_surround.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_surround)
	_surround.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage = Control.new()
	_stage.clip_contents = true
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.size = DESIGN
	add_child(_stage)
	_table = Display.picture(_stage,RiftRouteConfig.texture("table"),Rect2(Vector2.ZERO,DESIGN))
	_table.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if from_abandon and carry.has("art"):
		_table.modulate.a = 0.0
		_surround.modulate.a = 0.0
	_mount_photo(carry)
	_display = Display.new()
	_display.modulate.a = 0.0
	_display.position.y = 11.0
	_stage.add_child(_display)
	if Global.mobile.enabled:
		Global.mobile.use_wide(self)
		Global.mobile.layout_changed.connect(_fit)
	resized.connect(_fit)
	_fit()
	_display.setup(state,_deltas,_goods,_new_record,from_abandon,_navigate.bind(requested))
	if receipt.is_empty():
		set_notice("结算尚未保存。")

## [param state] 本次刷新的权威状态。保留原结算以免重播或重复显示奖项。
func matches(state: RiftRunState) -> bool:
	return _run_id==str(state.data.run_id) and _revision==int(state.data.revision)

## [param receipt] 冻结回执。每拍为累计到该拍再取整的差；最后以正式总分收住。
func _score_beats(receipt: Dictionary) -> Array[int]:
	var exact: float = float(receipt.get("progress",0)) # 独立累计未取整值，避免三项修正分别四舍五入。
	var whole: int = roundi(exact) # 与这一拍数字的变化完全对应。
	var delta: Array[int] = [whole]
	var parts: Array = receipt.get("adjustments",[]) # 旧版回执有同样三项，缺回执时保持可退出。
	for index: int in range(3): # 构筑、击破、战绩分别进位。
		if index<parts.size():
			exact += float(parts[index])
		var next: int = _final_score if index==2 else clampi(roundi(exact),0,RiftSettlementProfile.MAX_SCORE) # 最后一拍与权威分对应。
		delta.append(next-whole)
		whole = next
	return delta

## [param receipt] 冻结回执。现金、低阶、高阶按真实正数量拼成物件序列。
func _earned_goods(receipt: Dictionary) -> Array[Dictionary]:
	var items: Dictionary = receipt.get("items",{}) # 完整清单由仓库生成。
	var earned: Array[Dictionary] = [] # 空报酬不占任何排位。
	var coins: int = int(receipt.get("coins",0)) # 对应主档实际得到的金币。
	if coins>0:
		earned.append({"tier":0,"name":"金币","amount":coins})
	for tier: int in range(1,4): # 随材质和铃音逐档升级。
		var id: String = "growth_agent_lv%d" % tier # 道具中心清单中的身份。
		var qty: int = int(items.get(id,0)) # 仅显示实际到账。
		if qty>0:
			earned.append({"tier":tier,"name":"%d级生长剂"%tier,"amount":qty})
	return earned

## [param carry] 战场上最后一帧的真实相纸。无战果相片的路径仍复用大厅原内页。
func _mount_photo(carry: Dictionary) -> void:
	_photo = RiftRouteCard.new()
	_photo.shadow_texture = RiftRouteConfig.texture("shadow")
	if carry.is_empty():
		var path: String = Sleeve.ART+"card.webp" # 大厅使用的温室照片。
		_photo.back_texture = load(path) as Texture2D if ResourceLoader.exists(path,"Texture2D") else RiftRouteConfig.texture("back_event")
		_photo.set_pose({"x":2021.0,"y":188.0,"w":287.0,"h":305.0,"z":0.0,"rz":.15,"alpha":0.0})
	else:
		var art: Texture2D = carry.get("art") as Texture2D # 大厅画稿或战果牌面的同一份纹理。
		_photo.back_texture = art if art!=null else RiftRouteConfig.texture(str(carry.face))
		_photo.set_pose(carry.pose)
	_stage.add_child(_photo)
	_sleeve = Sleeve.new()
	_sleeve.mount(_stage,_photo)

## 一枚快进符号提示玩家也可点击桌面。辅助技术和悬停给出功能名。
func _make_skip() -> void:
	_skip = Button.new()
	_skip.text = "»"
	_skip.flat = true
	_skip.position = Vector2(1743,941)
	_skip.size = Vector2(66,66)
	_skip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_skip.add_theme_font_override("font",RiftRouteConfig.font())
	_skip.add_theme_font_size_override("font_size",44)
	_skip.add_theme_color_override("font_color",Color("ccc5a9"))
	_skip.tooltip_text = Global.localization.revision_text("ui.rift.ui.production.rift_final_view._make_skip", "跳过计分")
	_skip.accessibility_name = _skip.tooltip_text
	_skip.pressed.connect(_skip_count)
	_stage.add_child(_skip)
	_skip.hide()

## 两个相邻页面共享同一相纸和桌面比例，缩放不改变切场接点。
func _fit() -> void:
	if not is_instance_valid(_stage) or not _stage.is_inside_tree():
		return
	Phone.fit_photo(self, _stage, _table)

## 原遮幕或大厅叠化结束后开始，快进不会被上一页面的点击释放触发。
func play() -> void:
	if _step!=Step.WAIT:
		return
	if not _display.is_assembled:
		await _display.assembled
		if not is_inside_tree(): return
	_step = Step.SCORE
	_sound = Sound.new()
	add_child(_sound)
	_make_skip()
	_skip.show()
	_entry_motion = _clock().set_parallel(true)
	_entry_motion.tween_property(_table,"modulate",Color("a5aa97"),.70).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_entry_motion.tween_property(_surround,"modulate:a",1.0,.36).set_delay(.39)
	_entry_motion.tween_method(_sleeve.slide_in,0.0,1.0,.57)
	_entry_motion.tween_method(_carry_photo.bind(_photo.get_pose()),0.0,1.0,.67).set_trans(Tween.TRANS_LINEAR)
	_entry_motion.tween_callback(_sound.sleeve).set_delay(.48)
	_entry_motion.tween_property(_display,"modulate:a",1.0,.39).set_delay(.36)
	_entry_motion.tween_property(_display,"position:y",0.0,.43).set_delay(.32)
	_entry_motion.finished.connect(entered.emit,CONNECT_ONE_SHOT)
	_timeline = _clock()
	_timeline.tween_interval(.74)
	for index: int in _deltas.size(): # 先落印，再飞光和滚分，逐拍更新同一个数字。
		var seconds: float = .72 if index==0 else (.31 if _deltas[index]==0 else .48) # 快速略过没有进位的一拍。
		_timeline.tween_method(_advance_beat.bind(index),0.0,1.0,seconds).set_trans(Tween.TRANS_LINEAR)
		_timeline.tween_interval(.10)
	_timeline.finished.connect(_lock_total,CONNECT_ONE_SHOT)

## [param weight] 相纸进套的时间，[param origin] 切场前最后一帧。
func _carry_photo(weight: float, origin: Dictionary) -> void:
	var pose: Dictionary = origin.duplicate() # 每帧从同一冻结姿态出发。
	var approach: float = smoothstep(0,.65,weight) # 先沿桌面抬到封口高度。
	var insert: float = smoothstep(.47,1,weight) # 对齐后向下插入原纸前后层之间。
	var point: Vector2 = Vector2(float(origin.x),float(origin.y)).lerp(_sleeve.mouth()-Vector2(0,50),approach).lerp(Sleeve.DESK_CENTER+Vector2(1,-3),insert) # 纸套开口约束位移。
	pose.x = point.x
	pose.y = point.y
	pose.z = lerpf(float(origin.z),-16.0,approach)
	pose.rz = lerpf(float(origin.rz),Sleeve.DESK_ANGLE,approach)
	pose.w = lerpf(float(origin.w),183.0,approach)
	pose.h = lerpf(float(origin.h),220.0,approach)
	pose.alpha = lerpf(float(origin.alpha),.87,approach)
	_photo.set_pose(pose)

## [param weight] 当前印件的归一化时间，[param index] 公式中的进位顺序。
func _advance_beat(weight: float, index: int) -> void:
	var chip: Control = _display.chip(index) # 一枚印件贯穿整拍。
	var flight: float = smoothstep(.02,.47,weight) # 印件先滑出开口，到桌面落定后才计分。
	var from: Vector2 = _sleeve.mouth()+Vector2(-82,22) # 按印件中心对准纸套。
	var at: Vector2 = Display.chip_rest(index) # 原件桌面的最终位置。
	chip.position = from.bezier_interpolate(from+Vector2(-91,95),at+Vector2(44,-29),at,flight)
	chip.modulate.a = smoothstep(.07,.30,weight)
	chip.scale = Vector2.ONE*lerpf(.58,1.0,flight)
	chip.rotation = (index-1.5)*.018-lerpf(.18,0,flight)
	chip.show()
	if weight>=.46 and _last_contact!=index:
		_last_contact = index
		_sound.count(index,_deltas[index])
	var settled: float = smoothstep(.38,1.0,weight) # 压印落下后数值沿光迹进位。
	_display.trail(index,settled)
	var previous: int = 0 # 开始前所有已完成分项的和。
	for earlier: int in range(index): # 最多三次简单加法，避免累计动画时间误差。
		previous += _deltas[earlier]
	var next: int = previous+roundi(_deltas[index]*settled) # 能自然向下计分。
	if index==_deltas.size()-1 and _deltas[index]!=0 and next==_final_score:
		next -= signi(_deltas[index]) # 最后一格由滚筒确认，保留真正的总分落点。
	if next!=_shown:
		_shown = next
		_display.show_score(next)
		var now: int = Time.get_ticks_msec() # 高频更新只播放稀疏的机械感拟音。
		if now-_last_tick>=84:
			_sound.tick(index,settled)
			_last_tick = now

## 只快进分数，完整展现接下来的实际奖品。
func _skip_count() -> void:
	if _step!=Step.SCORE:
		return
	_timeline.kill()
	_sound.end_count()
	if _entry_motion.is_running():
		_step = Step.REWARDS
		_skip.hide()
		_entry_motion.set_speed_scale(2.6)
		_entry_motion.finished.connect(_reveal_total,CONNECT_ONE_SHOT)
		return
	_reveal_total()

## 四项分数均已汇入总分，逐位确认真正的最终数值。
func _lock_total() -> void:
	var seconds: float = _display.begin_digit_lock(_shown) # 沿用当前累计数，锁位时间随位数变化。
	_timeline = _clock()
	_timeline.tween_method(_roll_total,0.0,seconds,seconds).set_trans(Tween.TRANS_LINEAR)
	_timeline.finished.connect(_reveal_total,CONNECT_ONE_SHOT)

## [param elapsed] 滚字时间。声音只跟随实际落位，剪掉尚未确认的音符时也会收住。
func _roll_total(elapsed: float) -> void:
	var locked: int = _display.roll_digits(elapsed) # 低位先停，高位后停。
	while _digits_locked<locked:
		_sound.digit(_digits_locked)
		_digits_locked += 1

## 最后一次压章让数字真实归位，随后按档次揭晓奖品。
func _reveal_total() -> void:
	_step = Step.REWARDS
	_skip.hide()
	_display.trail(0,1.0)
	for index: int in _deltas.size(): # 快进和完整播放共享最终位置。
		var chip: Control = _display.chip(index) # 重用原印件，避免重建或瞬移残影。
		chip.position = Display.chip_rest(index)
		chip.rotation = (index-1.5)*.018
		chip.modulate.a = 1.0
		chip.scale = Vector2.ONE
		chip.show()
	_display.finish_digit_lock(_final_score)
	_sound.total(_new_record)
	_timeline = _clock()
	var digits: Control = _display._digits # 数字和单位在同一次压章里沉降。
	var glow: TextureRect = _display._halo # 高分只在木桌中心起一层短光。
	digits.scale = Vector2.ONE*(1.12 if _new_record else 1.08)
	glow.modulate.a = .59 if _new_record else .37
	_timeline.tween_property(digits,"scale",Vector2.ONE,.47).set_trans(Tween.TRANS_BACK)
	_timeline.parallel().tween_property(glow,"modulate:a",.24,.53)
	if _new_record:
		var stamp: Control = _display._record # 只在有纪录的回执上真正落印。
		stamp.scale = Vector2.ONE*1.43
		stamp.modulate.a = .15
		stamp.show()
		_timeline.parallel().tween_property(stamp,"scale",Vector2.ONE,.27).set_trans(Tween.TRANS_BACK)
		_timeline.parallel().tween_property(stamp,"modulate:a",1.0,.18)
	_timeline.tween_interval(.18)
	for index: int in _goods.size(): # 同一击落地、发声、定格，再交下一件。
		var prize: Control = _display.prize(index) # 当前实物保存静止坐标供本拍复位。
		var tier: int = int(_goods[index].tier) # 高级道具的更突出落势和和声。
		var seconds: float = .40+tier*.04 # 时间留给较高档的停顿。
		_timeline.tween_method(_land_prize.bind(prize,prize.position.y,tier),0.0,1.0,seconds).set_trans(Tween.TRANS_LINEAR)
		_timeline.parallel().tween_callback(_sound.reward.bind(tier)).set_delay(seconds*.68)
		_timeline.tween_interval(.10)
	_timeline.tween_callback(_show_actions)

## [param weight] 单件动作进度，[param prize] 实物，[param home] 贴桌高度，[param tier] 受光档次。
func _land_prize(weight: float, prize: Control, home: float, tier: int) -> void:
	var fall: float = clampf(weight/.73,0.0,1.0) # 落下段保持重力加速度。
	var settle: float = sin(clampf((weight-.73)/.27,0.0,1.0)*PI) # 接触后仅弹回几像素。
	prize.position.y = home-(72.0+tier*12.0)*(1.0-fall*fall)-settle*7.0
	prize.scale = Vector2.ONE*(lerpf(.72,1.0,smoothstep(0,1,fall))+settle*.034)
	prize.modulate.a = smoothstep(0,.45,weight)
	prize.show()

## 颁奖完成才让可操作按钮进入；跳分的同一次点击消化在原桌。
func _show_actions() -> void:
	var actions: Control = _display._actions # 原生按钮作为一层轻抬，不提前吃输入。
	actions.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	actions.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	actions.modulate.a = 0.0
	actions.position.y += 10.0
	actions.show()
	_timeline = _clock().set_parallel(true)
	_timeline.tween_property(actions,"modulate:a",1.0,.23)
	_timeline.tween_property(actions,"position:y",actions.position.y-10.0,.25)
	_timeline.finished.connect(_unlock_actions,CONNECT_ONE_SHOT)

## 回到常规原生鼠标及键盘导航。
func _unlock_actions() -> void:
	_step = Step.DONE
	RiftTutorialCue.offer(self,"rift_final","成绩 ≠ 奖励分",[_display._digits],false,func(): return _step==Step.DONE)
	_display._actions.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	_display._actions.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED

## 只有完成颁奖的终局可以提交导航意图。
func can_depart() -> bool:
	return _step==Step.DONE and is_inside_tree()

## [param command] 导航意图，[param id] 选项，[param args] 业务参数，[param requested] 原控制器入口。
## 先请求业务接纳；视图不得自行收合后再等待可能被拒绝的事务或切场。
func _navigate(command: String,id: String,args: Dictionary,requested: Callable) -> void:
	if can_depart() and requested.is_valid():
		requested.call(command,id,args)

## [param done] 已接纳的本地导航在收合后交接；原生切场已受理时不需要第二个请求。
## 返回是否接纳收合，只允许同一终局从 DONE 进入一次 LEAVING。
func fold_away(done: Callable=Callable()) -> bool:
	if not can_depart():
		return false
	RiftTutorialCue.complete(self,"rift_final")
	_step = Step.LEAVING
	_display._actions.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_display._actions.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_display.pivot_offset = Display.SCORE_CENTER
	_timeline = _clock().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS) # 已受理导航必须完成交接，即使场景树暂停。
	_timeline.tween_callback(_sound.sleeve)
	_timeline.tween_method(_fold_into_sleeve,0.0,1.0,.51).set_trans(Tween.TRANS_LINEAR)
	if done.is_valid():
		_timeline.tween_callback(done)
	return true

## [param weight] 桌面陈列收拢为薄纸，再与封口轻贴。
func _fold_into_sleeve(weight: float) -> void:
	var fold: float = smoothstep(0,.84,weight) # 宽幅陈列先横收，再贴进纸缝。
	_display.scale = Vector2(lerpf(1.0,.13,fold),lerpf(1.0,.06,fold))
	_display.position = (_sleeve.mouth()-Display.SCORE_CENTER+Vector2(0,25))*fold
	_display.rotation = lerpf(0,Sleeve.DESK_ANGLE,fold)
	_display.modulate.a = 1.0-smoothstep(.48,.91,weight)
	_sleeve.close(smoothstep(.58,1,weight))

## [param target] 真实大厅封套的座标、角度和比例，[param done] 新封套可以接管这一帧。
func pass_sleeve(target: Dictionary,done: Callable) -> void:
	_timeline = _clock().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	_timeline.tween_method(_move_to_lobby.bind(target,_photo.get_pose()),0.0,1.0,.54).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_timeline.tween_property(_table,"modulate:a",0.0,.43).set_delay(.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_timeline.tween_property(_surround,"modulate:a",0.0,.44).set_delay(.08)
	_timeline.finished.connect(done,CONNECT_ONE_SHOT)

## [param weight] 交还大厅的进度，[param target] 新封套的停靠位置，[param origin] 原相纸的坐姿。
func _move_to_lobby(weight: float,target: Dictionary,origin: Dictionary) -> void:
	var at: Vector2 = Sleeve.DESK_CENTER.lerp(target.center,weight) # 一直保留一个可追踪的纸套。
	var angle: float = lerpf(Sleeve.DESK_ANGLE,float(target.angle),weight) # 对齐大厅开启手势。
	var factor: float = lerpf(Sleeve.DESK_SCALE,float(target.scale),weight) # 保持纸张比例。
	_sleeve.hand_over(at,angle,factor,weight)
	var center: Vector2 = at+Vector2(0,14*factor).rotated(angle)*weight # 封套内使用与大厅一样的二级中心。
	var pose: Dictionary = origin.duplicate() # 同一相纸随封套移动，不引入第二张照片。
	pose.x = center.x
	pose.y = center.y
	pose.z = lerpf(float(origin.z),0.0,weight)
	pose.rz = angle
	pose.w = lerpf(float(origin.w),572*float(target.scale),weight)
	pose.h = lerpf(float(origin.h),608*float(target.scale),weight)
	pose.alpha = lerpf(float(origin.alpha),1.0,weight)
	_photo.set_pose(pose)

## 已受理的切场失败时撤销离场时间轴；旧结算及奖励回执保持原样，不重播颁奖。
func cancel_departure() -> void:
	if _step!=Step.LEAVING:
		return
	if _timeline!=null and _timeline.is_valid():
		_timeline.kill()
	_display.position = Vector2.ZERO
	_display.pivot_offset = Vector2.ZERO
	_display.scale = Vector2.ONE
	_display.rotation = 0.0
	_display.modulate.a = 1.0
	_sleeve.reopen()
	_unlock_actions()

## [param message] 真实场景或存档错误；文案更新不承担导航状态转换。
func set_notice(message: String) -> void:
	_display.notice(message)

## [param event] 鼠标放开或未模拟鼠标的触摸只将计分推进一次。
func _gui_input(event: InputEvent) -> void:
	var click: bool = event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed # 按下和放开是一笔操作。
	var touch: bool = event is InputEventScreenTouch and not event.pressed and not bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch",true)) # 避免同一次触摸产生两次输入。
	if _step==Step.SCORE and (click or touch):
		accept_event()
		_skip_count()

## [param event] 无焦点时回车、空格或手柄确认也可以跳分，不激活尚未出现的按钮。
func _unhandled_input(event: InputEvent) -> void:
	if _step==Step.SCORE and event.is_action_pressed("ui_accept") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_skip_count()

## 所有时长采用真实秒，绑定当前页，被换页时自动清理。
func _clock() -> Tween:
	return create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
