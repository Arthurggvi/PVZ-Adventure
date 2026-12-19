## 按目录顺序生成植物、普通僵尸、僵王及植物模仿卡页面，按可用角色列表筛选。
extends TextureRect
class_name CardSlotCandidate

## 冒险候选卡按库存顺序分帧装配后发送；普通模式在 _ready 内同步完成。
signal content_ready()
## 手机端复用同一候选板，按真实模板容量分页。
const Phone = preload("res://scripts/ui/mobile/mobile_card_chooser.gd")
## 长按说明和背包共用真实物品描述。
const InventoryData = preload("res://scripts/adventure/ui/inventory_data.gd")
## 长按弹窗后的首次抬手不能切换阵容，下次按下立即恢复普通选择。
var reading_card: Card
## 单次冒险装配的目标预算，单位微秒；单张卡不可拆分，完成后再让出下一帧。
const BUILD_SLICE_USEC := 4000
## 退场只在候选板已收起后开始，每帧以一个卡格为最小单位，预算按真实微秒计。
const RETIRE_SLICE_USEC := 1200
## 只续持选卡期间可能被反复查看的当前物种卡面，退场即释放，不保留节点模板。
var _selection_scenes: Dictionary[int, PackedScene] = {}
## 候选卡、页面及索引都已完成，父卡槽此后才能连接点击与恢复预选。
var _content_ready := false

## 普通备选页面的挂载节点。
@onready var all_card_page: Control = $AllCardPage
## 植物页面的占位布局模板。
@onready var grid_container_plant: GridContainer = $AllCardPage/GridContainerPlant
## 普通僵尸和僵王共用的占位布局模板。
@onready var grid_container_zombie: GridContainer = $AllCardPage/GridContainerZombie
## 类型、内容和模仿修饰共同确定的备选容器索引。
var candidate_containers: Dictionary[Vector3i, CardCandidateContainer] = {}
## 冒险使用唯一卡 UID，不能用物种键覆盖同种植物的另一张卡。
var adventure_candidates: Dictionary[String, CardCandidateContainer] = {}
## 至少有一张已解锁卡的普通页面。
var all_show_page: Array[GridContainer] = []
## 普通页面的零起点页码。
var curr_page: int = 0
## 普通页面的页码标签。
@onready var label_page: Label = $LabelPage
## 模仿者选择弹层。
@onready var all_imitater_card: Control = %AllImitaterCard
## 模仿卡页面的挂载节点。
@onready var all_card_page_imitater: Control = $AllImitaterCard/Panel/AllCardPageImitater
## 模仿卡页面的占位布局模板。
@onready var grid_container_plant_imitater: GridContainer = $AllImitaterCard/Panel/AllCardPageImitater/GridContainerPlantImitater
## 独立模仿者入口，只负责打开弹层，不用于出战。
@onready var card_imitater: CardImitater = $ImitaterBG/CardImitater
## 至少有一张已解锁卡的模仿卡页面。
var all_show_page_imitater: Array[GridContainer] = []
## 模仿卡页面的零起点页码。
var curr_page_imitater: int = 0

## 根据目录稳定顺序分页；冒险大量库存按时间预算让帧，普通模式不进入让帧分支。
func _ready() -> void:
	if AdventureCombatAccess.owns_combat(Global.game_para):
		card_imitater.hide()
		if Global.game_para.battle_policy == null or Global.game_para.battle_policy.uses_inventory_candidates():
			await _create_candidate_pages(ResourceCardReference.CardType.Plant, grid_container_plant, all_card_page, false, true)
		else:
			hide() # 保留卡栏依赖的空页面板，不生成任何背包卡片。
	else:
		await _create_candidate_pages(ResourceCardReference.CardType.Plant, grid_container_plant, all_card_page)
		await _create_candidate_pages(ResourceCardReference.CardType.Zombie, grid_container_zombie, all_card_page)
		await _create_candidate_pages(ResourceCardReference.CardType.Plant, grid_container_plant_imitater, all_card_page_imitater, true)
	if not is_inside_tree() or is_queued_for_deletion():
		return
	if not all_show_page.is_empty():
		all_show_page[0].visible = true
	if not all_show_page_imitater.is_empty():
		all_show_page_imitater[0].visible = true
	label_page.text = "1/" + str(all_show_page.size()) if not all_show_page.is_empty() else "0/0"
	card_imitater.signal_card_click.connect(imitater_card_slot_appear)
	if Global.mobile.enabled:
		Phone.arrange(self)
	_content_ready = true
	content_ready.emit()

