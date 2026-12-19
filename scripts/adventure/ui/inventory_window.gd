## Shared modal window driven by the authoritative adventure inventory and UID order.
extends Control
class_name AdventureInventoryWindow

signal closed
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 物品与植物技能说明共用原生滚动区。
const ContentScroll = preload("res://scripts/ui/content_scroll.gd")
const Data = preload("res://scripts/adventure/ui/inventory_data.gd")
const Builder = preload("res://scripts/adventure/ui/inventory_builder.gd")
const Tile = preload("res://scripts/adventure/ui/inventory_tile.gd")
const ItemArt = preload("res://scripts/adventure/ui/inventory_item_art.gd")
const PromotionVisual = preload("res://scripts/adventure/ui/promotion_book_visual.gd")
## 只负责素材界面与数量确认，不操作玩家资产。
const InventoryDialog = preload("res://scripts/adventure/ui/inventory_dialog.gd")
## 道具名称颜色由共享的品质文字样式负责。
const ItemName = preload("res://scripts/adventure/ui/item_name_style.gd")
## 集中处理移除、保存与失败回滚，界面不再内联资产修改。
const DiscardAction = preload("res://scripts/adventure/inventory_discard_action.gd")
## 旧版桌面每页 11 列 × 6 行。
const PAGE_SIZE := 66
## 仅负责手机的外框与布局，原库存与动作保持共用。
const MobileLayout = preload("res://scripts/adventure/ui/inventory_mobile.gd")
## 当前能显示的记录数，资源准备、空槽和拖动目标使用同一个值。
var _page_size := PAGE_SIZE
## 当前网格列数，缩放后的格子内仍使用原 UID 及素材尺寸。
var _columns := 11
## 单帧格子装配预算，单位微秒；轻量空格不会再占用固定等待帧。
const BUILD_BUDGET_USEC := 4000
## 所属窗口的首屏资源路径，不预建其他分类或后续页。
const ResourcePaths = preload("res://scripts/adventure/ui/ui_resource_paths.gd")
## 所有资源准备共用同一批次实现。
const ResourceBatch = preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 每次重绘递增，旧页分帧任务不得继续追加格子。
var _render_revision := 0
## 初始内容完成后才向工具栏公开真实窗口。
var _content_ready := false
## 当前页准备期间持有的请求，换页或关闭时移交宿主回收。
var _page_batch: ResourceBatch
## 当前页分帧装配期间的资源；完成或取消时释放准备引用。
var _page_resources: Array[Resource] = []
var category := "plants"
var search := ""
var page := 0
var selected: Dictionary = {}
var ui: Dictionary = {}
var closing := false
var _anim: Tween
## 整理成功后短暂改写按钮文案，重复点击重置显示时间。
var _organize_feedback: Tween
## 当前唯一的确认或提示弹窗。
var _dialog: InventoryDialog
## 打开背包时的玩家状态引用，用于拒绝跨档或重载后的旧界面请求。
var _opened_state: AdventureState
## 打开背包时的玩家名，不写入存档。
var _opened_profile: String
## 准备现有皮肤、第一页 UID 卡；身份和排序仍来自原数据服务。
static func get_initial_resource_paths() -> PackedStringArray:
	var paths: PackedStringArray = ResourcePaths.frame() # 本窗口实际使用的公共皮肤。
	paths.append_array(ResourcePaths.skin(PackedStringArray(["sidebar/sidebar_wood.png", "controls/search_field.png",
		"icons/search_magnifier.png", "slots/empty_plant_symbol.png",
		"slots/plant_slot_hover_frame.png", "slots/plant_slot_selected_frame.png",
		"slots/item_slot_hover_frame.png", "slots/item_slot_selected_frame.png",
		"icons/category_plants.png", "icons/category_recipes.png", "icons/category_materials.png", "icons/category_items.png"]),
		PackedStringArray(["tabs/tab", "controls/arrow", "slots/plant_slot", "slots/item_slot", "buttons/action_danger",
			"buttons/action_neutral"])))
	var first_count: int = MobileLayout.layout().count if Global.mobile.enabled else PAGE_SIZE # 根据当前窗口准备手机第一页。
	ResourcePaths.inventory_rows(paths, Data.rows("plants", "").slice(0, first_count))
	return paths

