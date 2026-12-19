## 备战阵容的场景内动态标记。真实布阵已提交，动画只消费结果。
extends RefCounted
class_name RiftFormationPreview

## 本场宿主、构筑、出生配方与卡栏锚点提供者。
var _game: MainGameManager
var _build: RiftBuildState
var _program: RiftAffixProgram
var _panel: RiftBattleView
## 本房间共享静态美术，不复用完整卡牌或战斗植物。
var _art := preload("res://scripts/rift/battle/rift_formation_art.gd").new()
## 每个身份至多持有一枚可见标记与一个可中断动画。
var _markers: Dictionary[String,Node2D] = {}
var _motions: Dictionary[String,Tween] = {}

## [param game] 战场，[param build] 本场账本，[param program] 出生配方，[param panel] 卡栏。
func _init(game: MainGameManager, build: RiftBuildState, program: RiftAffixProgram, panel: RiftBattleView=null) -> void:
	_game = game
	_build = build
	_program = program
	_panel = panel

## 恢复已有阵容，并开始跟随备战装配事务。
func refresh() -> bool:
	clear()
	if not _art.begin_warm(_game,_build,_program.auto_lily):
		return false
	# 统一首屏遮幕仍持有输入锁；每个真实帧仅装配有界静态模板批次。
	var status: int=0
	while status==0:
		await _game.get_tree().process_frame
		if not is_instance_valid(_game) or not _game.is_inside_tree() or _game.is_queued_for_deletion():
			clear()
			return false
		status=_art.step()
	if status<0:
		return false
	_build.equipment_changed.connect(_on_equipment_changed)
	for uid: String in _build.formation(): # 只恢复已在棋盘上部署的独立基座。
		update(uid, false)
	return true

## [param uid]、[param animate] 和 [param origin] 描述本次呈现；几何由消费回执时的实际阵容取得。
func update(uid: String, animate: bool=true, origin: Vector2=Vector2.INF) -> void:
	_stop(uid)
	var old: Node2D = _markers.get(uid) # 可从上一个进行中的动画位置接续。
	var from: Vector2 = old.get_global_transform_with_canvas().origin if is_instance_valid(old) else origin
	var cell: PlantCell = _game.board.cell_by_id(_build.cell_for(uid)) # 只读真实落点。
	if cell == null:
		if animate and is_instance_valid(old):
			_return_card(uid, old, from)
		else:
			_discard(uid)
		return
	_discard(uid)
	var plan: RiftCombatPlacement = RiftCombatPlacement.quote(_program, uid, cell) # 只重取最新阵容的原生几何。
	if plan == null:
		return
	var marker: Node2D = _board_art(int(plan._core.species)) # 静态本体，无真实植物或碰撞。
	if marker == null:
		return
	cell.add_child(marker)
	_markers[uid] = marker
	var slot: CharacterRegistry.PlacePlantInCell = plan._core.slot # 地形和原生放置策略已解析的种植层。
	var foot: Vector2 = cell.get_new_plant_static_shadow_global_position(slot) # 与原生手持虚影使用同一世界脚点。
	if plan._support != null:
		if slot in [CharacterRegistry.PlacePlantInCell.Norm, CharacterRegistry.PlacePlantInCell.Shell]:
			foot = cell.get_slot_anchor_global_position(slot) - plan.support_offset()
	marker.global_position = foot
	var target: Vector2 = marker.position # 目标在当前格局部空间中，随棋盘移动或相机缩放。
	if plan._support != null:
		var lily: Node2D = _board_art(int(plan._support.species)) # 睡莲有自己的落脚槽，独立于被承托的上层植物。
		if lily != null:
			marker.add_child(lily)
			lily.show_behind_parent = true
			lily.global_position = cell.get_new_plant_static_shadow_global_position(plan._support.slot)
	marker.modulate.a = 0.78
	_sync_ammo_warning(uid)
	if not animate:
		return
	var scale_at_rest: Vector2 = marker.scale # 保留原生静态资源大小。
	marker.position = cell.get_global_transform_with_canvas().affine_inverse() * from if from.is_finite() else target - Vector2(0, 18)
	marker.scale *= 0.85
	var motion: Tween = marker.create_tween().set_ignore_time_scale(true).set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_motions[uid] = motion
	motion.tween_property(marker, "position", target, 0.20)
	motion.tween_property(marker, "scale", scale_at_rest, 0.20)
	motion.finished.connect(_landed.bind(uid), CONNECT_ONE_SHOT)

## [param affected] 是装配成功后槽位实际变化的基座，包含弹药转出方。
func _on_equipment_changed(affected: Array[String]) -> void:
	for uid: String in affected: # 只复核本次装配触及的预览。
		_sync_ammo_warning(uid)

## 同步 [param uid] 的缺弹徽标。预览撤离棋盘时移除徽标。
func _sync_ammo_warning(uid: String) -> void:
	var marker: Node2D = _markers.get(uid) # 卡栏内未部署的基座没有本体预览。
	if not is_instance_valid(marker):
		return
	var show_warning: bool = marker.get_parent() is PlantCell and _build.needs_ammo(uid) # 只有棋盘上的预览才查询装配。
	var badge: Control = marker.get_node_or_null(EmptyAmmoBadge.NODE_NAME) as Control # 同一株最多一枚。
	if show_warning and badge == null:
		badge = EmptyAmmoBadge.new()
		badge.name = EmptyAmmoBadge.NODE_NAME
		marker.add_child(badge)
	elif not show_warning and badge != null:
		marker.remove_child(badge)
		badge.queue_free()

