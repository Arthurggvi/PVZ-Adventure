## 显示一个僵王或一次遭遇的头像、剩余血量和阶段。屏幕布局由 [LevelInfo] 管理。
extends Control
class_name BossHpProgressBar

## 离场淡出结束后通知关卡释放该血条并重排。
signal signal_fade_finished

## 只为当前 HUD 实例提交血量和阶段参数，材质共用一套铭牌着色器。
const PLAQUE_SHADER = preload("res://shaders/ui/boss_health_plaque.gdshader")
## 显示静态肖像的共用控件。
const BossPortrait = preload("res://scripts/ui/boss_portrait.gd")
## 角色识别色与头像采用同一个注册身份。
const BossArt = preload("res://scripts/adventure/ui/boss_portrait_art.gd")
## 称谓沿用图鉴已有的分阶段文案。
const BossText = preload("res://scripts/localization/boss_text.gd")
## 血条场景未缩放时的完整尺寸，单位为界面像素。
const DISPLAY_SIZE := Vector2(348.0, 68.0)
## 指针在血条外多少界面像素内也触发淡出，与血条的缩放倍率无关。
const MOUSE_MARGIN := 9.0
## 退血余量跟随真实槽位的时间系数，单位为秒。
const TRAIL_RESPONSE := 0.20
## 每次可辨认受击边缘的消退时间，单位为秒。
const HIT_LIGHT_SECONDS := 0.20
## 登场或转阶段时亮边走完整块铭牌所需的秒数。
const SHEEN_SECONDS := 0.44
## 鼠标进入或离开让位区域后平滑过渡所需的秒数。
const POINTER_FADE_SECONDS := 0.15

## 每次血量变化的补间时长，单位为秒。
@export_range(0.0, 1.0, 0.01) var hp_transition_duration: float = 0.22
## 血条初次显示的淡入时长，单位为秒。
@export_range(0.0, 1.0, 0.01) var entrance_fade_seconds: float = 0.24
## 僵王离场后的淡出时长，单位为秒。
@export_range(0.0, 1.0, 0.01) var death_fade_seconds: float = 0.34
## 转阶段时铭牌点色变化所需的秒数。
@export_range(0.0, 1.0, 0.01) var phase_blend_seconds: float = 0.28
## 鼠标靠近血条时的目标透明度，方便查看下方战场。
@export_range(0.05, 1.0, 0.05) var mouse_near_opacity: float = 0.13

## 单层铭牌同时呈现边框、主血槽、扣血余量及阶段刻印。
@onready var _plaque: ColorRect = $Plaque
## 绑定时从首个角色读取的头像，分组内成员离场后继续使用。
@onready var boss_icon: BossPortrait = $BossIcon
## 显示已公开的当前称谓。
@onready var boss_name: Label = $BossName

## 本条血条当前绑定的存活角色，离场淡出时解除连接并清空。
var _members: Array[ZB000Base] = []
## 绑定的遭遇编号，0 为独立僵王。淡出期间保留编号以接回同组成员。
var _group_id: int = 0
## 当前肖像所属的注册编号，读取称谓译文时沿用这一身份。
var _type_id: int = 0
## 上次同步的剩余生命合计，-1 表示需要重新计算。
var _last_hp: int = -1
## 上次同步的显示上限，与剩余生命一起判断比例是否改变。
var _last_max_hp: int = 0
## 是否已进入二阶段，成员更替时保留同组遭遇的阶段。
var _second_phase: bool = false
## 当前绘制的主血量比例；扣血时向真实比例跟随。
var _remaining_ratio: float = 1.0
## 合计生命换算后的真实目标比例。
var _target_ratio: float = 1.0
## 扣血边缘的迟滞比例；始终大于或等于主血量。
var _trail_ratio: float = 1.0
## 当前追赶真实目标的速度，单位为血量比例每秒。
var _health_rate: float = 0.0
## 同一帧多次扣血只排一次界面同步。
var _hp_sync_queued := false
## 受击边缘的短亮度系数，零表示没有受击高光。
var _damage_light := 0.0
## 声明阶段和铭牌显示之间的过渡量，取值为零至一。
var _phase_mix := 0.0
## 入场或转阶段的亮边剩余比例，递减至零后停用。
var _sheen := 0.0
## 低特效设置保留必要的血量和阶段过渡，关闭装饰性的余量、扫光与高光。
var _reduced_effects := false
## 实例私有参数和静态着色器，随铭牌一同回收。
var _plaque_ink := ShaderMaterial.new()
## 上次提交的血槽参数，避免仅驱动扫光时重复更新静止的血槽。
var _painted_vitals := Vector4(1.0, 1.0, 0.0, 0.0)
## 上次提交的亮边比例；常规扣血不写入这个参数。
var _painted_sheen := 0.0
## 入场与离场共用的透明度补间。
var _life_tween: Tween
## 指针只在跨过血条边缘时启动让位补间。
var _pointer_tween: Tween
## 由入场或离场动画控制的透明度系数。
var _life_alpha: float = 0.0
## 由鼠标靠近程度控制的透明度系数。
var _mouse_alpha: float = 1.0
## 专属关卡可选的可见度系数；负数沿用原生鼠标让位，不改变生命期淡入淡出。
var _stage_visibility_alpha: float = -1.0
## 指针当前是否在铭牌及固定留白内。
var _mouse_near := false
## 是否已经在执行离场淡出，防止重复快照重启动画。
var _is_fading_out: bool = false