## 首屏所有格子和详情完成后释放入口反馈。
func is_content_ready() -> bool:
	return _content_ready

func _ready() -> void:
	_opened_state = Global.global_game_state.adventure_state
	_opened_profile = Global.user_manager.curr_user_name
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui = MobileLayout.build(self) if Global.mobile.enabled else Builder.build(self)
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(_fit)
	resized.connect(_fit)
	_fit()
	_render()
	modulate.a = 0.0
	ui.canvas.scale *= 0.965
	_anim = create_tween().set_parallel(true)
	_anim.tween_property(self, "modulate:a", 1.0, 0.22)
	_anim.tween_property(ui.canvas, "scale", ui.canvas.scale / 0.965, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	SoundManager.play_other_SFX(&"buttonclick")
func _fit() -> void:
	if ui.is_empty():
		return
	if Global.mobile.enabled:
		var spec := MobileLayout.layout() # 在改变列数前保留当前第一项的全局索引。
		var previous_start := page * _page_size # 选择项在本页时优先保留选中物品。
		var resized_grid: bool = _page_size != spec.count or _columns != spec.columns # 只在容量或列数变化时重建。
		MobileLayout.place(ui, spec)
		_page_size = spec.count
		_columns = spec.columns
		if _render_revision > 0 and not closing:
			if resized_grid:
				for tile: Node in ui.cells.get_children(): # 实际展示的记录优先于列表中上一次点过的离页选择。
					if tile is Tile and not selected.is_empty() and _row_key(tile.record) == _row_key(selected):
						previous_start = tile.index
						break
				page = floori(float(previous_start) / _page_size)
				_render()
			elif _content_ready:
				_render_detail()
		return
	var canvas: Control = ui.canvas
	# Reserve the bottom strip for the shared sliding toolbar in both map scenes.
	var factor := minf(size.x / 2070.0, size.y / 1200.0)
	canvas.scale = Vector2.ONE * factor
	# Account for the centered pivot used by the entrance / exit scale tween.
	canvas.position = Vector2((size.x - Builder.DESIGN.x) * 0.5,
		size.y * 0.015 - (1.0 - factor) * Builder.DESIGN.y * 0.5)

## [param event] 的取消操作在确认框存在时交由确认框处理。
func _input(event: InputEvent) -> void:
	if closing or not visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		if is_instance_valid(_dialog) and _dialog.visible:
			return
		request_close()
		get_viewport().set_input_as_handled()

## 取消当前页资源准备并播放背包的关闭动画。
func request_close() -> void:
	if closing:
		return
	closing = true
	_render_revision += 1
	_retire_page_batch()
	SoundManager.play_other_SFX(&"buttonclick")
	if is_instance_valid(_anim):
		_anim.kill()
	_anim = create_tween().set_parallel(true)
	_anim.tween_property(self, "modulate:a", 0.0, 0.17)
	_anim.tween_property(ui.canvas, "scale", ui.canvas.scale * 0.965, 0.17)
	_anim.chain().tween_callback(func(): closed.emit(); queue_free())

## 切换到 [param value] 对应的分类并显示第一页。
func choose_category(value: String) -> void:
	if category == value:
		return
	category = value
	page = 0
	selected = {}
	SoundManager.play_other_SFX(&"tap")
	_render()
func search_changed(value: String) -> void:
	search = value
	page = 0
	selected = {}
	_render()

## 一键整理当前档案的全部背包内容，保存成功后更新当前分类。
func organize_backpack() -> void:
	if closing or is_instance_valid(_dialog):
		return
	if not _is_current_profile():
		_show_message(Global.localization.revision_text("ui.adventure.ui.inventory_window.organize_backpack", "玩家状态已变更，请关闭并重新打开背包。"))
		return
	if not Global.adventure_inventory.organize(Global.save_service.save_now):
		_show_message(Global.localization.revision_text("ui.adventure.ui.inventory_window.organize_backpack", "整理失败，背包顺序已恢复。"))
		return
	page = 0
	selected = {}
	SoundManager.play_other_SFX(&"tap")
	_render()
	Global.mobile.confirm()
	var button: Button = ui.organize_button # 复用按钮文字反馈，避免打开成功弹窗。
	button.text = Global.localization.revision_text("ui.adventure.ui.inventory_window.organize_backpack", "已整理")
	if is_instance_valid(_organize_feedback):
		_organize_feedback.kill()
	_organize_feedback = create_tween()
	_organize_feedback.tween_interval(1.2)
	_organize_feedback.tween_callback(button.set_text.bind(Builder.ORGANIZE_CAPTION))

## 按 [param delta] 请求翻页，页码由重绘时生成的结果约束。
func change_page(delta: int) -> void:
	if Global.mobile.enabled:
		selected = {}
	page += delta
	SoundManager.play_other_SFX(&"bleep")
	_render()
func _render() -> void:
	if ui.is_empty():
		return
	_render_revision += 1
	var revision: int = _render_revision # 重绘身份阻止快速翻页或搜索的旧结果入树。
	_content_ready = false
	_retire_page_batch()
	ui.coin.text = "$" + GlobalUtils.format_number_with_commas(Global.global_game_state.coin_value)
	for key: String in ui.tabs:
		var button: TextureButton = ui.tabs[key]
		button.texture_normal = Art.texture("tabs/tab_selected.png" if key == category else "tabs/tab_normal.png")
	var rows: Array[Dictionary] = Data.rows(category, search)
	page = clampi(page, 0, maxi(0, floori(float(rows.size() - 1) / float(_page_size))))
	var pages := maxi(1, ceili(float(rows.size()) / _page_size)) # 首页与末页按同一个可见记录数判定。
	ui.page_label.text = "%d / %d" % [page + 1, pages]
	if Global.mobile.enabled:
		ui.previous.disabled = page == 0
		ui.next.disabled = page + 1 >= pages
		for arrow: TextureButton in [ui.previous, ui.next]: # 两端保留淡化定位，防止边界处反复触发。
			arrow.modulate.a = 0.38 if arrow.disabled else 1.0
	var grid: Control = ui.cells
	for child: Node in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	var paths := PackedStringArray() # 后续分类同样只准备当前可见页。
	ResourcePaths.inventory_rows(paths, rows.slice(page * _page_size, (page + 1) * _page_size))
	_page_batch = ResourceBatch.new()
	if _page_batch.start(paths) != OK:
		_retire_page_batch()
		Art.label(grid, Global.localization.revision_text("ui.adventure.ui.inventory_window._render", "暂时无法加载，请重新选择分类。"), Vector2(12, 12), Vector2(900, 60), 24)
		_content_ready = true
		return
	while _page_batch != null and _page_batch.poll() == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		if revision != _render_revision or closing:
			return
	if revision != _render_revision or _page_batch == null:
		return
	if _page_batch.poll() != ResourceLoader.THREAD_LOAD_LOADED:
		_retire_page_batch()
		Art.label(grid, Global.localization.revision_text("ui.adventure.ui.inventory_window._render", "暂时无法加载，请重新选择分类。"), Vector2(12, 12), Vector2(900, 60), 24)
		_content_ready = true
		return
	_page_resources = _page_batch.resources.duplicate()
	_page_batch = null
	var allow_reorder: bool = category == "plants" and search.is_empty() # 植物完整列表可拖拽微调。
	var frame_started: int = Time.get_ticks_usec() # 只累计当前帧实际装配时间，首格立即开始。
	for i: int in _page_size: # 包含页末空位，保留原有拖放目标。
		if Time.get_ticks_usec() - frame_started >= BUILD_BUDGET_USEC:
			await get_tree().process_frame
			if revision != _render_revision or closing:
				return
			frame_started = Time.get_ticks_usec()
		var position_index: int = page * _page_size + i # 原始顺序中的绝对位置。
		var entry: Dictionary = rows[position_index] if position_index < rows.size() else {}
		var tile: Control = Tile.new()
		var step := MobileLayout.PITCH if Global.mobile.enabled else Vector2(92, 103) # 桌面页距不随手机设置变化。
		tile.position = Vector2(i % _columns, floori(float(i) / _columns)) * step
		grid.add_child(tile)
		tile.setup(entry, position_index, allow_reorder, category == "plants",
			_row_key(entry) == _row_key(selected) and not selected.is_empty())
		tile.chosen.connect(_select)
		tile.reorder_requested.connect(_reorder)
		if Global.mobile.enabled and not entry.is_empty():
			tile.tooltip_text = ""
			Global.mobile.reading.watch(tile, _read_item.bind(tile, entry))
	if not selected.is_empty():
		var selected_key: String = _row_key(selected) # 用当前库存刷新所选行，避免部分丢弃后沿用旧数量。
		selected = {}
		for row: Dictionary in rows:
			if _row_key(row) == selected_key:
				selected = row.duplicate(true)
				break
	if selected.is_empty() and not rows.is_empty():
		selected = rows[page * _page_size if Global.mobile.enabled else 0].duplicate(true)
	_update_tile_selection()
	_render_detail()
	_page_resources.clear() # 已构造格子和详情独立持有实际使用的纹理。
	_content_ready = true

## 关闭或重绘时撤销旧准备；已经发出的请求由工具栏轮询回收。
func _retire_page_batch() -> void:
	_page_resources.clear() # 取消旧分帧构造的准备引用。
	if _page_batch != null:
		AdventureToolbar.retire_resource_batch(_page_batch)
		_page_batch = null

## 退出只取消呈现资格，不同步等待线程。
func _exit_tree() -> void:
	_render_revision += 1
	_retire_page_batch()

func _row_key(value: Dictionary) -> String:
	return str(value.get("uid", value.get("id", "")))

func _update_tile_selection() -> void:
	var key: String = _row_key(selected)
	for node: Node in ui.cells.get_children():
		if node is Control and node.has_method("set_active"):
			node.set_active(not key.is_empty() and _row_key(node.record) == key)

func _select(record: Dictionary) -> void:
	selected = record.duplicate(true)
	SoundManager.play_other_SFX(&"tap")
	_update_tile_selection()
	_render_detail()
## 将植物 [param uid] 拖到 [param target] 位置并保存，失败时恢复原排列。
func _reorder(uid: String, target: int) -> void:
	if closing or category != "plants" or not search.is_empty() or not _is_current_profile():
		return
	var before: Array[String] = Global.adventure_inventory.get_card_order() # 保存失败时用于恢复原顺序。
	if before.is_empty() or not Global.adventure_inventory.move_card(uid, mini(target, before.size() - 1)):
		return
	if not Global.save_service.save_now():
		Global.adventure_inventory.set_card_order(before)
		_show_message(Global.localization.revision_text("ui.adventure.ui.inventory_window._reorder", "排列保存失败，已恢复原顺序。"))
	else:
		SoundManager.play_other_SFX(&"tap")
	_render()
func _render_detail() -> void:
	var root: Control = ui.detail
	for child: Node in root.get_children():
		root.remove_child(child)
		child.queue_free()
	if selected.is_empty():
		Art.label(root, Global.localization.revision_text("ui.adventure.ui.inventory_window._render_detail", "暂无物品"), Vector2(25, 58), Vector2(340, 60), 27)
		return
	var preview_bounds: Rect2 = Builder.DETAIL_PREVIEW_BOUNDS # 所有分类共用的等比预览区域。
	if Global.mobile.enabled:
		var preview_height := minf(178.0, root.size.y * 0.31) # 上方给物品名和星级预览，右下保留独立操作。
		preview_bounds = Rect2(14, 63, root.size.x - 28, preview_height)
		ItemName.draw(root, str(selected.get("title", "")), str(selected.get("id", "")), Rect2(15, 5, root.size.x - 30, 54), mini(32, roundi(23 * Global.mobile.text_scale)))
	else:
		ItemName.draw(root, str(selected.get("title", "")), str(selected.get("id", "")), Rect2(24, 12, 367, 54), 29)
	var description_top: float = preview_bounds.end.y + 18.0 # 描述框紧接预览图，不受转职数量影响。
	if str(selected.get("kind", "")) == "plant":
		var reference := ResourceCardReference.create(ResourceCardReference.CardType.Plant, int(selected["plant_type"]))
		var card: Card = AllCards.create_card(reference, Card.CardContext.Catalog)
		if card != null:
			card.plant_spawn_profile = AdventureBattleAdapter.profile_for(selected)
			# 详情使用所选卡 UID 的真实星级，展示角标不改变卡牌数据。
			root.add_child(card)
			card.visible = true
			Builder.fit_content(card, card.get_combined_minimum_size(), preview_bounds)
			card.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		# 道具底图、图标与配方组件共用预览中心，保持各组件原始长宽比。
		var preview_center: Vector2 = preview_bounds.get_center()
		var backing_size := Vector2.ONE * preview_bounds.size.y
		if str(selected.get("category", "")) == "promotion_book":
			PromotionVisual.draw(root, str(selected["id"]),
				Rect2(preview_center - backing_size * 0.5, backing_size))
		else:
			var backing: String = Data.item_backing(selected)
			if not backing.is_empty():
				Art.image(root, backing, preview_center - backing_size * 0.5, backing_size)
			var icon: String = Data.item_icon(selected)
			var is_recipe: bool = str(selected.get("category", "")) == "recipe"
			var icon_size: Vector2 = backing_size if is_recipe else backing_size * (170.0 / 200.0)
			if not icon.is_empty():
				var sprite: TextureRect = Art.image(root, icon, preview_center - icon_size * 0.5, icon_size) # 大图与背包格共用道具色。
				sprite.self_modulate = ItemArt.tint(str(selected["id"]))
			if is_recipe:
				var recipe_scale: float = icon_size.y / 170.0
				ItemArt.add_recipe_portrait(root, int(selected.get("plant_type", 0)), preview_center, 1.15 * recipe_scale)
				var wax: String = ItemArt.recipe_overlay_uri(str(selected["id"]))
				if not wax.is_empty():
					Art.image(root, wax, preview_center + Vector2(29, 35) * recipe_scale, Vector2(48, 48) * recipe_scale)
	_render_description(root, description_top)
	var discard: Button = Art.action_button(root, "丢弃", "buttons/action_danger", Vector2((root.size.x - 277.0) * 0.5, root.size.y - 77.0), Vector2(277, 65), _confirm_discard) # 所有分类共用一个素材按钮。
	if Global.mobile.enabled:
		var width := (root.size.x - 36.0) * 0.5 # 说明和丢弃各自拥有独立按钮，后者仍需二次确认。
		var read := Art.action_button(root, Global.localization.text("mobile.full", "全文"), "buttons/action_neutral", Vector2(12, root.size.y - 73), Vector2(width, 61), _read_item.bind(root, selected)) # 与长按共享同一份说明。
		read.add_theme_font_size_override("font_size", mini(26, roundi(19 * Global.mobile.text_scale)))
		discard.position = Vector2(root.size.x - 12 - width, root.size.y - 73)
		discard.size = Vector2(width, 61)
		discard.add_theme_font_size_override("font_size", mini(26, roundi(19 * Global.mobile.text_scale)))
	discard.disabled = not _is_current_profile() or (str(selected.get("kind", "")) == "plant" and _opened_state.cards.size() <= 1)

## 在 [param root] 的 [param top] 处绘制描述框，植物的已学技能按阶数排列在基础描述之后。
func _render_description(root: Control, top: float) -> void:
	var bottom: float = root.size.y - 65.0 - 12.0 - 18.0 # 所有分类为统一丢弃按钮留出空间。
	var box_size := Vector2(367, bottom - top) # 填满预览下方剩余空间。
	if Global.mobile.enabled:
		box_size.x = root.size.x - 24
	var box: NinePatchRect = Art.panel(root, "panels/parchment_ninepatch.png", Vector2(12 if Global.mobile.enabled else 24, top), box_size, 18) # 沿用背包的羊皮纸方框样式。
	var scroll := ContentScroll.new() # 说明过长时可滚动，丢弃按钮留在框外。
	box.add_child(scroll)
	scroll.position = Vector2(18, 14)
	scroll.size = box_size - Vector2(36, 28)
	var content := VBoxContainer.new() # 按文字实际换行高度排列，不使用固定行高。
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	scroll.add_child(content)
	var description: String = str(selected.get("description", "")) # 基础描述始终排在最上方。
	if not description.is_empty():
		var description_item_id: String = str(selected.get("id", "")) # 技能书的描述与标题共用实际转职阶数。
		ItemName.draw_description(content, description, description_item_id, Rect2(), roundi(19 * Global.mobile.text_scale) if Global.mobile.enabled else 22)
	if str(selected.get("kind", "")) != "plant":
		return
	for skill: Dictionary in Data.learned_skills(selected): # 全文与内嵌说明都按实际阶数着色并排列。
		ItemName.draw(content, skill.caption, skill.id, Rect2(), roundi(19 * Global.mobile.text_scale) if Global.mobile.enabled else 21, true)

## [param source] 必须仍在当前背包中。[param record] 来自点选或长按的格子，全文不提交任何库存操作。
func _read_item(source: Control, record: Dictionary) -> void:
	if closing or is_instance_valid(_dialog) or not _is_current_profile() or record.is_empty():
		return
	if source is Tile and _row_key(record) != _row_key(selected):
		_select(record) # 触控设备可能关闭了鼠标模拟，长按与轻触保持同一选择。
	Global.mobile.reading.show_text(source, str(record.get("title", "")), Data.long_description(record))

## 丢弃前重新校验档案和库存，手机端操作仍需显式确认。
func _confirm_discard() -> void:
	if selected.is_empty() or is_instance_valid(_dialog):
		return
	if not _is_current_profile():
		_show_message(Global.localization.revision_text("ui.adventure.ui.inventory_window._confirm_discard", "玩家状态已变更，请关闭并重新打开背包。"))
		return
	var record: Dictionary = selected.duplicate(true) # 固定确认对象，回调不依赖后续选择状态。
	var is_plant: bool = str(record.get("kind", "")) == "plant" # 单卡与堆叠物品分别给出数量上限。
	var limit: int = 1 if is_plant else Global.adventure_inventory.get_item_count(str(record.get("id", ""))) # 不使用界面缓存数量。
	if is_plant and _opened_state.cards.size() <= 1:
		_show_message(Global.localization.revision_text("ui.adventure.ui.inventory_window._confirm_discard", "至少需要保留一张植物卡。"))
		return
	if limit < 1:
		_show_message(Global.localization.revision_text("ui.adventure.ui.inventory_window._confirm_discard", "物品已不存在，请重新选择。"))
		_render()
		return
	var prompt: String = "确定丢弃这张植物卡？" if is_plant else ("请选择要丢弃的数量。" if limit > 1 else "确定丢弃这件物品？") # 只有堆叠数量大于一才要求输入。
	var message: String = "%s\n%s\n丢弃后无法恢复。" % [record.get("title", ""), prompt] # 不展示内部 UID 或开发说明。
	var dialog: InventoryDialog = _open_dialog("丢弃", message, limit) # 弹窗仅派发确认，不直接修改状态。
	dialog.confirmed.connect(_discard.bind(record))

## [param quantity] 来自弹窗，[param record] 是打开确认时的快照；执行前再次核对当前玩家。
func _discard(quantity: int, record: Dictionary) -> void:
	if closing or not _is_current_profile():
		_show_message(Global.localization.revision_text("ui.adventure.ui.inventory_window._discard", "玩家状态已变更，本次丢弃已取消。"))
		return
	var error: String = DiscardAction.execute(Global.adventure_inventory, _opened_state, record, quantity, Global.save_service.save_now) # 同步操作及保存，失败由操作对象回滚。
	if error.is_empty():
		Global.mobile.confirm()
		SoundManager.play_other_SFX(&"tap")
	else:
		_show_message(error)
	_render()

## 只允许本窗口打开时的玩家状态继续执行写操作，换档或重载后拒绝旧确认。
func _is_current_profile() -> bool:
	return Global.save_service != null and Global.save_service.is_current_profile_loaded() \
		and Global.user_manager.curr_user_name == _opened_profile \
		and Global.global_game_state.adventure_state == _opened_state \
		and Global.adventure_inventory != null and _opened_state != null \
		and Global.adventure_inventory.owns_state(_opened_state)

## 创建唯一素材弹窗，参数 [param heading]、[param message]、[param limit] 原样交给只读界面。
func _open_dialog(heading: String, message: String, limit: int = 0) -> InventoryDialog:
	var dialog: InventoryDialog = InventoryDialog.new() # 使用独立弹窗，不复用系统灰色默认窗口。
	dialog.setup(heading, message, limit)
	_dialog = dialog
	dialog.closed.connect(_on_dialog_closed.bind(dialog))
	add_child(dialog)
	return dialog

## 仅清理 [param dialog] 对应的引用，不覆盖回调中新打开的提示框。
func _on_dialog_closed(dialog: InventoryDialog) -> void:
	if _dialog == dialog:
		_dialog = null

## [param value] 的错误提示也复用同一素材弹窗，不显示系统默认 AcceptDialog。
func _show_message(value: String) -> void:
	if is_instance_valid(_dialog):
		_dialog.dismiss()
	_open_dialog("提示", value)
