## 隔离档案中用原生按钮切换研究所页签，并在真实后台写入期间连续点击合成。
extends Node

## 坚果墙合成扣除的一份配方和两份材料。
const INGREDIENTS := ["recipe_wall_nut", "nut_fragments", "unsaturated_fat"]
## 正式研究所窗口，按玩家实际的入口顺序挂载。
var _window: Control
## 正式金币通知次数，不应包含试算或失败事务。
var _coins_changed := 0
## 首次发现新品种时图鉴只应收到一次通知。
var _discovered := 0

## 只允许在独立进程和专用测试目录运行。
func _ready() -> void:
	assert(OS.get_user_data_dir().contains("research-lab-input"))
	get_tree().create_timer(45.0).timeout.connect(get_tree().quit.bind(1))
	_run.call_deferred()

## 创建真实档案，保留菜单头像组件，再从转职页进入角色养成。
func _run() -> void:
	var save := Global.save_service # 与正式窗口共享唯一存档会话。
	save.stop_autosave()
	assert(Global.user_manager.add_user("lab_input").is_empty())
	assert(Global.user_manager.set_current_user("lab_input") and Global.reload_session_for_current_user())
	var wallet := Global.global_game_state # 测试期间只观察已发布的状态。
	var state := wallet.adventure_state # 教学、任务、图鉴随首张卡一起提交。
	AdventureQuestService.record_event(state, "stage_cleared", "zombie_island.lawn/normal", "2026-11-07")
	state.quests.records["first_expedition"].status = "claimed"
	var equipment := PlayerEquipmentService.new(state.equipment) # 持有可培养的标准角色才会真正显示大图。
	assert(equipment.equip(equipment.grant(&"sunflower_girl")))
	assert(PlayerEquipmentService.redeem_code(PlayerEquipmentService.BUBBLE_CAFE_CODE, state, save.save_now) == "cafe_granted")
	for item: String in INGREDIENTS: # 第二份用于验证忙时无排队、完成后能再次合成。
		assert(Global.adventure_inventory.add_item(item, 2))
	wallet.coin_value = 10000
	assert(save.save_now())
	wallet.coin_value_changed.connect(func(_balance: int): _coins_changed += 1)
	state.almanac_unread_changed.connect(func(): _discovered += 1)
	var hud: Control = load("res://scripts/adventure/ui/adventure_profile_hud.gd").new() # 常驻小头像先于研究所。
	add_child(hud)
	assert(hud.avatar_control().texture != null)
	assert(not ResourceLoader.has_cached("res://scripts/adventure/ui/player_portrait_art.gd"), "档案头像不应常驻时装渲染脚本")
	_window = load("res://scripts/adventure/ui/research_window.gd").new()
	get_tree().root.add_child(_window)
	await get_tree().process_frame
	for special: bool in [false, true]: # 退页后分别以普通和带材质的时装打开同一画框。
		await _open_tab("promotion")
		if special:
			assert(equipment.equip(state.equipment.owned.find_key(String(EquipmentCatalog.BUBBLE_CAFE))))
		await _open_tab("character")
		var page: Control = _window._character_page # 立绘、角色名和所选技能须来自同一角色。
		if special:
			assert(page.selection().character_id == &"glass_sea_diver_bubble")
			assert(page._outfit_portrait.visible and page._outfit_portrait.texture != null and page._outfit_portrait.material != null)
			assert(page.focus_character(&"sunflower_girl"))
		assert(page._portrait.visible and page._portrait.texture == CharacterSkillCatalog.original_for(&"sunflower_girl").cut_in_portrait)
		assert(page._portrait.material == null and page._portrait_caption.text == "向日葵娘")
		assert(not page._outfit_portrait.visible and page._outfit_portrait.texture == null)
	await _open_tab("craft")
	print("RESEARCH_TAB_PORTRAITS_PASS")
	assert(_window._preview.ready)
	var path := ProjectSettings.globalize_path(save._get_save_game_path()) # 沙箱内的真实正式档。
	var backup := path + ".bak" # 暂时占用备份路径以触发真实 I/O 失败。
	assert(DirAccess.rename_absolute(backup, backup + ".held") == OK)
	assert(DirAccess.make_dir_absolute(backup) == OK)
	var digest := save.confirmed_digest() # 失败后正式文件字节不变。
	var original := state.save_snapshot() # 失败时物品、任务、卡号和发现记录都不能提前发布。
	await _burst()
	assert(FileAccess.get_sha256(path) == digest and _coins_changed == 0 and _discovered == 0)
	assert(wallet.coin_value == 10000 and state.save_snapshot() == original)
	assert(DirAccess.remove_absolute(backup) == OK)
	assert(DirAccess.rename_absolute(backup + ".held", backup) == OK)
	for count: int in [1, 2]: # 每次明确的新点击只允许创建一张独立卡。
		await _burst()
		assert(wallet.coin_value == 10000 - 2000 * count and _coins_changed == count)
		assert(state.cards.size() == count and state.next_card_id == count + 1 and _discovered == 1)
		assert(state.card_order_uids.back() == "PC%06d" % count and state.cards[state.card_order_uids.back()].plant_type == 4)
		for item: String in INGREDIENTS: # 数量耗尽时还应主动撤下选择。
			assert(Global.adventure_inventory.get_item_count(item) == 2 - count)
		var stored := SaveService.read_profile_snapshot(path) # 正式解码复核重启后的完整资产。
		assert(stored.ok and stored.data.coin_value == wallet.coin_value)
		# JSON 读回的任务计数是浮点数，将内存快照按同一协议转换后再逐字段比较。
		assert(JSON.parse_string(JSON.stringify(state.save_snapshot())) == stored.data.adventure)
		assert(stored.adventure.quests.records.first_craft.status == "complete")
	assert(state.tutorial_steps.research_wall_nut and state.almanac_discoveries["plant:4"])
	assert(not _window._preview.ready)
	for index: int in 50: # 耗尽后不创建空交易或推进卡号。
		_click(_window.ui.action)
	assert(not save.exclusive_busy() and state.next_card_id == 3 and _coins_changed == 2)
	await _check_large_inventory()
	print("RESEARCH_CRAFT_BURST_PASS")
	get_tree().quit(0)