## 返回所有候选页是否完成；查询不会继续构造卡牌或改变页面顺序。
func is_content_ready() -> bool:
	return _content_ready

## 使用 [param card_type] 的目录顺序复制 [param grid_template] 到 [param page_root]。
## [param imitate] 为 true 时为植物创建模仿修饰，不修改目录共享引用。
## 普通僵尸页末尾追加僵王目录，各引用保留自身类别，不受关卡自动出场类型影响。
## [param adventure_mode] 为 true 时按库存快照构造，每片预算用尽后让帧；离场后停止。
func _create_candidate_pages(card_type: int, grid_template: GridContainer, page_root: Control, imitate: bool = false, adventure_mode: bool = false) -> void:
	if Global.mobile.enabled:
		Phone.prepare_grid(grid_template, imitate)
	var page_capacity: int = grid_template.get_child_count() # 保持原占位数量与分页规则。
	if page_capacity <= 0:
		push_error("CardSlotCandidate：备选页面缺少卡片占位。")
		return
	if adventure_mode:
		grid_template.hide() # 跨帧保留在所属场景，切场释放时不会遗留脱树模板。
	else:
		page_root.remove_child(grid_template)
	var pages: Array[GridContainer] = [] # 完成的页保持原库存顺序。
	var records: Array[Dictionary] = [] # 一次性冻结库存数据，跨帧不重新读取玩家卡片。
	if adventure_mode:
		records = Global.adventure_inventory.list_cards() # 一次冻结 UID 顺序。卡面引用随对应卡分帧创建。
	else:
		var references: Array[ResourceCardReference] = AllCards.get_references(card_type)
		if card_type == ResourceCardReference.CardType.Zombie:
			references.append_array(AllCards.get_references(ResourceCardReference.CardType.ZombieBoss))
		for template: ResourceCardReference in references:
			var reference: ResourceCardReference = template.copy_reference()
			if imitate:
				reference.is_imitater = true
			records.append({"reference": reference})

	var card_index := 0 # 已接纳的卡片数量，决定页面及页内占位。
	var slice_started_usec: int = Time.get_ticks_usec() # 当前构造片段的主线程开始时间。
	for record: Dictionary in records: # 同种植物的多个 UID 始终各自构造独立实例。
		if adventure_mode and card_index > 0 and Time.get_ticks_usec() - slice_started_usec >= BUILD_SLICE_USEC:
			await get_tree().process_frame
			if not is_inside_tree() or is_queued_for_deletion():
				return
			slice_started_usec = Time.get_ticks_usec()
		var new_card: Card # 卡牌入树前已有独立身份。
		var reference: ResourceCardReference # 普通模式保留原目录的模仿和类别信息。
		if adventure_mode:
			var species: int = record["plant_type"] # 同种卡的转职、星级和 UID 仍由各自配方决定。
			reference = ResourceCardReference.create(ResourceCardReference.CardType.Plant, species)
			if not _selection_scenes.has(species):
				var source := ResourceLoader.get_cached_ref(AllCards.get_template_path(reference)) as PackedScene # 只续持现成的资源。
				if source != null:
					_selection_scenes[species] = source
			new_card = AllCards.create_selection_card(reference, Card.CardContext.Selection)
		else:
			reference = record["reference"]
			if not AllCards.is_battle_card(reference):
				continue
			new_card = AllCards.create_card(reference, Card.CardContext.Selection)
		if new_card == null:
			continue
		if adventure_mode:
			new_card.plant_spawn_profile = AdventureBattleAdapter.profile_for(record)
			if new_card.plant_spawn_profile == null:
				new_card.free()
				continue
		var page_index: int = floori(float(card_index) / float(page_capacity)) # 不因让帧改变分页边界。
		if page_index >= pages.size():
			var page: GridContainer = grid_template.duplicate() as GridContainer # 每页仅复制原有空占位布局。
			page.visible = false
			page_root.add_child(page)
			pages.append(page)
		var container: CardCandidateContainer = SceneRegistry.CARD_CANDIDATE_CONTAINER.instantiate() # 候选占位与本卡共同入树。
		container.init_card_in_seed_chooser(new_card)
		pages[page_index].get_child(card_index % page_capacity).add_child(container)
		container.visible = true if adventure_mode else _is_unlocked(reference)
		if adventure_mode:
			adventure_candidates[str(record["uid"])] = container
			if Global.mobile.enabled:
				new_card.button.button_down.connect(_begin_press)
				Global.mobile.reading.watch(new_card.button, _read_card.bind(new_card, record), BattleEnvironmentLens.PHYSICAL_POINTER_POSITION)
		else:
			candidate_containers[reference.get_selection_key()] = container
		card_index += 1
	for page: GridContainer in pages: # 冒险只为合法库存建页，每页必有可用卡。
		if adventure_mode:
			all_show_page.append(page)
			continue
		var has_visible_card := false
		for placeholder: Node in page.get_children():
			if placeholder.get_child_count() > 0 and (placeholder.get_child(0) as Control).visible:
				has_visible_card = true
				break
		if has_visible_card:
			if imitate:
				all_show_page_imitater.append(page)
			else:
				all_show_page.append(page)
	grid_template.queue_free()

