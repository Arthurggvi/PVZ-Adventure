## 不夜城独有的 HUD 让景：只乘稳定容器的透明度，保留原生布局、显隐与输入。
## 暂停和低特效下仍工作；僵王铭牌通过原生可选入口合成系数，保留生命期动画。
extends Node

## 远离操作区时保留可辨认的读数和轮廓，明亮广告背景下仍能查看资源与战况。
const IDLE_ALPHA: float = 0.40
## 手机没有悬停预览，背后有霓虹与车灯时也要能直接读出阳光数、费用和冷却。
const MOBILE_IDLE_ALPHA: float = 0.90
## 鼠标进入与离开采用不同的逻辑像素边距，避免边缘反复闪动。
const ENTER_MARGIN: float = 48.0
## 已进入的分区保留到更宽的离开边缘。
const EXIT_MARGIN: float = 64.0
## 靠近时恢复完整透明度的真实秒数。
const REVEAL_SECONDS: float = 0.15
## 离开宽限结束后收淡的真实秒数。
const FADE_SECONDS: float = 0.35
## 鼠标离开或取消手持后，保留读数的真实秒数。
const LEAVE_GRACE: float = 0.60
## 触点释放后或刚切到键盘导航时，保留完整读数的真实秒数。
const INPUT_HOLD: float = 3.0
## 只检查已知 HUD 入口，每秒补一次后建的技能按钮。
const DISCOVERY_SECONDS: float = 1.0
## 布局只从缓存的控件取样，不逐帧遍历场景树。
const BOUNDS_SECONDS: float = 0.10
## 可绘制到控件矩形之外的原生面板和按钮样式。
const STYLE_NAMES: Array[StringName] = [&"panel", &"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]

## 唯一宿主，离开本关时一起释放。
var _battle: MainGameManager
## 分区各有独立的根容器、真实边界、宽限和透明度过渡。
var _groups: Dictionary = {}
## 本场原生暂停菜单；少数战斗演出中打开它不会暂停场景树。
var _pause_menu: Control
## 本场原生对话框，同样需要恢复完整 HUD。
var _dialog: Control
## 下次补充动态技能及可见几何缓存的真实时刻。
var _next_discovery: float = 0.0
## 下次更新已缓存控件几何的真实时刻。
var _next_bounds: float = 0.0
## 每个真实触点曾操作过的分区；拖出分区后仍保持可见。
var _touch_groups: Dictionary = {}
## 无悬停输入模式忽略系统模拟的旧鼠标位置。
var _touch_mode: bool = OS.has_feature("mobile")
## 只有键盘或手柄导航的焦点需要持续显示，鼠标遗留焦点不会阻止淡出。
var _keyboard_mode: bool = false
## 新切换到键盘或手柄后，暂时显示所有入口供定位。
var _keyboard_until: float = 0.0
## 窗口外不使用最后一次缓存的鼠标坐标。
var _mouse_inside: bool = true

## [param battle] 是已经入树的当前不夜城战斗；只登记已有的原生控件。
func setup(battle: MainGameManager) -> void:
	_battle = battle
	_pause_menu = battle.get_node_or_null("CanvasLayerUI/All_UI/BattlePauseMenu") as Control
	_dialog = battle.get_node_or_null("CanvasLayerUI/All_UI/Dialog") as Control
	_discover_roots()
	_refresh_bounds()

## 逻辑独立于换肤节点是否启用反光或逐帧处理。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_window().mouse_entered.connect(_on_mouse_entered)
	get_window().mouse_exited.connect(_on_mouse_exited)
	get_viewport().size_changed.connect(_invalidate_bounds)

## [param _delta] 不参与计时；使用真实时钟，2×、暂停和低帧率不缩短宽限。
func _process(_delta: float) -> void:
	if not is_instance_valid(_battle) or not _battle.is_inside_tree():
		return
	var now: float = _now() # 所有分区共用这一帧的真实时刻。
	if now >= _next_discovery:
		_discover_roots()
		_next_discovery = now + DISCOVERY_SECONDS
	if now >= _next_bounds:
		_refresh_bounds()
		_next_bounds = now + BOUNDS_SECONDS
	var full_reason: StringName = _full_visibility_reason() # 暂停与弹窗需要立即恢复，并保留可查询的锁因。
	var force_full: bool = not full_reason.is_empty() # 选卡和结算也不等待补间。
	var holding: bool = is_instance_valid(_battle.hand_manager) and _battle.hand_manager.has_active_board_action() # 原生选卡、铲子和手套状态。
	var focus: Control = get_viewport().gui_get_focus_owner() # 键盘与手柄共用 GUI 的真实焦点。
	var pointer: Vector2 = get_viewport().get_mouse_position() # 与含 CanvasLayer 变换的边界同属视口坐标。
	for key: StringName in _groups: # 每个分区只检查自身边界，其他区可继续让景。
		var group: Dictionary = _groups[key] # 根节点的原有透明度与本层系数分开保存。
		if force_full:
			group["last_active"] = now
			group["near"] = false
			group["lock_reason"] = full_reason
			_set_alpha_immediately(group, 1.0, now)
			continue
		var margin: float = EXIT_MARGIN if bool(group["near"]) else ENTER_MARGIN # 离开边缘比进入边缘更宽。
		var near: bool = not _touch_mode and _mouse_inside and _point_near(group, pointer, margin) # 不用手机模拟鼠标常驻激活。
		group["near"] = near
		var reason: StringName = &"" # 只记录真正阻止本区收淡的状态，供临时画面验收。
		if key == &"cards_tools" and holding:
			reason = &"held_card_or_tool"
		elif _touch_holds(key):
			reason = &"touch_pressed"
		elif now < float(group["touch_until"]):
			reason = &"touch_hold"
		elif _keyboard_mode and _contains_focus(group, focus):
			reason = &"keyboard_focus"
		elif now < _keyboard_until:
			reason = &"keyboard_hold"
		elif near:
			reason = &"pointer_near"
		if not reason.is_empty():
			group["last_active"] = now
		elif now - float(group["last_active"]) < LEAVE_GRACE:
			reason = &"leave_grace"
		group["lock_reason"] = reason
		var idle := MOBILE_IDLE_ALPHA if Global.mobile.enabled else IDLE_ALPHA # 保留靠近与按下时的渐显反馈。
		var target: float = 1.0 if not reason.is_empty() else idle # 宽限只在离开后消耗。
		_advance_alpha(group, target, now)

## [param event] 只观察输入；不消费事件，不改变原生鼠标过滤，首个触摸仍执行原动作。
func _input(event: InputEvent) -> void:
	if not is_instance_valid(_battle):
		return
	var now: float = _now() # 触控保持时间使用与淡入相同的真实时钟。
	if event is InputEventScreenTouch:
		_touch_mode = true
		_keyboard_mode = false
		_track_touch(event.index, event.position, not event.pressed, now)
	elif event is InputEventScreenDrag:
		_touch_mode = true
		_keyboard_mode = false
		_track_touch(event.index, event.position, false, now)
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		_touch_mode = false
		_keyboard_mode = false
		_mouse_inside = true
	elif (event is InputEventKey and event.pressed) or (event is InputEventJoypadButton and event.pressed) \
			or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.35):
		_keyboard_mode = true
		_keyboard_until = now + INPUT_HOLD