## 点击 [param mode] 页签，确认原生控件已切换到目标页。
func _open_tab(mode: String) -> void:
	_click(_window.ui.tabs[mode])
	await get_tree().process_frame
	assert(_window.mode == mode)

## 大背包下持续送入真实按键，写入期间主循环继续处理输入，不接受第二笔或替换既有卡对象。
func _check_large_inventory() -> void:
	var stock := Global.adventure_inventory # 保留刚才的两张卡以及已完成的任务。
	var state := Global.global_game_state.adventure_state # 大量库存和历史使存档跨越多个输入帧。
	var saved_card: PlantCardInstance = state.cards["PC000001"] # 验证原卡身份和出战引用。
	assert(stock.set_deck(["PC000001"]))
	for index: int in 1000: # 与强化的压力用例保持相同规模。
		assert(not stock.add_card(1 + index % 55, index % 10).is_empty())
	for index: int in 5000: # 既有强化记录不能被合成覆盖。
		state.record_enhancement(1, 4, 3, AdventureState.EnhancementOutcome.FAILURE)
	for item: String in INGREDIENTS: # 为多次成功提交预备足够的库存。
		assert(stock.add_item(item, 10))
	assert(_window.guide_recipe("recipe_wall_nut") != null)
	var frames := 0 # 直接观察一次写入期间主循环还能处理多少批输入。
	var start := Time.get_ticks_usec() # 只计首批实际按钮事件的处理耗时。
	_click(_window.ui.action)
	var dispatch := Time.get_ticks_usec() - start # 与整体落盘耗时分开。
	while Global.save_service.exclusive_busy():
		for index: int in 20: # 每帧继续点击同一处，直到回调发布。
			_click(_window.ui.action)
		frames += 1
		await get_tree().process_frame
	assert(frames >= 2 and not _window.ui.action.disabled)
	assert(state.cards.size() == 1003 and state.cards["PC000001"] == saved_card and state.selected_card_uids == ["PC000001"])
	assert(stock.get_item_count("recipe_wall_nut") == 9 and _coins_changed == 3)
	var stored := SaveService.read_profile_snapshot(Global.save_service._get_save_game_path()) # 核对历史、顺序和编号。
	assert(stored.ok and stored.data.coin_value == 4000 and stored.adventure.enhancement_history.size() == 5000)
	assert(stored.adventure.card_order_uids == state.card_order_uids and stored.adventure.next_card_id == 1004)
	print("RESEARCH_LARGE_CRAFT_PASS dispatch_us=", dispatch, " frames=", frames)

## 高速重复输入不能排队；回调前旧余额和库存始终可见，完成后恢复交互。
func _burst() -> void:
	var save := Global.save_service # 真实异步提交会跨帧持有写入资格。
	var wallet := Global.global_game_state # 对比期间只有正式发布可以改变余额。
	var coins := wallet.coin_value # 首次按下前的余额。
	var before := wallet.adventure_state.save_snapshot() # 保存前资产与任务的独立快照。
	var start := Time.get_ticks_usec() # 记录事件分发时间，不以机器速度判断正误。
	for index: int in 50: # 同一帧批量送入原生鼠标按下与释放。
		_click(_window.ui.action)
	print("RESEARCH_CRAFT_BURST dispatch_us=", Time.get_ticks_usec() - start, " coins_spent=", coins - wallet.coin_value)
	assert(save.exclusive_busy() and _window.ui.action.disabled)
	while save.exclusive_busy():
		_window.perform_action()
		assert(wallet.coin_value == coins and wallet.adventure_state.save_snapshot() == before)
		await get_tree().process_frame
	assert(not _window.ui.action.disabled and not _window._busy)

## 按 [param button] 的实际屏幕坐标走完整 GUI 输入。
func _click(button: Control) -> void:
	var event := InputEventMouseButton.new() # 使用视口坐标，包含研究所画布缩放。
	event.position = button.get_global_rect().get_center()
	event.global_position = event.position
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	get_viewport().push_input(event, true)
	event.pressed = false
	get_viewport().push_input(event, true)
