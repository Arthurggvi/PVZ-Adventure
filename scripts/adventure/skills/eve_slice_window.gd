## 星图绘制的单指/左键事务。按下后即可滑切；触到真实受击框才开始计时并接管这一笔。
extends Control

## 使用现有战场前置路由，原有双指操作优先。
const Router = preload("res://scripts/battle/input/battle_pointer_router.gd")
## 新输入只在现有角色切入收完后开放。
const CutIn = preload("res://scripts/adventure/skills/character_skill_cut_in.gd")
## 原生棋盘、工具与控件资格。
const Gate = preload("res://scripts/adventure/skills/eve_slice_input_gate.gd")
## 连续形状查询与真实伤害回执。
const Hits = preload("res://scripts/adventure/skills/eve_slice_hits.gd")
## 无字示意、刀光和实接触星晶。
const Art = preload("res://scripts/adventure/skills/eve_slice_art.gd")
## 交警第一次实际切中的计时提示。
const CharacterSkillWorldCue := preload("res://scripts/adventure/skills/character_skill_world_cue.gd")
## 与刀光分层的无字全屏星座边缘。
const Vignette = preload("res://scripts/adventure/skills/eve_slice_vignette.gd")
## 轻挥和接触分别使用现有短音，避免连续滑动时互相淹没。
const SWING: AudioStream = preload("res://assets/audio/SFX/item/swing.ogg")
const CONTACT: AudioStream = preload("res://assets/audio/SFX/item/chime.ogg")
## 手抖死区，以原画视口像素计；本技能没有按压时长门槛。
const SWIPE_SLOP: float = 4.5

## 本次伊芙或借用身份。
var _context: CharacterSkillContext
## 轮次和阶段离场时连同指针状态一起回收。
var _source: RepeaterShotContext
## 战场路由的临时认领者寿命与本窗口相同。
var _router: Node
## 当前单笔的形状查询与承伤去重。
var _hits := Hits.new()
## 有界的指针样本和接触回执。
var _art: Art
## 暗角归属同一施放窗口，只消费现有首刀和时间读数。
var _vignette: Vignette
## 原生切入是否收完。
var _ready_to_cut: bool = false
## 第一笔有效接触前维持完整时长。
var _timing: bool = false
## 停止接收新划切，已确认的光效和原指针善后仍可完成。
var _ended: bool = false
## 每一笔从合法棋盘按下才开放。
var _stroke_open: bool = false
## 确认出伤或接触后，吞掉这一笔残余输入直到原指针释放。
var _claimed: bool = false
## 已接触的次数，首个接触才扣一刀。
var _stroke_contacts: int = 0
## 下一段是否是该笔第一段可见刀光。
var _fresh_trail: bool = true
## 当前是否使用鼠标流；手机开模拟鼠标时也使用这一路。
var _mouse_stroke: bool = false
## 当前鼠标设备，防止同时连接的触屏抢掉真实鼠标的释放。
var _mouse_device: int = 0
## 原生非模拟单指模式的当前触点，负数表示没有。
var _touch_index: int = -1
## 用于撤销旧触摸按压时保留该输入设备。
var _touch_device: int = 0
## 始终记录真实触点，阻止首指和次指合成一刀。
var _touches: Dictionary[int, Vector2] = {}
## 上一个越过消抖门槛的实际指针位置。
var _previous_pointer: Vector2
## 上一个呈现于原画的点；同一份坐标用于视效和命中。
var _previous_source: Vector2
## 首刀后的原始总秒数。
var _duration: float
## 剩余有效秒数，只有接触后才减少。
var _remaining: float
## 按技能等级决定的单刀伤害。
var _damage: int
## 剩余允许命中的划动次数。
var _cuts: int
## 换算成无字刻度时的初始刀数。
var _total_cuts: int
## 本窗口的剩余总碰撞数。
var _contacts_left: int
## 连划时合并近邻的确认音，不合并伤害。
var _audio_gap: float = 0.0

