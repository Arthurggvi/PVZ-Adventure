## 隔离战场末旗结算。默认验收单粒与鼠标，--touch 验收多种轮换及原生触屏。
## --instant 在首次渲染时领取，--linger 等提示自行消失后再领取。
extends "res://tests/adventure/test_drop_real_continuation_audit.gd"

## 玩家反馈的普通阳光菇。
const MUSHROOM := CharacterRegistry.PlantType.P010SunShroom
## 使用引擎触屏转鼠标的正式路径，不直接派发按钮的 pressed 信号。
var _touch := false
## 从掉落层取得的真实种袋，用于验证入库后已释放。
var _drop: Node2D

## 只固定末旗前已掉落的种子，继续走实际的战斗、家园写盘与续战结算。
func _geometry_and_death() -> void:
	_touch = "--touch" in OS.get_cmdline_user_args()
	_check(Global.adventure_inventory.add_item(str(AdventureSession.active_stage.nightmare_key_id), 1), "offer enabled")
	_check(AdventureSession.show_boss_seed_reward(_game) == null, "no receipt for empty stock")
	AdventureSession._phase_boss_seeds[HomePlantingRules.seed_key(MUSHROOM, 1)] = 1
	if _touch:
		AdventureSession._phase_boss_seeds[HomePlantingRules.seed_key(HomePlantingRules.MARIGOLD, 5)] = 3
	var origin := _game.board.cell_at(Vector2i(1, 7)).get_spawn_global_position() # 真实掉落层，保留地上的种荚。
	AdventureSession.show_boss_seed_drop(_parent, origin, Vector2i(MUSHROOM, 1))
	_drop = get_tree().get_first_node_in_group(&"boss_seed_drop_visual") as Node2D
	_check(is_instance_valid(_drop) and get_tree().get_node_count_in_group(&"boss_seed_drop_visual") == 1, "one world seed before victory")
	await get_tree().create_timer(1.35, false).timeout
	await _capture("drop")

## 使用父用例的末旗与墓碑清场。检查续战、领奖和离场三处的界面所有权。
func _grave_waves() -> void:
	if not await _native_final():
		return
	var flow := _game.adventure_continuation # 本局正式续战调度器。
	if not _check(await _wait_for(func(): return is_instance_valid(flow.dialog)), "continuation with saved seeds"):
		return
	await get_tree().create_timer(.55, true, false, true).timeout
	_check(not is_instance_valid(_drop) and get_tree().get_node_count_in_group(&"boss_seed_drop_visual") == 0, "no duplicate seed on battlefield")
	if not _check(is_instance_valid(flow._seed_reward), "checkpoint receipt present"):
		return
	_check_compact(flow._seed_reward)
	_check(flow._seed_reward.z_index > flow.dialog.z_index and not _rect(flow.dialog._canvas).intersects(_rect(flow._seed_reward)), "receipt visible outside continuation prompt")
	var saved: Dictionary = HomeRepository.current_profile().view().seeds # 记录第一次存盘的结果，预览不能再次发奖。
	_check(saved.get(HomePlantingRules.seed_key(MUSHROOM, 1)) == 1, "sun-shroom seed banked once")
	await _capture("offer")
	flow.dialog.dismiss()
	var layer := _game.trophy_layer if is_instance_valid(_game.trophy_layer) else _game.canvas_layer_temp # 奖杯可能在独立的常亮层。
	if not _check(await _wait_for(func(): return layer.get_node_or_null("Trophy") is Trophy), "native trophy created"):
		return
	var trophy := layer.get_node("Trophy") as Trophy # 正式场景的奖杯实例。
	if "--instant" in OS.get_cmdline_user_args():
		_check(is_instance_valid(trophy._seed_reward), "receipt created on first frame")
		await _collect(trophy, saved)
		return
	await get_tree().create_timer(1.18, false).timeout # 按战斗时间等待原生抛物结束。
	var button := trophy.trophy_button # 具有实际图案点击遮罩的按钮。
	var at := Vector2(get_viewport().get_visible_rect().end.x - 107., 129.) # 旧版种子表格的第一行。
	trophy.global_position += trophy.get_canvas_transform().affine_inverse().basis_xform(at - _rect(button).get_center())
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_rect(button).get_center().distance_to(at) <= 2., "trophy inside old receipt footprint")
	var receipt := trophy._seed_reward # 领奖预览来自整局累计，不能和续战层叠加。
	if not _check(is_instance_valid(receipt), "victory receipt present"):
		return
	_check_compact(receipt)
	_check(not _rect(receipt).intersects(_rect(button).grow(16.)), "receipt clears trophy hit area")
	_check(_game.canvas_layer_ui.find_children("BossSeedReceipt*", "Control", false, false).size() == 1, "one receipt after offer closes")
	await _capture("trophy")
	if _touch:
		if not _check(await _wait_for(func(): return is_instance_valid(trophy._seed_reward) and _text(trophy._seed_reward).contains(HomeDisplayText.quality_name(5)), 450), "next quality displayed within same ribbon"):
			return
		_check(_text(receipt).contains("×3"), "second seed count")
		await get_tree().create_timer(.30, true, false, true).timeout
		await _capture("next")
	if "--linger" in OS.get_cmdline_user_args():
		_check(await _wait_for(func(): return not is_instance_valid(trophy._seed_reward), 600), "receipt fades without input")
		_check(not button.disabled, "trophy remains available")
	await _collect(trophy, saved)

