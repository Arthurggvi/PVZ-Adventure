## 普通战斗暂停的渲染预算；不参与游戏时间、暂停因素或存档状态。
## 生命周期归暂停菜单，撤销时恢复进入暂停前的帧率配置（含不限帧）。
extends Node

## 静止菜单的最大刷新率，不影响物理帧率。
const IDLE_FPS := 15
## 交互帧率不超过生产预算及进入前已有的有限上限。
const INTERACTIVE_FPS := 60
## 最后一次真实输入后的刷新宽限期（微秒）。
const GRACE_USEC := 850000

## 该预算只服务的菜单。
var _menu: Control
## 菜单所属当前战斗根。
var _battle: Node
## 本场监听窗口尺寸的视口，离树时显式断开。
var _viewport: Viewport
## 已接管帧率时为真；释放必须恢复原值。
var _leased := false
## 接管前的 Engine.max_fps，0 代表不限帧。
var _original_cap := 0
## 下次允许进入静置预算的单调时钟时间。
var _activity_deadline := 0

## [param menu] 和 [param battle] 为本局真实菜单及战斗根节点，禁止跨场持有预算。
func configure(menu: Control, battle: Node) -> void:
	_menu = menu
	_battle = battle
	process_mode = Node.PROCESS_MODE_ALWAYS

## 监听原暂停权威状态、菜单可见性和窗口调整。
func _ready() -> void:
	TreePauseManager.pause_factors_changed.connect(_sync)
	_menu.visibility_changed.connect(_sync)
	_viewport = get_viewport()
	_viewport.size_changed.connect(_wake)
	_sync()

## 只有普通菜单独占暂停时才允许降低渲染帧率；复合暂停和演出沿用原设置。
func _eligible() -> bool:
	return is_inside_tree() and is_instance_valid(_battle) and not _battle.is_queued_for_deletion() \
		and get_tree().current_scene == _battle and is_instance_valid(_menu) \
		and _menu.is_visible_in_tree() and TreePauseManager.is_menu_pause_only()

## 状态改变时申请或释放本场独占帧率预算。
func _sync() -> void:
	if not is_inside_tree():
		_release()
		return # 旧场景已离树，不能再查询 SceneTree。
	if not _eligible():
		_release()
		set_process(false)
		set_process_input(false)
		return
	if not _leased:
		_original_cap = Engine.max_fps
		_leased = true
		_activity_deadline = Time.get_ticks_usec() + GRACE_USEC
	set_process(true)
	set_process_input(true)
	_apply_cap()

## 输入、分辨率调整以及按钮缓动均获得一段真实时间的流畅刷新窗口。
func _wake() -> void:
	if not _leased or not _eligible():
		return
	_activity_deadline = Time.get_ticks_usec() + GRACE_USEC
	_apply_cap()

## [param event] 是仍由原界面处理的输入；只更新刷新预算，不消费事件。
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.relative.length_squared() <= 0.0001:
		return # 忽略静止鼠标的重复事件。
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag \
		or event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_wake()

## [param _delta] 不用于计时，避免战斗倍速影响真实宽限期。
func _process(_delta: float) -> void:
	if not _eligible():
		_sync()
		return
	_apply_cap()

## 按交互及场景过渡状态计算目标，只在值变化时写入引擎。
func _apply_cap() -> void:
	var transition: Node = _battle.get_node_or_null("SceneTransition") # 正式统一切场器。
	# 切场遮幕、线程装配、按钮拖动期间不可限为静置预算。
	var interactive: bool = Time.get_ticks_usec() < _activity_deadline \
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
		or (is_instance_valid(transition) and bool(transition.get("busy")))
	var normal: int = mini(_original_cap, INTERACTIVE_FPS) if _original_cap > 0 else INTERACTIVE_FPS # 不抬高玩家原有有限上限。
	var target: int = normal if interactive else mini(normal, IDLE_FPS) # 普通暂停仅降低当前渲染预算。
	if Engine.max_fps != target:
		Engine.max_fps = target

## 重复撤销安全；恢复进入前的原始值而非固定60。
func _release() -> void:
	if not _leased:
		return
	Engine.max_fps = _original_cap
	_leased = false
	_activity_deadline = 0

## 战场销毁、重开或退出都走同一撤销路径。
func _exit_tree() -> void:
	_release()
	# SceneTransition 在来源场景移出树之后才提交新的暂停因素。
	# 不等 queue_free 真正完成，必须立即撤销旧监听。
	if is_instance_valid(TreePauseManager) and TreePauseManager.pause_factors_changed.is_connected(_sync):
		TreePauseManager.pause_factors_changed.disconnect(_sync)
	if is_instance_valid(_menu) and _menu.visibility_changed.is_connected(_sync):
		_menu.visibility_changed.disconnect(_sync)
	if is_instance_valid(_viewport) and _viewport.size_changed.is_connected(_wake):
		_viewport.size_changed.disconnect(_wake)
	_viewport = null