## [param context] 来自正式施放事务，[param duration] 和 [param damage] 均按该技能等级。
func _init(context: CharacterSkillContext, duration: float, damage: int) -> void:
	_context = context
	_source = context.state_source()
	_duration = duration
	_remaining = duration
	_damage = damage
	_total_cuts = roundi(duration * 6.0)
	_cuts = _total_cuts
	_contacts_left = roundi(duration * 20.0)

## 原按钮与原技能切入仍是唯一入口，控件本身不参与 GUI 命中。
func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	process_mode = PROCESS_MODE_ALWAYS
	z_index = 9
	_router = Router.attach_claimant(_context.game, self)
	_vignette = Vignette.new()
	if _context.outfit_id() == EquipmentCatalog.EVE_TRAFFIC:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_art = load("res://scripts/adventure/skills/city_life/eve_slice.gd").new()
		_vignette.edge_shader = load("res://shaders/adventure/city_life_patrol.gdshader")
	else:
		_art = Art.new()
	add_child(_vignette)
	var lead: Tween = create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_STOP) # 与原切入使用同一实秒周期。
	lead.tween_interval(CutIn.DURATION)
	lead.tween_callback(func(): _ready_to_cut = true)

## [param delta] 是战斗秒。场景暂停清除旧笔，计时和名额保持。
func _process(delta: float) -> void:
	if _source == null or not _source.is_active():
		_art.clear()
		_vignette.clear()
		_end()
	elif get_tree().paused:
		_stroke_open = false
		_art.clear()
		_vignette.suspend()
		queue_redraw()
		return
	else:
		_art.advance(delta)
		_audio_gap = maxf(0.0, _audio_gap - delta)
		var unobscured: bool = Gate.ui_open(_context) # 同一门禁也让暗角退到弹窗和暂停之下。
		if not _ended and _ready_to_cut:
			if not unobscured:
				_stroke_open = false
			if _timing:
				_remaining = maxf(0.0, _remaining - delta)
			if _remaining <= 0.0 or _contacts_left <= 0 or (_cuts <= 0 and not _stroke_open):
				_end()
		_vignette.update_frame(delta, _ready_to_cut and not _ended, _timing, _remaining / _duration, unobscured)
	if _ended and not _claimed and _art.is_empty() and _vignette.is_settled():
		queue_free()
	queue_redraw()

## [param event] 来自既有战场路由；[param original_claim] 优先让给已确认的双指张开。
func route_pointer(event: InputEvent, original_claim: bool) -> bool:
	if event.has_meta(BattleEnvironmentLens.PHYSICAL_POINTER_POSITION):
		return false # 透镜合成的悬停更新不能当作一次物理挥刀。
	if original_claim:
		_stroke_open = false
	if (event is InputEventScreenTouch or event is InputEventScreenDrag) and event.device != InputEvent.DEVICE_ID_EMULATION:
		return _route_touch(event, original_claim)
	if not event is InputEventMouse or _touch_index >= 0:
		return false
	if event.device == InputEvent.DEVICE_ID_EMULATION and not Input.emulate_mouse_from_touch:
		return false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.canceled or not event.pressed:
			return _finish_stroke(event.position, event.canceled) if _mouse_stroke and event.device == _mouse_device else false
		if _claimed and _mouse_device != event.device:
			return false
		_reset_stroke()
		if not original_claim and _touches.size() < 2:
			_mouse_stroke = true
			_mouse_device = event.device
			_begin(event.position)
		return false
	if event is InputEventMouseMotion and _mouse_stroke and event.device == _mouse_device:
		if not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_reset_stroke() # 系统没有送来释放时，不让下次悬停接续旧笔。
			return false
		return _move_stroke(event.position)
	return false

