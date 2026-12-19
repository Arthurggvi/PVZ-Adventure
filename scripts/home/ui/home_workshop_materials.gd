## 工作台的滚动选料区。只编辑本地清单，开工前允许随时换料。
extends VBoxContainer

## 只有玩家更改清单时才通知面板刷新数量和产物预览。
signal changed

## 生产种类、用量及可升级目标由同一规则表提供。
const Rules = preload("res://scripts/home/persistence/home_workshop.gd")
## 家园侧栏的按钮和文字样式。
const SideStyle = preload("res://scripts/home/ui/home_panel_skin.gd")
## 沿用真实背包的材料与强化物品图标。
const Art = preload("res://scripts/adventure/ui/inventory_item_art.gd")

## 当前清单，只有正数量，不引用背包原对象。
var inputs := {}
## 当前已选件数。实验台选中整组，机器按份调整。
var total := 0
## 本次库存最多可选数量，最多计至一批。用于标出还需收集多少材料。
var capacity := 0
## 持有量快照，库存不足仍在列表中给出说明。
var _stock := {}
## 每种材料的控件引用，调整时不重建列表，不打断滚动或键盘焦点。
var _rows := {}
## 实验台只允许整组单选，另外两种机器可混投。
var _merge := false
## 库存多的排在前面，自动补齐与显示使用同一顺序。
var _ids: Array = []

## 取背包物品 [param id] 的正式显示名。
static func item_name(id: String) -> String:
	return Global.localization.text("item.%s.name" % id, str(ItemRegistry.get_item_definition(id).get("name", id)))

## 创建物品 [param id] 的等比图标，逻辑像素边长为 [param edge]。
static func icon(id: String, edge: int) -> TextureRect:
	var image := TextureRect.new() # 忽略原图最小尺寸，整行仍可点按。
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2.ONE * edge
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var path := Art.icon_uri(id) # 缺图时仍能按真实身份和物品名选料。
	if not path.is_empty():
		image.texture = load(path) as Texture2D
	return image

## 为 [param asset] 展示 [param stock]，切换设备或提交成功时清空上次勾选。
func populate(asset: StringName, stock: Dictionary) -> void:
	for child: Node in get_children(): # 脱离布局后延迟释放，允许从旧按钮的信号内重建。
		remove_child(child)
		child.queue_free()
	inputs.clear()
	total = 0
	capacity = 0
	_rows.clear()
	_merge = asset == Rules.BENCH
	_stock = stock
	_ids = stock.keys()
	_ids.sort_custom(func(a: String, b: String) -> bool: return int(_stock[a]) > int(_stock[b]))
	for id: String in _ids: # 同物品只占一行。
		if _merge:
			_add_recipe(id)
		else:
			capacity = mini(Rules.MATERIAL_COUNT, capacity + int(_stock[id]))
			_add_stack(id)
	if _ids.is_empty():
		var empty := SideStyle.label(HomeDisplayText.caption("workshop.empty_merge", "暂无可升阶道具") if _merge else HomeDisplayText.caption("workshop.empty", "暂无合成材料"), 18, SideStyle.MUTED) # 空态只保留一行。
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.custom_minimum_size.y = 105
		add_child(empty)
	_sync()

## 自动补齐时保留手选材料，优先使用持有量多的库存；不会自行开工。
func fill() -> void:
	if _merge:
		return
	for id: String in _ids: # 缺料时尽可能填入并保留真实差额。
		_adjust(id, Rules.MATERIAL_COUNT, false)
		if total == Rules.MATERIAL_COUNT:
			break
	_sync()
	changed.emit()

## 一次清空所有混料，不改动背包。
func reset_selection() -> void:
	inputs.clear()
	total = 0
	_sync()
	changed.emit()

## [param id] 的手选行。点物品名称整叠填入或撤回，另有明确的单份加减按钮。
func _add_stack(id: String) -> void:
	var row := HBoxContainer.new() # 始终为数量和可点击区域留出固定宽度。
	row.add_theme_constant_override("separation", 5)
	add_child(row)
	var stack := _item_button(row, id) # 最多取用距二十份所缺数量。
	stack.pressed.connect(_toggle_stack.bind(id))
	stack.tooltip_text = HomeDisplayText.caption("workshop.stack", "点按用%s补齐，再点撤回") % item_name(id)
	var minus := _step(row, "−", id, -1) # 撤回一份，避免重新分配其他选择。
	var count := SideStyle.label("0", 21, SideStyle.AMBER) # 双位数仍与右侧按钮留白。
	count.custom_minimum_size.x = 28
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(count)
	var plus := _step(row, "+", id, 1) # 添加一份。
	_rows[id] = {"stack": stack, "minus": minus, "plus": plus, "count": count}