## 两种模式统一提供点击连接所需的容器集合。
func get_all_candidates() -> Array[CardCandidateContainer]:
	var result: Array[CardCandidateContainer] = []
	for container: CardCandidateContainer in candidate_containers.values():
		result.append(container)
	for container: CardCandidateContainer in adventure_candidates.values():
		result.append(container)
	return result

func get_adventure_candidate(uid: String) -> CardCandidateContainer:
	return adventure_candidates.get(uid) as CardCandidateContainer

## 返回 [param reference] 是否存在于对应类别的当前可用角色列表。
func _is_unlocked(reference: ResourceCardReference) -> bool:
	match reference.card_type:
		ResourceCardReference.CardType.Plant:
			return Global.global_game_state.curr_plant.has(reference.content_id)
		ResourceCardReference.CardType.Zombie:
			return Global.global_game_state.curr_zombie.has(reference.content_id)
		ResourceCardReference.CardType.ZombieBoss:
			return Global.global_game_state.curr_zombie_boss.has(reference.content_id)
	return false

## 查询 [param reference] 对应的普通或模仿卡容器，未生成内容返回 null。
func get_candidate(reference: ResourceCardReference) -> CardCandidateContainer:
	if reference == null:
		return null
	return candidate_containers.get(reference.get_selection_key()) as CardCandidateContainer

## 显示普通备选卡的上一页。
func _on_last_page_button_pressed() -> void:
	change_page(-1)

## 显示普通备选卡的下一页。
func _on_next_page_button_pressed() -> void:
	change_page(1)

## 按 [param change_num] 循环切换普通页面；空集合不执行切换。
func change_page(change_num: int = 1) -> void:
	if all_show_page.is_empty():
		return
	all_show_page[curr_page].visible = false
	curr_page = posmod(curr_page + change_num, all_show_page.size())
	all_show_page[curr_page].visible = true
	label_page.text = str(curr_page + 1) + "/" + str(all_show_page.size())