## [param event] 是原始触点。[param original_claim] 来自既有双指张开处理器。
## 有模拟鼠标时仅跟踪触点数，另一套事件不会再次沿同一路径结算。
func _route_touch(event: InputEvent, original_claim: bool) -> bool:
	var owns_touch: bool = _claimed and (not _mouse_stroke or _mouse_device == InputEvent.DEVICE_ID_EMULATION) # 混合设备各自释放。
	if event is InputEventScreenDrag:
		if _touches.has(event.index):
			_touches[event.index] = event.position
		if event.index == _touch_index:
			return _move_stroke(event.position)
		return owns_touch
	if event.pressed and not event.canceled:
		_touches[event.index] = event.position
		_touch_device = event.device
		if _touches.size() > 1:
			_stroke_open = false
		elif not _mouse_stroke and not Input.emulate_mouse_from_touch and not original_claim:
			_touch_index = event.index
			_begin(event.position)
		return owns_touch
	if event.index == _touch_index:
		owns_touch = _finish_stroke(event.position, event.canceled)
	_touches.erase(event.index)
	return owns_touch

## [param point] 为按下处。保留原本的普通点按，直到指针确实划到敌人。
func _begin(point: Vector2) -> void:
	if not _ready_to_cut or _ended or _cuts <= 0:
		return
	var raw_source: Vector2 = BattleEnvironmentLens.map_pointer(get_viewport(), point) # 使用原生折射前置映射。
	var world_tip: Vector2 = Gate.world(_context, raw_source) # 和目标受击框同空间。
	if not Gate.can_begin(_context, get_viewport(), raw_source, world_tip):
		return
	_stroke_open = true
	_previous_pointer = point
	_previous_source = raw_source
	_hits.begin_swipe()

## [param point] 为这一段的真实指针终点；相邻事件组成连续扫掠，不依赖按下年龄或帧率。
func _move_stroke(point: Vector2) -> bool:
	if not _stroke_open or _ended or _previous_pointer.distance_squared_to(point) < SWIPE_SLOP * SWIPE_SLOP:
		return _claimed
	var raw_source: Vector2 = BattleEnvironmentLens.map_pointer(get_viewport(), point) # 绘制层同样转到原画坐标，避免透镜重复偏移。
	var world_tip: Vector2 = Gate.world(_context, raw_source) # 原生世界受击形状末端。
	if not Gate.can_stroke(_context):
		_stroke_open = false
		return _claimed
	var to_local: Transform2D = get_global_transform_with_canvas().affine_inverse() # 同画布的提示和刀光共用该变换。
	var local_from: Vector2 = to_local * _previous_source # 刀光从上一段终点连续前进。
	var local_to: Vector2 = to_local * raw_source # 与实际击中位置使用同一份环境坐标。
	var origin: Vector2 = Gate.world(_context, _previous_source) # 扫掠起点可与实际帧率无关。
	_art.trace(local_from, local_to, _fresh_trail)
	if _fresh_trail:
		SoundManager.play_sfx_with_pool(SWING, -13.0, 1.24, true, SoundManager.SFXSpace.UI, &"eve_swipe")
		_fresh_trail = false
	_previous_pointer = point
	_previous_source = raw_source
	var result: Dictionary = _hits.cut(_context, origin, world_tip, _damage, _contacts_left) # 即使空挥也有刀光。
	if result.used == 0:
		return _claimed
	if not _timing and _context.outfit_id() == EquipmentCatalog.EVE_TRAFFIC:
		CharacterSkillWorldCue.play(self, "city_life/crossing", -5.0, 1.14)
	_vignette.strike(not _timing)
	if not _claimed:
		_claimed = true
		Gate.cancel_original_press(get_viewport(), _touches, point, _mouse_stroke, _mouse_device, _touch_device)
		_cuts -= 1
		_timing = true
	_stroke_contacts += int(result.used)
	_contacts_left -= int(result.used)
	var targets: PackedInt64Array = result.targets # 给视觉和既有事件下游使用真正的承伤者。
	_show_contacts(targets, local_from.direction_to(local_to))
	_context.game.character_skill_runtime.eve_slice_committed.emit(PackedVector2Array([origin, world_tip]), targets, _cuts)
	if _contacts_left <= 0 or (_cuts <= 0 and _stroke_contacts >= Hits.PER_CUT):
		_end()
	return true