## [param species] 提取与原生出战虚影相同的美术子树，移除卡面排版的位移及缩放。
func _board_art(species: int) -> Node2D:
	return _art.copy(species)

## [param uid] 的 [param marker] 从 [param from] 视口脚点飞回卡栏；脱离棋盘裁切。
func _return_card(uid: String, marker: Node2D, from: Vector2) -> void:
	var pose: Transform2D = marker.get_global_transform_with_canvas() # 保留相机缩放及棋盘变换。
	marker.reparent(_game.canvas_layer_ui, false)
	_sync_ammo_warning(uid)
	marker.transform = marker.get_canvas_transform().affine_inverse() * pose
	marker.z_index = 150
	var motion: Tween = marker.create_tween().set_ignore_time_scale(true).set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_motions[uid] = motion
	motion.tween_method(_return_step.bind(uid, marker, from), 0.0, 1.0, 0.24)
	motion.tween_property(marker, "scale", marker.scale * 0.38, 0.24)
	motion.tween_property(marker, "modulate:a", 0.15, 0.24)
	motion.finished.connect(_returned.bind(uid), CONNECT_ONE_SHOT)

## [param ratio] 插值进度，[param uid] 身份，[param marker] 纯视觉体，[param from] 起点。
func _return_step(ratio: float, uid: String, marker: Node2D, from: Vector2) -> void:
	var anchor: Vector2 = _anchor(uid) # 卡栏补位过程中重新读实际卡牌中心。
	if not anchor.is_finite():
		anchor = from - Vector2(0, 36)
	var point: Vector2 = from.lerp(anchor, ratio) - Vector2(0, sin(PI * ratio) * 22.0)
	marker.position = marker.get_canvas_transform().affine_inverse() * point

## [param uid] 当前卡栏视口锚点。
func _anchor(uid: String) -> Vector2:
	return _panel.card_anchor(uid) if is_instance_valid(_panel) else Vector2.INF

## [param uid] 到达落点后解除动画引用。
func _landed(uid: String) -> void:
	_motions.erase(uid)

## [param uid] 已到卡栏，删除临时飞行体。
func _returned(uid: String) -> void:
	_landed(uid)
	_discard(uid)

## [param uid] 中断尚未完成的动画；调用者决定保留或替换标记。
func _stop(uid: String) -> void:
	var motion: Tween = _motions.get(uid)
	if motion != null:
		motion.kill()
	_motions.erase(uid)

## [param uid] 仅释放本面创建的节点。
func _discard(uid: String) -> void:
	var marker: Node2D = _markers.get(uid)
	if is_instance_valid(marker):
		marker.hide()
		marker.queue_free()
	_markers.erase(uid)

## 开战、恢复或退出同步结束装配订阅，并移除预览和缺弹徽标。
func clear() -> void:
	if _build.equipment_changed.is_connected(_on_equipment_changed):
		_build.equipment_changed.disconnect(_on_equipment_changed)
	for uid: String in _markers.keys(): # 包含仍在撤回途中的预览。
		_stop(uid)
		_discard(uid)
	_art.clear()

## 植物脚点下方的无字缺弹徽标，鼠标可直接穿过。
class EmptyAmmoBadge extends Control:
	## 预览内的固定节点名，装配刷新时复用查询。
	const NODE_NAME: String = "EmptyAmmoBadge"
	## 切角底牌的棋盘像素尺寸，指针从上缘伸出。
	const EXTENT := Vector2(24, 20)
	## 深色底牌在浅色棋盘上压住弹槽轮廓的背景。
	const FILL := Color("211a14")
	## 沿用备战界面的暖铜色勾出底牌和指针。
	const RIM := Color("d5a970")
	## 空弹槽的亮色轮廓。
	const INK := Color("ffebca")
	## 缺弹斜杠的琥珀色。
	const SLASH_INK := Color("ffc478")

	## 徽标从脚点淡入并放大到正常尺寸。
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 12 # 在本格精灵之上，仍随攻防行绘制。
		size = EXTENT
		pivot_offset = Vector2(EXTENT.x * 0.5, -4.0) # 淡入放大时保持指针尖端对准脚点。
		position = -pivot_offset
		scale = Vector2.ONE * 0.86
		modulate.a = 0.38
		var reveal: Tween = create_tween().set_ignore_time_scale(true).set_parallel(true) # 只在徽标出现时触发。
		reveal.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		reveal.tween_property(self, "scale", Vector2.ONE, 0.20)
		reveal.tween_property(self, "modulate:a", 1.0, 0.18)

	## 在底牌上画空弹槽和斜杠，按预览脚点定位。
	func _draw() -> void:
		RiftBattleSkin.plate(self, Rect2(Vector2.ZERO, EXTENT), 4.0, FILL, RIM)
		var socket: Vector2 = EXTENT * 0.5 # 将弹槽居中，让轮廓和斜杠各有留白。
		var pointer := PackedVector2Array([Vector2(socket.x - 3.5, 0.75), pivot_offset, Vector2(socket.x + 3.5, 0.75)]) # 覆盖铜边中段，指向本体。
		draw_colored_polygon(pointer, FILL)
		draw_polyline(pointer, RIM, 1.0, true)
		draw_circle(socket, 6.0, INK, false, 1.8, true)
		var slash := Vector2(5.0, -5.0) # 对角越过圆环，缩小时仍能看出是缺弹状态。
		draw_line(socket - slash, socket + slash, FILL, 3.8, true)
		draw_line(socket - slash, socket + slash, SLASH_INK, 1.9, true)