## 使用 HUD 图层坐标，由关卡在成功绑定时定位并显示。
func _ready() -> void:
	top_level = true
	size = DISPLAY_SIZE
	_plaque_ink.shader = PLAQUE_SHADER
	_plaque.material = _plaque_ink
	_reduced_effects = Global.config_service.optional_rendering_disabled
	Global.config_service.optional_rendering_changed.connect(_set_reduced_effects)
	get_window().mouse_entered.connect(refresh_pointer)
	get_window().mouse_exited.connect(_on_mouse_exited)
	visibility_changed.connect(refresh_pointer)
	set_process(false)
	set_process_input(false)
	hide()


## [param what] 为节点通知；恢复战斗时检测暂停期间已经移动的指针。
func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED and is_node_ready():
		refresh_pointer()


## [param delta] 为视觉过渡的帧间秒数。血槽、阶段色和扫光稳定后停止更新。
func _process(delta: float) -> void:
	_remaining_ratio = move_toward(_remaining_ratio, _target_ratio, _health_rate * delta)
	if _reduced_effects:
		_trail_ratio = _remaining_ratio
	else:
		var trail_rate: float = maxf((_trail_ratio - _remaining_ratio) / TRAIL_RESPONSE, 0.20) # 大额扣血先快后慢，小额余量及时收束。
		_trail_ratio = maxf(_remaining_ratio, move_toward(_trail_ratio, _remaining_ratio, trail_rate * delta))
	_damage_light = move_toward(_damage_light, 0.0, delta / HIT_LIGHT_SECONDS)
	var phase_target: float = 1.0 if _second_phase else 0.0 # 阶段色只追随战斗发布的阶段。
	_phase_mix = move_toward(_phase_mix, phase_target, delta / maxf(phase_blend_seconds, 0.001))
	_sheen = move_toward(_sheen, 0.0, delta / SHEEN_SECONDS)
	_paint_meter()
	if _remaining_ratio == _target_ratio and _trail_ratio == _remaining_ratio \
			and _phase_mix == phase_target and _damage_light == 0.0 and _sheen == 0.0:
		set_process(false)


## 切换 [param disabled] 后立即收束正在进行的装饰反馈，保留主要读数。
func _set_reduced_effects(disabled: bool) -> void:
	_reduced_effects = disabled
	if disabled:
		_trail_ratio = _remaining_ratio
		_damage_light = 0.0
		_sheen = 0.0
		_paint_meter()


## [param event] 的鼠标坐标驱动让位；点击、滚轮和移动均透传给战场。
func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_update_pointer(event.position)


## 视口或铭牌重新排布后，即使指针静止也刷新让位范围。
func refresh_pointer() -> void:
	if is_visible_in_tree():
		var logical: Vector2 = BattleEnvironmentLens.mouse_position(self) # 暗水折射时沿用战场的实际命中坐标。
		_set_pointer_near(get_global_rect().grow(MOUSE_MARGIN).has_point(logical))