## 尾段可能与抬起一起送达；真实 [param point] 可以完成末次扫掠，系统 [param canceled] 则直接清空。
func _finish_stroke(point: Vector2, canceled: bool) -> bool:
	var consumed: bool = _claimed # 即使暂停或到期，已取消的原点击不能被抬起重新触发。
	if not canceled:
		consumed = _move_stroke(point) or consumed
	_reset_stroke()
	return consumed

## [param ids] 为实际承伤回执。[param direction] 仅用于旋转实体碎冰，不参加碰撞。
func _show_contacts(ids: PackedInt64Array, direction: Vector2) -> void:
	if ids.is_empty():
		return
	var host: Node2D = _context.game.bombs # 原生世界场景用于投影实际扣血位置。
	var projection: Transform2D = get_global_transform_with_canvas().affine_inverse() \
		* host.get_global_transform_with_canvas() * host.global_transform.affine_inverse() # 从世界坐标缩回原画。
	for id: int in ids: # 不在纯路径或护盾空挡上冒伤害亮闪。
		var target: Character000Base = instance_from_id(id) as Character000Base # 查找本次同步回执中的实际承伤者。
		if is_instance_valid(target):
			_art.contact(projection * ElectricPeaFlightQuery.target_position(target), direction)
	if _audio_gap <= 0.0:
		SoundManager.play_sfx_with_pool(CONTACT, -14.0, 1.31, true, SoundManager.SFXSpace.UI, &"eve_swipe_hit")
		_audio_gap = 0.105

## 指示器紧邻正式末槽，不在屏幕下方覆盖战场。
func _draw() -> void:
	if get_tree().paused:
		return
	if _ready_to_cut and not _ended and _context.is_active() and Gate.ui_open(_context):
		var buttons: Array[CharacterSkillHud] = _context.game._character_skill_huds # 借用技能时同样跟随本场的原生栏位。
		if not buttons.is_empty():
			var button: Control = buttons.back() # 伊芙的星图绘制位于第三槽。
			if button.is_visible_in_tree():
				var bounds: Rect2 = button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, button.size) # 包含安卓按钮的缩放。
				var anchor := Vector2(bounds.get_center().x, bounds.end.y) # 桌面的提示浮在技能槽下方。
				var gap := Vector2(2.0, 25.0) # 给划切图形和倒计时环留出高度。
				if OS.has_feature("android"):
					var right_side: bool = bounds.get_center().x > get_viewport_rect().get_center().x # 左右两种安卓布局都朝棋盘内侧。
					anchor = Vector2(bounds.position.x if right_side else bounds.end.x, bounds.get_center().y)
					gap = Vector2(-46.0 if right_side else 46.0, 0.0)
				_art.draw_cue(self, get_global_transform_with_canvas().affine_inverse() * anchor + gap,
					_timing, _remaining / _duration, _cuts, _total_cuts)
	_art.draw_strokes(self)

## 结束后保留本笔的最终余光，但停止接收新划线。
func _end() -> void:
	_ended = true
	_stroke_open = false

## 清除物理指针所有权；下一次独立按下开始新的真实结算笔。
func _reset_stroke() -> void:
	_stroke_open = false
	_claimed = false
	_stroke_contacts = 0
	_fresh_trail = true
	_mouse_stroke = false
	_touch_index = -1

## 窗口失焦或后台挂起时，后续移动不能延续尚未释放的旧笔。
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_reset_stroke()
		_touches.clear()
		_art.clear()

## 只卸下当前技能自身注册的输入，避免影响战场的其他指针功能。
func _exit_tree() -> void:
	if is_instance_valid(_router):
		_router.detach_claimant(self)