## [param index] 标识实际手指，[param point] 是视口坐标；[param released] 保留松手后的读数。
## [param now] 使用真实时刻；不把第一次轻触改为仅显示界面的操作。
func _track_touch(index: int, point: Vector2, released: bool, now: float) -> void:
	_refresh_bounds()
	var keys: Array = _touch_groups.get(index, []) # 手指离开按钮后仍记得最初操作的分区。
	for key: StringName in _groups: # 触到任何已登记区域都可立即恢复其可见性。
		var group: Dictionary = _groups[key] # 不改变该分区的任何输入状态。
		if _point_near(group, point, ENTER_MARGIN) and not keys.has(key):
			keys.append(key)
	for key: StringName in keys: # 同一次拖动可经过多个分区，松手后统一保留三秒。
		var group: Dictionary = _groups[key] # 本层只保留阅读时间，不伪造选择。
		group["touch_until"] = now + INPUT_HOLD
		group["lock_reason"] = &"touch_hold" if released else &"touch_pressed"
		group["last_active"] = now
		_set_alpha_immediately(group, 1.0, now)
	if released:
		_touch_groups.erase(index)
	else:
		_touch_groups[index] = keys

## 已失焦的触点不会永久锁住分区；恢复后继续读取正式手持状态。
## [param what] 来自引擎的窗口与应用通知。
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_touch_groups.clear()

