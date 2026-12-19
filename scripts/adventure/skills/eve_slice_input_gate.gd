## 星图绘制和原战场共用坐标；关闭界面、持卡、工具、罐子和拾取物继续使用原输入。
extends RefCounted

## 原路由只在真正接管时取消已有按压。
const Router = preload("res://scripts/battle/input/battle_pointer_router.gd")

## 已从棋盘起笔后只检查战场和手持物，横跨格缝或异形地板不会折断刀路。
static func can_stroke(context: CharacterSkillContext) -> bool:
	return context.is_active() and ui_open(context) and not context.game.hand_manager.has_active_board_action()

## [param source_point] 是原画坐标，[param position] 是相应世界坐标。
## 棋盘缝隙和拾取物可以作为滑动起点，普通点按仍交给原逻辑。罐子和其他界面控件优先。
static func can_begin(context: CharacterSkillContext, viewport: Viewport, source_point: Vector2, position: Vector2) -> bool:
	if not can_stroke(context) or not BoardQueries.bounds(context.board.cells()).has_point(position):
		return false
	var cell: PlantCell = context.board.pick_cell(position) # 若位于缝隙，这里没有实体种植格。
	if is_instance_valid(cell) and is_instance_valid(cell.pot):
		return false
	var hovered: Control = viewport.gui_get_hovered_control() # 触摸与鼠标都尊重原生顶层控件。
	if is_instance_valid(hovered):
		var local_point: Vector2 = hovered.get_global_transform_with_canvas().affine_inverse() * source_point # 排除前次事件留下的悬停。
		if Rect2(Vector2.ZERO, hovered.size).has_point(local_point):
			var node: Node = hovered # 以渲染在鼠标下的整条控件链区分原棋盘和 HUD。
			while node != null and node != context.game:
				if node.is_in_group(&"touch_collectibles"):
					return true # 候选阶段不会拦截原拾取；确认实际碰撞后才接管。
				if node is PlantCell:
					return true
				node = node.get_parent()
			return false
	return true

## 弹窗、菜单和转场均不接受新的挥刀。
static func ui_open(context: CharacterSkillContext) -> bool:
	var game: MainGameManager = context.game # 从实际战场读取，不开第二套界面。
	var dialog: Control = game.get_node_or_null("%Dialog") as Control # 原关卡对话框。
	var pause: Control = game.get_node_or_null("%BattlePauseMenu") as Control # 允许少数状态不冻结场景树。
	var transition: Node = game.get_node_or_null("SceneTransition") # 当前场景原生切换锁。
	return not PVZCheat.is_open() and not (is_instance_valid(dialog) and dialog.is_visible_in_tree()) \
		and not (is_instance_valid(pause) and pause.is_visible_in_tree()) and not (transition != null and transition.busy)

## 将原画视口 [param point] 换算到实际受击框所用的世界坐标。
static func world(context: CharacterSkillContext, point: Vector2) -> Vector2:
	var host: Node2D = context.game.bombs # 与现有世界技能和实际受击框共用画布。
	return host.get_global_transform() * host.get_global_transform_with_canvas().affine_inverse() * point

## 接管这笔时撤销已传给原控件的 [param touches] 和 [param mouse] 按压。
## [param point] 是当前鼠标的物理视口坐标，撤销只发 canceled 释放，不合成点击。
static func cancel_original_press(viewport: Viewport, touches: Dictionary[int, Vector2],
		point: Vector2, mouse: bool, mouse_device: int, touch_device: int) -> void:
	for index: int in touches: # 一般只有一指，索引可来自非零触点。
		var touch := InputEventScreenTouch.new() # 使原生触摸控件清空捕获。
		touch.index = index
		touch.device = touch_device
		touch.position = touches[index]
		touch.canceled = true
		touch.set_meta(Router.CANCEL_KEY, true)
		viewport.push_input(touch, true)
	if not mouse:
		return
	var release := InputEventMouseButton.new() # 使负责手套、点击和旧式悬停的控件收到撤销。
	release.device = mouse_device
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = point
	release.global_position = point
	release.canceled = true
	release.set_meta(Router.CANCEL_KEY, true)
	viewport.push_input(release, true)