## 通过 [param trophy] 的原始输入路径领奖，并与首次提交的 [param saved] 库存比较。
func _collect(trophy: Trophy, saved: Dictionary) -> void:
	var button := trophy.trophy_button # 热区中心由正式按钮及相机投影计算。
	var receipt := trophy._seed_reward # 等待足够久时，点击前预览可能已经释放。
	_click(_rect(button).get_center())
	await get_tree().process_frame
	if not _check(button.disabled, "actual trophy tap" if _touch else "actual trophy click"):
		return
	await get_tree().create_timer(.35, true, false, true).timeout
	_check(not is_instance_valid(receipt), "no preview during whiteout")
	_check(await _wait_for(func(): return not is_instance_valid(_game), 2400), "whiteout returns to map")
	_check(HomeRepository.current_profile().view().seeds == saved, "preview and trophy never grant twice")

## [param receipt] 必须足够紧凑、可读，含插画在内的全部子树不接管输入。
func _check_compact(receipt: Control) -> void:
	if not _check(is_instance_valid(receipt) and receipt.is_visible_in_tree(), "visible seed receipt"):
		return
	var area := _rect(receipt) # 使用视口实际覆盖范围，避免只检查名义最小尺寸。
	_check(area.size.x <= 280 and area.size.y <= 60 and get_viewport().get_visible_rect().encloses(area), "single compact ribbon")
	_check(receipt.mouse_behavior_recursive == Control.MOUSE_BEHAVIOR_DISABLED, "art subtree is click-through")
	var content := _text(receipt) # 区分种荚名称、品质和相同库存的数量。
	_check(content.contains("阳光菇") and content.contains("普通") and content.contains("×1"), "name quality and count visible")

## 返回 [param node] 及其子标签的可见文字。
func _text(node: Node) -> String:
	var value := "" # 只记录当前展示中的条目。
	for label: Label in node.find_children("*", "Label", true, false): # 忽略已隐藏的上一项。
		if label.is_visible_in_tree():
			value += label.text
	return value

## 返回 [param control] 映射到视口的真实范围，支持分属不同 CanvasLayer 的控件。
func _rect(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

## 在视口坐标 [param at] 完整按下再释放，交给引擎判定命中和传播。
func _click(at: Vector2) -> void:
	var prior := Input.emulate_mouse_from_touch # 触屏验收结束后恢复玩家输入预设。
	Input.emulate_mouse_from_touch = _touch
	for pressed: bool in [true, false]: # 同一触点不能因面板重排被吞掉。
		var event: InputEvent = InputEventScreenTouch.new() if _touch else InputEventMouseButton.new() # 走原生输入队列。
		event.position = get_viewport().get_final_transform() * at
		event.pressed = pressed
		if event is InputEventMouseButton:
			event.global_position = event.position
			event.button_index = MOUSE_BUTTON_LEFT
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	Input.emulate_mouse_from_touch = prior

## 仅在图形验收显式指定 --seed-frame=阶段,路径 时保存 [param stage] 的一帧。
func _capture(stage: String) -> void:
	for arg: String in OS.get_cmdline_user_args(): # 只为所选阶段生成图片。
		var prefix := "--seed-frame=%s," % stage # 省去未要求的逐帧导出。
		if arg.begins_with(prefix) and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			_check(get_viewport().get_texture().get_image().save_png(arg.trim_prefix(prefix)) == OK, "seed frame " + stage)