## [param pointer] 使用视口坐标，同一布局缩放下的输入事件和手动重排共用范围。
func _update_pointer(pointer: Vector2) -> void:
	if is_visible_in_tree():
		var canvas: Transform2D = get_global_transform_with_canvas() # 包含 HUD 自身缩放与画布坐标。
		var bounds := Rect2(canvas.origin, size * canvas.get_scale()) # 可见铭牌在视口中的逻辑矩形。
		_set_pointer_near(bounds.grow(MOUSE_MARGIN).has_point(pointer))


## 指针离开窗口后恢复铭牌的正常亮度。
func _on_mouse_exited() -> void:
	if is_visible_in_tree():
		_set_pointer_near(false)


## [param near] 表示指针是否应触发让位，连续同区移动沿用已经启动的补间。
func _set_pointer_near(near: bool) -> void:
	if near == _mouse_near:
		return
	_mouse_near = near
	if is_instance_valid(_pointer_tween):
		_pointer_tween.kill()
	var target: float = mouse_near_opacity if near else 1.0 # 透明状态仍为战场保留少量轮廓。
	_pointer_tween = create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_pointer_tween.tween_method(_set_mouse_alpha, _mouse_alpha, target, POINTER_FADE_SECONDS)


## [param value] 是指针补间提交的透明度系数。
func _set_mouse_alpha(value: float) -> void:
	_mouse_alpha = value
	_apply_visibility_alpha()


## [param alpha] 为专属关卡的可见度系数；负数释放覆盖，其他值限制在 0 至 1。
## 只替换鼠标让位因子，出生、死亡与血量反馈仍完全由本铭牌持有。
func set_stage_visibility(alpha: float) -> void:
	_stage_visibility_alpha = -1.0 if alpha < 0.0 else clampf(alpha, 0.0, 1.0)
	_apply_visibility_alpha()


## 本控件唯一的透明度写入点；未启用关卡覆盖时保持原生行为。
func _apply_visibility_alpha() -> void:
	modulate.a = _life_alpha * (_stage_visibility_alpha if _stage_visibility_alpha >= 0.0 else _mouse_alpha)


## [param boss] 已初始化且最大血量大于零的僵王。[param type_id] 用于配色与取景。
func bind_boss(boss: ZB000Base, type_id: int = 0) -> void:
	bind_bosses([boss], type_id)


## [param bosses] 至少一个已初始化的存活成员，多人必须属于同一分组。
## [param type_id] 来自关卡已有的注册编号，零使用通用配色。
## 分组内成员变化时保留头像和阶段，按最新总血量补间。
func bind_bosses(bosses: Array[ZB000Base], type_id: int = 0) -> void:
	if bosses.is_empty():
		return
	var group_id: int = bosses[0].boss_encounter_group_id() # 首个成员提供本组稳定编号。
	var members_changed: bool = _members != bosses # 只在名单变化时更新信号连接。
	var new_binding: bool = group_id != _group_id or (group_id == 0 and members_changed) # 新遭遇或独立实例。
	if members_changed:
		_sync_member_signals(bosses)
	_group_id = group_id
	if new_binding:
		_type_id = type_id
		boss_icon.present(type_id, bosses[0].boss_portrait_texture)
		_plaque_ink.set_shader_parameter(&"accent", BossArt.accent_for(type_id))
		_last_hp = -1
		_set_phase(bosses[0].boss_phase >= 2, false)
	if group_id != 0 and not _second_phase:
		for boss: ZB000Base in bosses: # 任一成员进入二阶段即可切换同一条血条的外观。
			if boss.boss_phase >= 2:
				_set_phase(true, not new_binding)
				break
	_sync_hp(group_id != 0 and not new_binding)
	if new_binding or _is_fading_out:
		_enter(not new_binding)


## [param depleted] 为 true 或全部绑定成员已死亡时，先清空血量。
## 离场期间解除全部信号连接，淡出完成后发出 [signal signal_fade_finished]。
func fade_out(depleted: bool) -> void:
	if _is_fading_out:
		return
	_is_fading_out = true
	# 死亡通知先于最后的扣血通知，需要在全员死亡时主动清空。
	var empty_bar: bool = depleted
	if not empty_bar and not _members.is_empty():
		empty_bar = true
		for boss: ZB000Base in _members: # 未死亡而离场的角色淡出时保留此前比例。
			if not is_instance_valid(boss) or not boss.is_death:
				empty_bar = false
				break
	_sync_member_signals([])
	_last_hp = -1
	_phase_mix = 1.0 if _second_phase else 0.0
	_sheen = 0.0
	_snap_health(0.0 if empty_bar else _remaining_ratio)
	set_process(false)
	_stop_life_tween()
	_life_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_life_tween.tween_method(_set_life_alpha, _life_alpha, 0.0, death_fade_seconds)
	_life_tween.tween_callback(_finish_fade)