## 返回全局保留完整 HUD 的原因；空值表示可以按分区让景。
func _full_visibility_reason() -> StringName:
	if get_tree().paused:
		return &"paused"
	if _battle.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		return &"outside_combat"
	if is_instance_valid(_pause_menu) and _pause_menu.is_visible_in_tree():
		return &"pause_menu"
	if is_instance_valid(_dialog) and _dialog.is_visible_in_tree():
		return &"dialog"
	if get_viewport().gui_is_dragging():
		return &"gui_drag"
	if PVZCheat.is_open():
		return &"cheat_panel"
	return &""

## 每秒只访问这几处权威入口；动态技能来自管理器的现有数组，不搜索整棵场景树。
func _discover_roots() -> void:
	if not is_instance_valid(_battle):
		return
	for key: StringName in _groups.keys(): # 释放旧铭牌后删除空分区，避免跨波次积累弱引用。
		var live: Array[Dictionary] = [] # 只保留仍在当前场景中的根。
		for root: Dictionary in _groups[key]["roots"]: # 动态技能与铭牌可能已经被正式管理器释放。
			if is_instance_valid((root["node"] as WeakRef).get_ref()):
				live.append(root)
		if live.is_empty():
			_groups.erase(key)
		else:
			_groups[key]["roots"] = live
	_register_root(&"cards_tools", _battle.get_node_or_null("CanvasLayerCardSlot/CardSlotRoot/BattleBar") as Control)
	var profile: Control = _battle.battle_profile_hud as Control # 根透明度属于神殿徽章原生入场补间。
	if is_instance_valid(profile):
		for visual: Node in profile.get_children(): # 头像、名字、等级、底图和画框各自稳定；保留根上的 reveal 因子。
			if visual is Control:
				_register_root(&"profile_skills", visual as Control)
	for skill: CharacterSkillHud in _battle._character_skill_huds: # 桌面与安卓都取实际按钮，不同时处理其父列。
		_register_root(&"profile_skills", skill)
	_register_root(&"menu_speed", _battle.get_node_or_null("CanvasLayerUI/All_UI/MainGameMenuButton") as Control)
	_register_root(&"menu_speed", _battle.get_node_or_null("CanvasLayerUI/All_UI/BattleSpeedButton") as Control)
	_register_root(&"wave", _battle.get_node_or_null("CanvasLayerUI/LevelInfo/WaveProgressRoot") as Control)
	_register_root(&"wave", _battle.get_node_or_null("CanvasLayerUI/LevelInfo/RoundLabel") as Control)
	if is_instance_valid(_battle.level_info):
		for child: Node in _battle.level_info.get_children(): # 只检查原生关卡信息层的直属铭牌。
			if child is BossHpProgressBar:
				_register_root(StringName("boss_%d" % child.get_instance_id()), child as Control)
	# 铭牌仍由原生脚本唯一写入 modulate；本关只提交独立可见度系数。
	for group: Dictionary in _groups.values(): # 几何只缓存稳定根下面当前可见的控件。
		for root: Dictionary in group["roots"]: # 已释放的技能或卡槽会在读取时自动跳过。
			var control: Control = (root["node"] as WeakRef).get_ref() as Control # 不持有场景外对象。
			var samples: Array[Dictionary] = [] # 容器自身为零尺寸时由可见子控件补足边界。
			if is_instance_valid(control):
				_collect_visible_controls(control, samples)
			root["samples"] = samples
	_next_bounds = 0.0

## [param key] 是共同显隐的操作分区；[param control] 为稳定容器，或有原生可见度入口的僵王铭牌。
func _register_root(key: StringName, control: Control) -> void:
	if not is_instance_valid(control):
		return
	for group: Dictionary in _groups.values(): # 注册时检查祖先关系，避免两次相乘。
		for root: Dictionary in group["roots"]: # 同一容器只能由本控制器登记一次。
			var existing: Control = (root["node"] as WeakRef).get_ref() as Control # 可能已有动态控件被释放。
			if is_instance_valid(existing) and (existing == control or existing.is_ancestor_of(control) or control.is_ancestor_of(existing)):
				return
	if not _groups.has(key):
		_groups[key] = {"roots": [], "bounds": [], "alpha": 1.0, "target": 1.0, "start_alpha": 1.0,
			"started": _now(), "last_active": _now(), "touch_until": 0.0, "near": false, "lock_reason": &"leave_grace"}
	var group: Dictionary = _groups[key] # 原生根透明度只捕获一次，避免将已经收淡的值当成底色。
	group["roots"].append({"node": weakref(control), "source_alpha": control.modulate.a, "samples": []})
	control.item_rect_changed.connect(_invalidate_bounds)

