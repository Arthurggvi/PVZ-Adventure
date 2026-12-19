## 选株、瞄准和移动事务。手套不复制实体，不改变种植规则、原位战斗或冷却。
extends RefCounted

## 记录单次按压，直到松开或取消才交还输入。
const Gesture=preload("res://scripts/manager/hand_manager/hm_glove_gesture.gd")
## 管理原格、落点和跟手图像。
const Preview=preload("res://scripts/manager/hand_manager/hm_glove_preview.gd")
## 仅成功搬移后开始的冷却秒数。
const COOLDOWN_SECONDS: float=5.0
## 与铲子共用高亮的道具管理器。
var _host: Node
## 工具栏的手套按钮。
var _button: Button
## 显示剩余冷却比例的遮罩。
var _mask: ProgressBar
## 当前手套的可复用预览。
var _preview: RefCounted
## 当前按压的拾取和拖动状态。
var _gesture: RefCounted=Gesture.new()
## 只跟踪原株身份。原株释放后仍能区分选株失效与从未选株，以便撤销预览。
var _selected_ref: WeakRef
## 当前选中的原株，释放后返回空，不会改选原格的新植物。
var selected: Plant000Base:
	get:
		return _selected_ref.get_ref() as Plant000Base if _selected_ref != null else null
## 触屏采用点选和拖放，桌面同时显示悬停候选。
var touch_mode: bool=false
## 当前瞄准的地格，未瞄准或被界面遮挡时为空。
var _target: PlantCell
## 选株时原格可切换的层数，用于触屏提示。
var _choice_count: int=0
## 手套是否在手持状态。
var _active: bool=false

## 由 [param host] 管理高亮，[param button] 和 [param mask] 显示工具状态。
## [param cursor]、[param layer] 和 [param target] 分别提供光标、预览层和落点轮廓。
func _init(host: Node,button: Button,mask: ProgressBar,cursor: Sprite2D,layer: Node2D,target: Polygon2D) -> void:
	_host=host
	_button=button
	_mask=mask
	_preview=Preview.new(cursor,layer,button,target)

## 选中手套按钮，根据 [param touch] 启用触屏或桌面交互。
func activate(touch: bool) -> void:
	_active=true
	_button.set_pressed_no_signal(true)
	set_touch_mode(touch)

## [param touch] 表示当前输入来自触屏；切换时只恢复仍可移动的原株高亮。
func set_touch_mode(touch: bool) -> void:
	touch_mode=touch
	_preview.activate(touch)
	_host._set_highlight(_resolve_selection())

## 按触屏切换顺序返回 [param cell] 的可搬移植株，主体优先，伴生排在普通层之后。
func choices(cell: PlantCell) -> Array[Plant000Base]:
	var result: Array[Plant000Base]=[] # 按实例去重的候选列表。
	if not is_instance_valid(cell): return result
	# 按选株优先级读取各占用层，先排除空位和已释放的占用引用。
	for slot: CharacterRegistry.PlacePlantInCell in [CharacterRegistry.PlacePlantInCell.Norm,CharacterRegistry.PlacePlantInCell.Shell,CharacterRegistry.PlacePlantInCell.Float,CharacterRegistry.PlacePlantInCell.Down]:
		var occupant: Variant=cell.plant_in_cell.get(slot) # 格内登记可能晚于实体失效。
		if not is_instance_valid(occupant): continue
		var plant := occupant as Plant000Base # 通过实例检查后再交给强类型接口。
		if _can_lift(plant) and not result.has(plant): result.append(plant)
	for plant: Plant000Base in cell.living_plants(): # 补充不占普通层的伴生植物。
		if not result.has(plant) and _can_lift(plant): result.append(plant)
	return result

## 由 [param plant] 的实际占格判断是否可搬移，空引用不可选。
func _can_lift(plant: Plant000Base) -> bool:
	return is_instance_valid(plant) and is_instance_valid(plant.plant_cell) and plant.plant_cell.can_lift_plant(plant)

## 返回仍可搬移的原株。失效时一次性撤销选株和预览，当前按压仍由手套消费到松开。
func _resolve_selection() -> Plant000Base:
	if _selected_ref == null:
		return null
	var plant := selected # 弱引用在原株释放后解析为空，死亡或待删除则由占格规则拒绝。
	if _can_lift(plant):
		return plant
	_set_selected(null)
	return null

## 返回 [param cell] 内 [param logical] 指向的可搬移植株；无事件坐标时沿用鼠标位置。
func _desktop_candidate(cell: PlantCell,logical: Vector2=Vector2.INF) -> Plant000Base:
	if not is_instance_valid(cell): return null
	var pointed: Plant000Base # 指针高度优先命中的植株。
	if logical.is_finite():
		var local: Vector2=cell.button.get_global_transform_with_canvas().affine_inverse()*logical # 格内像素坐标。
		# 将格内高度三等分，优先选择浮空、主体或保护壳。
		var slot: CharacterRegistry.PlacePlantInCell=CharacterRegistry.PlacePlantInCell.Float if local.y<cell.button.size.y/3.0 else (CharacterRegistry.PlacePlantInCell.Norm if local.y<cell.button.size.y*2.0/3.0 else CharacterRegistry.PlacePlantInCell.Shell)
		pointed=cell.return_plant_null_res(slot)
	else:
		pointed=cell.return_plant_be_shovel_look()
	if _can_lift(pointed): return pointed
	var options: Array[Plant000Base]=choices(cell) # 指向层不可搬移时的备选。
	return options[0] if not options.is_empty() else null