## 开始入场淡入，[param resume] 为 true 时从同组淡出时的透明度接着播放。
func _enter(resume: bool) -> void:
	_is_fading_out = false
	_stop_life_tween()
	if not resume:
		if is_instance_valid(_pointer_tween):
			_pointer_tween.kill()
		_mouse_near = false
		_set_mouse_alpha(1.0)
		_set_life_alpha(0.0)
		if not _second_phase and not _reduced_effects:
			_sheen = 1.0
			set_process(true)
	show()
	set_process_input(true)
	_life_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_life_tween.tween_method(_set_life_alpha, _life_alpha, 1.0, entrance_fade_seconds)


## [param value] 入场和离场补间的透明度系数，取值为 0 至 1。
func _set_life_alpha(value: float) -> void:
	_life_alpha = value
	_apply_visibility_alpha()


## 隐藏已淡出的素材，再通知关卡腾出布局空间。
func _finish_fade() -> void:
	set_process_input(false)
	hide()
	signal_fade_finished.emit()


## [param _remaining] 为单个成员剩余生命，[param _is_drop] 为该成员的掉落开关。
## 同一轮扣血通知合为一次 HUD 读取，让增援或离场先完成登记。
func _on_boss_hp_loss(_remaining: int, _is_drop: bool) -> void:
	if not _hp_sync_queued and not _members.is_empty():
		_hp_sync_queued = true
		_flush_hp.call_deferred()


## 在本轮同步的战斗事件完成后读取最新总量；淡出期间忽略已经排队的通知。
func _flush_hp() -> void:
	_hp_sync_queued = false
	if not _is_fading_out and not _members.is_empty():
		_sync_hp(true)


## 从存活成员的组件合计血量，[param animated] 指定是否从当前绘制比例补间。
## 遭遇指定的固定满值优先于组件最大值，成员离场时分母保持不变。
func _sync_hp(animated: bool) -> void:
	var remaining: int = 0 # 在场成员的实际剩余生命。
	var maximum: int = 0 # 未指定固定满值时使用的组件最大生命之和。
	var fixed_maximum: int = 0 # 由遭遇提供的显示满值，0 表示使用组件数据。
	for boss: ZB000Base in _members: # 管理器死亡回调先移除对应成员，扣血信号稍后发出。
		if not is_instance_valid(boss) or boss.is_death or not is_instance_valid(boss.hp_component):
			continue
		remaining += boss.hp_component.curr_hp
		maximum += boss.hp_component.max_hp
		fixed_maximum = maxi(fixed_maximum, boss.boss_encounter_maximum_hp())
	if fixed_maximum > 0:
		maximum = fixed_maximum
	if remaining == _last_hp and maximum == _last_max_hp:
		return
	_last_hp = remaining
	_last_max_hp = maximum
	var fraction: float = clampf(float(remaining) / float(maxi(maximum, 1)), 0.0, 1.0) # 渲染器只接收归一化比例。
	if not animated or remaining <= 0 or hp_transition_duration <= 0.0:
		_snap_health(fraction)
		return
	var loss: float = _target_ratio - fraction # 只有足以在槽上分辨的实际扣血触发局部高光。
	_target_ratio = fraction
	_health_rate = maxf(absf(_remaining_ratio - fraction), 0.065) / hp_transition_duration
	if loss >= 0.012 and not _reduced_effects:
		_damage_light = maxf(_damage_light, minf(0.80, 0.32 + loss * 1.20))
	set_process(true)


## [param phase] 角色的新阶段编号，第二阶段及以上使用强化色。
func _on_boss_phase_changed(phase: int) -> void:
	if _group_id != 0 and (_second_phase or phase < 2):
		return
	# 独立首领可在阶段切换时替换肖像，共享血条仍保留首次登记成员的头像。
	if _group_id == 0 and not _members.is_empty() and is_instance_valid(_members[0]):
		boss_icon.present(_type_id, _members[0].boss_portrait_texture)
	_set_phase(phase >= 2, true)


