## 手套专属事件入口。用本次事件的位置判断棋盘和界面，不依赖上一帧的鼠标悬停。
extends RefCounted

const TOUCH_DRAG_DISTANCE: float=12.0
const MOUSE_DRAG_DISTANCE: float=6.0
var _hand: HandManager
var _raw_index: int=-1
## 最近真实触点，供移动甲板和折射时重新命中，不使用系统鼠标位置。
var _last_physical: Vector2=Vector2.INF

func _init(hand: HandManager) -> void:
	_hand=hand

## 原生触控在引擎未启用鼠标模拟时才接管；默认模拟鼠标流不会重复提交。
func route(event: InputEvent) -> bool:
	var glove=_hand.hm_item.glove
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
		_hand.cancel_glove()
		SoundManager.play_other_SFX(&"tap2")
		return true
	if event is InputEventMouseButton and event.button_index!=MOUSE_BUTTON_LEFT: return false
	var raw: bool=event is InputEventScreenTouch or event is InputEventScreenDrag
	if raw and Input.emulate_mouse_from_touch: return false
	if not raw and not (event is InputEventMouseButton or event is InputEventMouseMotion): return false
	var mobile: bool=raw or event.device==InputEvent.DEVICE_ID_EMULATION or OS.has_feature("mobile")
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		if event.canceled:
			if not raw or _raw_index==event.index:
				var owned: bool=glove.has_press()
				glove.cancel_press()
				clear()
				return owned
			return false
	if not can_interact():
		var owned: bool=glove.has_press()
		glove.cancel_press()
		clear()
		return owned
	# 空闲鼠标移动不进行第二次棋盘拾取。
	if (event is InputEventMouseMotion or event is InputEventScreenDrag) and not glove.has_press(): return false
	var physical: Vector2=event.get_meta(BattleEnvironmentLens.PHYSICAL_POINTER_POSITION,event.position)
	var logical: Vector2=event.position if event.has_meta(BattleEnvironmentLens.PHYSICAL_POINTER_POSITION) else BattleEnvironmentLens.map_pointer(_hand.get_viewport(),physical)
	var blocked: bool=_blocked_at(logical)
	var cell: PlantCell=null if blocked else _hand.main_game.board.pick_cell(_hand.main_game.get_canvas_transform().affine_inverse()*logical)
	if raw:
		if event is InputEventScreenTouch and event.pressed:
			if _raw_index>=0:
				# 第二触点不接管第一指；角色技能路由可另行取消。
				return false
			if cell==null: return false
			_raw_index=event.index
		elif event.index!=_raw_index:
			return false
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		if not glove.has_press(): return false
		if not raw and not (event.button_mask&MOUSE_BUTTON_MASK_LEFT): return false
		_last_physical=physical
		glove.motion(cell,physical,not blocked)
		return mobile
	if event.pressed:
		if cell==null: return false
		glove.set_touch_mode(mobile)
		# 阈值采用逻辑像素，并根据当前真实格距缩放，适配小屏及不同棋盘。
		var size: Vector2=cell.get_global_transform_with_canvas().basis_xform(cell.size).abs()
		var threshold: float=clampf(minf(size.x,size.y)*.19,7.0,TOUCH_DRAG_DISTANCE) if mobile else MOUSE_DRAG_DISTANCE
		_last_physical=physical
		glove.press(cell,physical,threshold,logical)
		return true
	if not glove.has_press():
		clear()
		return false
	clear()
	if blocked:
		glove.cancel_press()
		return true
	if glove.release(cell,physical):
		_hand.cancel_glove()
	return true

## 手指不动时也按当前棋盘变换重新拾取；轻触仍由 Gesture 锁定原格。
func refresh_aim() -> void:
	var glove=_hand.hm_item.glove
	if not glove.has_press() or not _last_physical.is_finite(): return
	if not can_interact():
		glove.cancel_press()
		clear()
		return
	var logical: Vector2=BattleEnvironmentLens.map_pointer(_hand.get_viewport(),_last_physical)
	var blocked: bool=_blocked_at(logical)
	var game: MainGameManager=_hand.main_game
	var cell: PlantCell=null if blocked else game.board.pick_cell(game.get_canvas_transform().affine_inverse()*logical)
	glove.motion(cell,_last_physical,not blocked,false)

func clear() -> void:
	_raw_index=-1
	_last_physical=Vector2.INF

## 弹窗、过渡、暂停和结算没有可提交的搬移操作。
func can_interact() -> bool:
	var game: MainGameManager=_hand.main_game
	if not _hand.has_active_board_action() or not is_instance_valid(game) or PVZCheat.is_open():
		return false
	for key: String in ["%Dialog","%BattlePauseMenu"]:
		var panel:=game.get_node_or_null(key) as Control
		if is_instance_valid(panel) and panel.is_visible_in_tree(): return false
	var transition: Node=game.get_node_or_null("SceneTransition")
	return (transition==null or not transition.busy) and game.battle_glove_button.is_visible_in_tree() and not game.battle_glove_button.disabled

## 真实控件几何排除 HUD，即使屏幕尚未产生新的 hover 也不会点击穿透。
func _blocked_at(point: Vector2) -> bool:
	var game: MainGameManager=_hand.main_game
	if _contains(game.card_slot_root.get_node_or_null("BattleBar") as Control,point): return true
	for key: String in ["%MainGameMenuButton","%BattleSpeedButton"]:
		if _contains(game.get_node_or_null(key) as Control,point): return true
	if _contains(game.battle_profile_hud as Control,point): return true
	if is_instance_valid(game._android_skill_column):
		for child: Node in game._android_skill_column.get_children():
			if _contains(child as Control,point): return true
	var hovered: Control=_hand.get_viewport().gui_get_hovered_control()
	if _contains(hovered,point):
		var node: Node=hovered
		while node!=null and node!=game:
			if node is PlantCell or node.is_in_group(&"touch_collectibles"): return false
			node=node.get_parent()
		return true
	return false

static func _contains(control: Control,point: Vector2) -> bool:
	return is_instance_valid(control) and control.is_visible_in_tree() and Rect2(Vector2.ZERO,control.size).has_point(control.get_global_transform_with_canvas().affine_inverse()*point)