## [param node] 限于已登记的 HUD 子树，[param samples] 保存几何引用；隐藏的选卡页整支跳过。
func _collect_visible_controls(node: Node, samples: Array[Dictionary]) -> void:
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():
		return
	if node is Control:
		var control: Control = node as Control # 只采几何，绝不改变子控件颜色或透明度。
		var styles: Array[StyleBox] = [] # 实际 StyleBoxTexture 的扩边也属于可见区域。
		for style_name: StringName in STYLE_NAMES: # 每秒采样样式引用，逐帧无需查询主题。
			if control.has_theme_stylebox(style_name):
				var style: StyleBox = control.get_theme_stylebox(style_name) # 共享资源只读。
				if style is StyleBoxTexture or style is StyleBoxFlat:
					styles.append(style)
		samples.append({"node": weakref(control), "styles": styles})
	for child: Node in node.get_children(): # 只深入本分区，不跨独立画布。
		if not child is CanvasLayer:
			_collect_visible_controls(child, samples)

## 缓存的控件通过完整画布变换映射到视口；不假定窗口分辨率或 HUD 缩放。
func _refresh_bounds() -> void:
	for group: Dictionary in _groups.values(): # 同一组的离散根保持多块矩形，不把中间战场围进去。
		var regions: Array[Rect2] = [] # 安卓技能列与左上头像可以处在画面两侧。
		for root: Dictionary in group["roots"]: # 每个稳定根拥有自己的实际可见范围。
			var bounds := Rect2() # 零尺寸容器本身不占区域，由子控件绘制范围建立包围盒。
			for sample: Dictionary in root["samples"]: # 此数组只在低频发现阶段重建。
				var control: Control = (sample["node"] as WeakRef).get_ref() as Control # 布局更新后仍使用当前变换。
				if not is_instance_valid(control) or not control.is_visible_in_tree():
					continue
				var local_rect := Rect2(Vector2.ZERO, control.size) # 原生矩形是样式扩边的起点。
				for style: StyleBox in sample["styles"]: # 面板左侧阳光读数等外扩部分也能触发恢复。
					local_rect = local_rect.merge(Rect2(Vector2.ZERO, control.size).grow_individual(
						float(style.get("expand_margin_left")), float(style.get("expand_margin_top")),
						float(style.get("expand_margin_right")), float(style.get("expand_margin_bottom"))))
				var projected: Rect2 = control.get_global_transform_with_canvas() * local_rect # 含旋转、缩放与 CanvasLayer 的视口包围盒。
				if projected.has_area():
					bounds = bounds.merge(projected) if bounds.has_area() else projected
			if bounds.has_area():
				regions.append(bounds)
		group["bounds"] = regions

## 布局或视口变化只标记重新取样，不遍历战场节点。
func _invalidate_bounds() -> void:
	_next_bounds = 0.0

## [param group] 的任一真实矩形距 [param point] 不超过 [param margin] 时返回 true。
func _point_near(group: Dictionary, point: Vector2, margin: float) -> bool:
	for bounds: Rect2 in group["bounds"]: # 分离的操作入口分别扩边，间隔仍交给战场。
		if bounds.grow(margin).has_point(point):
			return true
	return false

## [param group] 包含当前 [param focus] 或其祖先时返回 true；不修改焦点。
func _contains_focus(group: Dictionary, focus: Control) -> bool:
	if not is_instance_valid(focus) or not focus.is_visible_in_tree():
		return false
	for root: Dictionary in group["roots"]: # 焦点可位于真实按钮或任意原生子控件。
		var control: Control = (root["node"] as WeakRef).get_ref() as Control # 跳过已经释放的动态入口。
		if is_instance_valid(control) and (control == focus or control.is_ancestor_of(focus)):
			return true
	return false

## 返回 [param key] 是否仍被一个实际未松开的手指持有。
func _touch_holds(key: StringName) -> bool:
	for keys: Array in _touch_groups.values(): # 通常只有一个触点，不分配额外手势状态机。
		if keys.has(key):
			return true
	return false