## [param _card] 是入口点击信号携带的卡片；仅打开模仿卡弹层。
func imitater_card_slot_appear(_card: Card) -> void:
	all_imitater_card.visible = true

## 关闭模仿卡弹层。
func imitater_card_slot_disappear() -> void:
	all_imitater_card.visible = false

## 真实模仿卡选中后关闭弹层并锁定独立入口。
func imitater_be_choosed() -> void:
	imitater_card_slot_disappear()
	card_imitater.imitater_card_be_choosed()

## 取消真实模仿卡后恢复独立入口。
func imitater_be_choosed_cancel() -> void:
	card_imitater.imitater_card_be_choosed_cancal()

## 显示模仿卡的上一页。
func _on_imitater_last_page_button_pressed() -> void:
	change_page_imitater(-1)

## 显示模仿卡的下一页。
func _on_imitater_next_page_button_pressed() -> void:
	change_page_imitater(1)

## 按 [param change_num] 循环切换模仿卡页面；没有解锁内容时不切换。
func change_page_imitater(change_num: int = 1) -> void:
	if all_show_page_imitater.is_empty():
		return
	all_show_page_imitater[curr_page_imitater].visible = false
	curr_page_imitater = posmod(curr_page_imitater + change_num, all_show_page_imitater.size())
	all_show_page_imitater[curr_page_imitater].visible = true

## [param selected] 是已确认出战的实际卡；只有一次选卡的冒险/天梯才由调用方进入。
## 保留壳节点及真实出战卡，释放隐藏页面和未选卡的所有 UI 资源。
func release_committed_pages(selected: Array[Card]) -> bool:
	if not _content_ready or adventure_candidates.is_empty() or not candidate_containers.is_empty():
		return false
	for card: Card in selected: # 移动还未完成则绝不能删除源页面。
		if not is_instance_valid(card) or is_ancestor_of(card):
			return false
	for card: Card in selected:
		card.card_candidate_container = null # 已不会重新选卡，断开废弃归属。
	var retired: Array[GridContainer] = all_show_page.duplicate() # 节点始终留在原父级，重开或退关由原场景一并回收。
	for page: GridContainer in retired: # 收起后立即停止可见与输入，主流程不等销毁。
		page.hide()
	all_show_page.clear()
	adventure_candidates.clear()
	_selection_scenes.clear()
	_retire_pages(retired)
	return true

## 把 [param pages] 中已确认无出战卡的格子分帧释放。直接计入析构耗时，避免同一帧末集中删除整本背包。
func _retire_pages(pages: Array[GridContainer]) -> void:
	while not pages.is_empty():
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion():
			return
		var started: int = Time.get_ticks_usec() # 每一帧至少释放一个卡格，单张卡不可拆分。
		while not pages.is_empty():
			var page: GridContainer = pages.back() # 从尾部释放，不反复重排其它格子的下标。
			if not is_instance_valid(page) or page.is_queued_for_deletion():
				pages.pop_back()
			elif page.get_child_count() > 0:
				page.get_child(-1).free()
			else:
				pages.pop_back()
				page.free()
			if Time.get_ticks_usec() - started >= RETIRE_SLICE_USEC:
				break

## 原生按钮的新一轮按下结束上次长按的保护期。
func _begin_press() -> void:
	reading_card = null

## 从 [param card] 当前选卡位置展示 [param record] 的星级、费用和技能，不在开战后接管种植输入。
func _read_card(card: Card, record: Dictionary) -> void:
	if not is_instance_valid(card) or card.card_context != Card.CardContext.Selection or not is_visible_in_tree():
		return
	reading_card = card
	var info := InventoryData.plant_row(record) # 数据来自同一张出战卡的库存快照。
	var heading: String = Global.localization.text("mobile.card_stats", "%s · %d 星 · %d 阳光") % [info.title, int(record.get("stars", 0)), card.sun_cost] # 显示实际卡片费用。
	Global.mobile.reading.show_text(card, heading, InventoryData.long_description(info))