## 切换到 [param plant] 并同步高亮和静态预览；传空时撤销原株及落点。
func _set_selected(plant: Plant000Base) -> void:
	_selected_ref=weakref(plant) if plant != null else null
	_target=null
	_choice_count=choices(plant.plant_cell).size() if is_instance_valid(plant) else 0
	_host._set_highlight(plant)
	_preview.select(plant)

## 是否仍需接收本次按压的移动和松开事件。
func has_press() -> bool:
	return _gesture.active

## 在 [param cell] 选株或瞄准。[param physical] 是按下位置，[param threshold] 是拖动阈值，单位均为像素。
## [param logical] 用于桌面按格内高度选层，省略时读取鼠标位置。
func press(cell: PlantCell,physical: Vector2,threshold: float,logical: Vector2=Vector2.INF) -> void:
	if not _active or _gesture.active: return
	var picked: bool=false # 仅本次新选株时，轻触松开不提交搬移。
	if _resolve_selection()==null:
		if touch_mode:
			var options: Array[Plant000Base]=choices(cell) # 触屏首次选取优先级最高的层。
			_set_selected(options[0] if not options.is_empty() else null)
		else:
			_set_selected(_desktop_candidate(cell,logical))
		picked=is_instance_valid(selected)
		SoundManager.play_other_SFX(&"seedlift" if picked else &"buzzer")
	_gesture.begin(cell,physical,touch_mode,picked,threshold)
	_target=cell
	_update_view()

## 以 [param physical] 的像素位置和命中的 [param cell] 更新手势。
## [param visible_target] 控制是否显示落点，[param immediate] 为假时随本帧统一刷新。
func motion(cell: PlantCell,physical: Vector2,visible_target: bool=true,immediate: bool=true) -> void:
	if not _gesture.active: return
	var candidate: PlantCell=_gesture.aim(cell,physical) # 未达到拖动阈值时触屏仍锁定按下格。
	_target=candidate if visible_target else null
	if immediate: _update_view()

## canceled 的第一次选株回滚，原先已经选择的植株保留；不会提交旧按压。
func cancel_press() -> void:
	if _gesture.active and _gesture.picked and touch_mode: _set_selected(null)
	_gesture.clear()
	_target=null
	if _active: _update_view()

## 在 [param physical] 像素位置松开，以 [param cell] 和手势确定落点。仅成功移动原株时启动冷却并返回真。
func release(cell: PlantCell,physical: Vector2) -> bool:
	if not _gesture.active: return false
	var destination: PlantCell=_gesture.aim(cell,physical) # 应用轻触阈值后的落点。
	var picked: bool=_gesture.picked # 本次是否刚选中原株。
	var dragged: bool=_gesture.dragged # 拖回原格时不触发换层。
	_gesture.clear()
	_target=null
	var plant := _resolve_selection() # 本次提交只使用松开时重新确认的原实例。
	if plant==null or not is_instance_valid(destination) or (picked and not dragged):
		_update_view()
		return false
	if plant.battle_placement_cells.has(destination):
		if not picked and not dragged:
			if touch_mode:
				var options: Array[Plant000Base]=choices(destination) # 原格仍可切换的各层。
				if options.size()>1:
					_set_selected(options[posmod(options.find(plant)+1,options.size())])
					SoundManager.play_other_SFX(&"seedlift")
				else:
					_set_selected(null)
					SoundManager.play_other_SFX(&"tap2")
			else:
				_set_selected(null)
				SoundManager.play_other_SFX(&"tap2")
		_update_view()
		return false
	if not plant.plant_cell.relocate_plant(plant,destination):
		SoundManager.play_other_SFX(&"buzzer")
		_target=destination
		_update_view()
		return false
	_start_cooldown()
	SoundManager.play_other_SFX(&"plant2")
	return true

## 每帧刷新选株和落点；桌面无选株时仅高亮 [param hover] 中的可搬移候选。
func process(hover: PlantCell) -> void:
	if not _active: return
	if not touch_mode and not _gesture.active: _target=hover
	_update_view()
	if not touch_mode and _selected_ref==null:
		_host._set_highlight(_desktop_candidate(hover))

## 输入事件可能先于下一帧到达，先核实原株，再读取与它同步的落点和层数。
func _update_view() -> void:
	var plant := _resolve_selection() # 失效时本次就刷新为空手提示。
	_preview.update(plant,_target,touch_mode,_gesture.active,_choice_count)

## 禁用按钮并开始按战斗时间递减的冷却遮罩。
func _start_cooldown() -> void:
	_button.disabled=true
	_mask.value=1.0
	_mask.show()
	var cooldown: Tween=_mask.create_tween() # 随遮罩节点释放的冷却动画。
	cooldown.tween_property(_mask,"value",0.0,COOLDOWN_SECONDS)
	cooldown.tween_callback(_finish_cooldown)

## 冷却结束后恢复工具栏交互。
func _finish_cooldown() -> void:
	_mask.hide()
	_button.disabled=false

## 收回手套并丢弃选株和按压，不中断已经开始的冷却。
func clear() -> void:
	_active=false
	_gesture.clear()
	_target=null
	_selected_ref=null
	_choice_count=0
	_host._set_highlight(null)
	_preview.clear()
	_button.set_pressed_no_signal(false)