## [param group] 追随 [param target]；[param now] 为真实时间，完整过渡分别耗时 0.15 与 0.35 秒。
func _advance_alpha(group: Dictionary, target: float, now: float) -> void:
	if not is_equal_approx(float(group["target"]), target):
		group["start_alpha"] = group["alpha"]
		group["target"] = target
		group["started"] = now
	var seconds: float = REVEAL_SECONDS if target > float(group["start_alpha"]) else FADE_SECONDS # 中断过渡从当前可见度继续。
	var progress: float = clampf((now - float(group["started"])) / seconds, 0.0, 1.0) # 真实时间保证快进时手感一致。
	var eased: float = progress * progress * (3.0 - 2.0 * progress) # 两端平滑，不制造突然的亮度跳变。
	group["alpha"] = lerpf(float(group["start_alpha"]), target, eased)
	_apply_alpha(group)

## [param group] 在触摸、暂停或弹窗时立即恢复 [param alpha]；[param now] 同步后续过渡起点。
func _set_alpha_immediately(group: Dictionary, alpha: float, now: float) -> void:
	group["alpha"] = alpha
	group["target"] = alpha
	group["start_alpha"] = alpha
	group["started"] = now
	_apply_alpha(group)

## [param group] 对稳定根乘原有 alpha；铭牌交回原生合成入口，子节点冷却与禁用动画原样保留。
func _apply_alpha(group: Dictionary) -> void:
	for root: Dictionary in group["roots"]: # 祖先与后代不会同时出现在登记表。
		var control: Control = (root["node"] as WeakRef).get_ref() as Control # 场景正在销毁时安全跳过。
		if control is BossHpProgressBar:
			(control as BossHpProgressBar).set_stage_visibility(float(group["alpha"]))
		elif is_instance_valid(control):
			control.modulate.a = float(root["source_alpha"]) * float(group["alpha"])

## 返回轻量只读快照，供临时画面验收查询；正式运行不写日志或文件。
func diagnostics() -> Dictionary:
	var full_reason: StringName = _full_visibility_reason() if is_instance_valid(_battle) else &"no_battle" # 当前全局恢复原因。
	var result: Dictionary = {"touch_mode": _touch_mode, "keyboard_mode": _keyboard_mode,
		"input_mode": "touch" if _touch_mode else ("keyboard" if _keyboard_mode else "mouse"),
		"active": full_reason.is_empty(), "force_full": not full_reason.is_empty(), "lock_reason": full_reason,
		"boss_health": "native_lifecycle_with_stage_factor", "groups": {}} # 原生 Boss 生命周期动画继续合成透明度。
	for key: StringName in _groups: # 只返回数值、路径和矩形，不暴露可写的运行字典。
		var group: Dictionary = _groups[key] # 当前独立分区的轻量状态。
		var roots: Array[Dictionary] = [] # 实际 modulate 与乘数分列，便于识别叠乘问题。
		for root: Dictionary in group["roots"]: # 弱引用失效时不产生无效对象信息。
			var control: Control = (root["node"] as WeakRef).get_ref() as Control # 路径仍属于当前场景。
			if is_instance_valid(control):
				roots.append({"path": String(control.get_path()), "alpha": control.modulate.a,
					"source_alpha": root["source_alpha"], "native_visibility": control is BossHpProgressBar,
					"visible": control.is_visible_in_tree()})
		result["groups"][key] = {"alpha": group["alpha"], "target": group["target"],
			"near": group["near"], "lock_reason": group["lock_reason"],
			"bounds": group["bounds"].duplicate(), "roots": roots}
	return result

## 返回秒为单位的单调真实时间，独立于战斗倍率和场景暂停。
func _now() -> float:
	return float(Time.get_ticks_usec()) / 1000000.0

## 鼠标重新进入窗口后重新允许附近分区恢复。
func _on_mouse_entered() -> void:
	_mouse_inside = true

## 鼠标离开窗口后，各分区沿用正常宽限和淡出。
func _on_mouse_exited() -> void:
	_mouse_inside = false

## 本关控制器释放时恢复捕获的根透明度，不遗留对原生 HUD 的修改。
func _exit_tree() -> void:
	for group: Dictionary in _groups.values(): # 即使宿主开始释放，也恢复仍存活的根。
		for root: Dictionary in group["roots"]: # 释放可选铭牌覆盖，普通关卡仍用原生鼠标让位。
			var control: Control = (root["node"] as WeakRef).get_ref() as Control # 部分场景子树可能已先释放。
			if control is BossHpProgressBar:
				(control as BossHpProgressBar).set_stage_visibility(-1.0)
			elif is_instance_valid(control):
				control.modulate.a = float(root["source_alpha"])