## [param second] 是否显示强化色；[param animated] 为 false 时直接恢复该阶段的静止画面。
func _set_phase(second: bool, animated: bool) -> void:
	var changed: bool = _second_phase != second # 重复收到同阶段通知时不重新扫光。
	_second_phase = second
	_refresh_boss_name()
	if not animated or phase_blend_seconds <= 0.0:
		_phase_mix = 1.0 if second else 0.0
		_sheen = 0.0
		_paint_meter()
	elif changed:
		_sheen = 1.0 if second and not _reduced_effects else 0.0
		set_process(true)

## 独立 Boss 提供当前已公开的称谓，分组血条仍显示整个遭遇的阶段名称。
func _refresh_boss_name() -> void:
	if _members.is_empty() or not is_instance_valid(_members[0]):
		return
	var boss: ZB000Base = _members[0] # 血条继承绑定成员的称谓规则。
	var phase: int = 0 if _group_id == 0 else (2 if _second_phase else 1) # 零表示请角色读取实战名。
	var title: String = boss.get_boss_display_name(phase) # 凯莱赫等角色按实际演出公开名字。
	var named_phase: int = 2 if _second_phase and title == boss.get_boss_display_name(2) else 1 # 只有已经公开的称谓才查二阶段译文。
	boss_name.text = BossText.phase_name(_type_id, named_phase, title)


## 立即绘制 [param ratio]，用于初次绑定、存档恢复和离场清槽。
func _snap_health(ratio: float) -> void:
	_target_ratio = ratio
	_remaining_ratio = ratio
	_trail_ratio = ratio
	_damage_light = 0.0
	_paint_meter()


## 铭牌与肖像同步提交各自的状态，所有动效共用单层血槽。
func _paint_meter() -> void:
	var blend: float = smoothstep(0.0, 1.0, _phase_mix) # 阶段明暗过渡在头尾降速。
	var vitals := Vector4(_remaining_ratio, _trail_ratio, blend, _damage_light) # 合并血量与阶段的着色器输入。
	if vitals != _painted_vitals:
		_painted_vitals = vitals
		_plaque_ink.set_shader_parameter(&"vitals", vitals)
	if _sheen != _painted_sheen:
		_painted_sheen = _sheen
		_plaque_ink.set_shader_parameter(&"sheen_progress", _sheen)
	boss_icon.set_phase_mix(blend)


## 同步 [param bosses] 的血量、阶段和称谓连接，保留在场成员原有的连接顺序。
func _sync_member_signals(bosses: Array[ZB000Base]) -> void:
	for boss: ZB000Base in _members: # 从快照中移除的成员不再更新血条。
		if not is_instance_valid(boss) or bosses.has(boss):
			continue
		if is_instance_valid(boss.hp_component) and boss.hp_component.signal_hp_loss.is_connected(_on_boss_hp_loss):
			boss.hp_component.signal_hp_loss.disconnect(_on_boss_hp_loss)
		if boss.signal_boss_phase_changed.is_connected(_on_boss_phase_changed):
			boss.signal_boss_phase_changed.disconnect(_on_boss_phase_changed)
		if boss.signal_boss_display_name_changed.is_connected(_refresh_boss_name):
			boss.signal_boss_display_name_changed.disconnect(_refresh_boss_name)
	for boss: ZB000Base in bosses: # 新成员接入同一条血条的更新入口。
		if not _members.has(boss):
			boss.hp_component.signal_hp_loss.connect(_on_boss_hp_loss)
			boss.signal_boss_phase_changed.connect(_on_boss_phase_changed)
			boss.signal_boss_display_name_changed.connect(_refresh_boss_name)
	_members.assign(bosses)


## 停止现有入场或离场补间，并取消其后续回调。
func _stop_life_tween() -> void:
	if is_instance_valid(_life_tween):
		_life_tween.kill()
	_life_tween = null


## 关卡退出时断开信号并取消未完成的动画。
func _exit_tree() -> void:
	_sync_member_signals([])
	_stop_life_tween()
	if is_instance_valid(_pointer_tween):
		_pointer_tween.kill()