## 整叠选择 [param id] 时尊重其他行的已有配比。
func _toggle_stack(id: String) -> void:
	_adjust(id, -Rules.MATERIAL_COUNT if inputs.has(id) else Rules.MATERIAL_COUNT)

## 在 [param parent] 添加 [param id] 的 [param step] 单步按钮，符号为 [param symbol]。
func _step(parent: Control, symbol: String, id: String, step: int) -> Button:
	var button := SideStyle.button(false) # 保持触控目标接近家园其他动作尺寸。
	button.text = symbol
	button.custom_minimum_size.x = 42
	button.size_flags_horizontal = SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 23)
	button.accessibility_name = item_name(id) + (" +1" if step > 0 else " −1")
	button.pressed.connect(_adjust.bind(id, step))
	parent.add_child(button)
	return button

## 实验台整行选择 [param id] 三份，右端展示具体产物。缺料行说明差额。
func _add_recipe(id: String) -> void:
	var button := _item_button(self, id) # 每行保留相同的三合一比例。
	var row := button.get_child(0) as HBoxContainer # 右侧只放目标图标与名称。
	var next := Rules.upgrade(id) # 仓库只提供确实存在下一级的道具。
	var missing := Rules.MERGE_COUNT - int(_stock[id]) # 缺件时保留灰色预览。
	button.disabled = missing > 0
	if button.disabled:
		row.add_child(SideStyle.label(HomeDisplayText.caption("workshop.missing", "差 %d 个") % missing, 17, SideStyle.MUTED))
		row.modulate.a = .68
	else:
		row.add_child(SideStyle.label("×3 →", 18, SideStyle.MUTED))
		row.add_child(icon(next, 33))
		row.add_child(SideStyle.label(item_name(next), 17, SideStyle.AMBER))
	_rows[id] = {"stack": button}
	button.pressed.connect(_select_recipe.bind(id))
	button.accessibility_name += " ×3 → " + item_name(next)

## [param parent] 中 [param id] 的图文按钮，包含材料名称和原有库存。
func _item_button(parent: Control, id: String) -> Button:
	var button := SideStyle.button(false) # 选中时保持绿色填色和金色描边。
	button.toggle_mode = true
	button.custom_minimum_size.y = 60
	button.add_theme_stylebox_override("pressed", SideStyle.surface(Color("31594d"), SideStyle.AMBER, 9))
	button.add_theme_stylebox_override("hover_pressed", SideStyle.surface(Color("386254"), SideStyle.AMBER, 9))
	parent.add_child(button)
	var row := HBoxContainer.new() # 控件的全部点按由外层原生按钮接收。
	button.add_child(row)
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 6)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(icon(id, 38))
	var info := VBoxContainer.new() # 名称和背包数量上下排列，宽度可压缩。
	info.add_theme_constant_override("separation", 0)
	info.mouse_filter = MOUSE_FILTER_IGNORE
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	info.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(info)
	var title := SideStyle.label(item_name(id), 18, SideStyle.INK) # 长名称保留完整悬停和辅助说明。
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(title)
	var balance := SideStyle.label(HomeDisplayText.caption("workshop.balance", "库存 %d") % int(_stock[id]), 16, SideStyle.MUTED) # 支持大额库存。
	balance.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(balance)
	button.accessibility_name = title.text + " " + balance.text
	button.tooltip_text = button.accessibility_name
	return button

## 选择整组 [param id]，不允许不同种类或等级混搭。
func _select_recipe(id: String) -> void:
	inputs.clear()
	inputs[id] = Rules.MERGE_COUNT
	total = Rules.MERGE_COUNT
	_sync()
	changed.emit()

## 对 [param id] 增减 [param amount] 份，受库存和剩余容量双重限制。[param publish] 为假时批量操作结束后统一刷新。
func _adjust(id: String, amount: int, publish := true) -> void:
	var old := int(inputs.get(id, 0)) # 已选数量计入容量。
	var count := clampi(old + amount, 0, mini(int(_stock[id]), Rules.MATERIAL_COUNT - total + old)) # 最大值不会超出整批。
	total += count - old
	if count > 0:
		inputs[id] = count
	else:
		inputs.erase(id)
	if publish:
		_sync()
		changed.emit()

## 同步行内选择、数量与加减可用性，不重置滚动条。
func _sync() -> void:
	for id: String in _rows: # 未入选行在满额时关闭添加按钮。
		var data: Dictionary = _rows[id] # 不同配方共用按钮选中态。
		var count := int(inputs.get(id, 0)) # 未选为零。
		data.stack.set_pressed_no_signal(count > 0)
		if not _merge:
			data.count.text = str(count)
			data.minus.disabled = count == 0
			data.plus.disabled = total >= Rules.MATERIAL_COUNT or count >= int(_stock[id])
			data.count.modulate.a = 1.0 if count > 0 else .55
