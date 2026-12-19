extends FixedBattleCardSlots
## 出战卡槽
class_name CardSlotBattle

## 普通出战卡成功放置并完成费用和冷却结算后发送一次。[br]
## [param card] 为实际使用的独立卡；[param consumed_followup] 表示本次已消费免费或减免续种。
## [param paid_sun] 为本次真实扣除的阳光，免费及无限阳光均为零。
signal signal_card_committed(card: Card, consumed_followup: bool, paid_sun: int)

## 选卡或换卡完成，卡槽中已安装最终配方。卡组被动此时绑定，不能等到首次落种。
signal battle_cards_ready

@onready var curr_sun_value: Label = $SunLabelControl/CurrSunValue
@onready var marker_2d_sun_target: Marker2D = %Marker2DSunTarget
## 阳光计数器的数字字体，退出无限阳光时恢复使用。
@onready var _sun_counter_font: Font = curr_sun_value.get_theme_font("font")

## 本局默认关闭的无冷却开关，开启时跳过用卡后的冷却。
var cheat_no_cooldown_enabled := false
## 本局默认关闭的无限阳光开关，开启时跳过用卡扣费。
var cheat_infinite_sun_enabled := false

## 实际阳光余额，用于正常扣费和轮间存档。
var sun_value:
	set(value):
		sun_value = value
		_refresh_sun_state()

## [param cost] 为非负阳光费用。无限阳光沿用卡片原有的免扣费规则。
func can_pay_sun(cost: int) -> bool:
	return cost >= 0 and sun_value != null and (cheat_infinite_sun_enabled or sun_value >= cost)

## 尝试扣除 [param cost] 阳光并返回实际扣款；-1 表示余额不足或费用非法。
## 调用方可按返回值精确撤销本次扣款，无须覆盖其他增收。
func try_spend_sun(cost: int) -> int:
	if not can_pay_sun(cost):
		return -1
	var paid: int = 0 if cheat_infinite_sun_enabled else cost # 只记录本次真实扣下的余额。
	if paid > 0:
		sun_value -= paid
	return paid

## 同步阳光计数器和出战卡的费用状态。
func _refresh_sun_state() -> void:
	curr_sun_value.text = "∞" if cheat_infinite_sun_enabled else str(sun_value)
	for card: Card in curr_cards: # 出战卡共享本局的无限阳光开关。
		card.cheat_ignore_sun_cost = cheat_infinite_sun_enabled
		card.judge_sun_enough(sun_value)

func _ready() -> void:
	EventBus.subscribe("test_change_sun_value", func(value): sun_value = value)
	EventBus.subscribe("add_sun_value", func(value): sun_value+=value)
	EventBus.subscribe("update_card_purple_sun_cost", update_card_purple_sun_cost)


## 设置 [param sun] 初始阳光并按 [param capacity] 初始化出战卡槽，返回占位列表。
func init_card_slot_battle(capacity: int, sun: int) -> Array[Control]:
	self.sun_value = sun
	var slots: Array[Control] = _initialize_slots(capacity) # 基类按关卡配置创建占位。
	## 更新阳光收集位置
	EventBus.push_event("update_marker_2d_sun_target", marker_2d_sun_target)

	return slots

## 按 [param candidates] 的历史顺序恢复可用卡，固定预选卡保留在队首。
## 没有可恢复的手选卡或顺序未变时返回 false，不清空玩家当前选择。
func restore_selection(candidates: Array[CardCandidateContainer]) -> bool:
	var restored: Array[Card] = [] # 先计算完整结果，避免满栏时受旧手选卡占位影响。
	var used := 0 # 已占用的普通槽位，免槽卡只计入实际张数。
	var has_imitater := false # 预选与手选共享唯一的模仿者入口。
	for card: Card in curr_cards: # 系统预选卡为独立实例，没有候选归属。
		if card.card_candidate_container == null:
			restored.append(card)
			used += card.selection_slot_cost()
			has_imitater = has_imitater or card.card_reference.is_imitater
	var locked_count := restored.size() # 仅有锁定卡时不覆盖当前手选结果。
	for container: CardCandidateContainer in candidates: # 只检查自身显隐，其他分页的可用卡也能恢复。
		if container == null or not container.visible:
			continue
		var card: Card = container.card # 对应锁定预选卡的候选副本已隐藏。
		if not card.visible or restored.has(card) or not AllCards.is_battle_card(card.card_reference):
			continue
		if has_imitater and card.card_reference.is_imitater:
			continue
		var cost: int = card.selection_slot_cost() # 普通槽已满时仍继续寻找免槽卡。
		if not _fits_slot_budget(restored.size(), used, cost):
			continue
		restored.append(card)
		used += cost
		has_imitater = has_imitater or card.card_reference.is_imitater
	if restored.size() == locked_count or restored == curr_cards:
		return false
	_ensure_slot_count(maxi(_capacity, restored.size()))
	curr_cards.assign(restored)
	_first_visible_slot = 0
	_refresh_display()
	return true

## 将选卡画布中的 [param point] 映射到 [param card] 的最终下标；非法落点返回 -1。
## 只有候选卡消耗新增名额，满栏仍可排序。锁定的预选卡始终占据队首原位。
func drop_index(card: Card, point: Vector2) -> int:
	if not _selection_open or not card.is_visible_in_tree() or card.card_context != Card.CardContext.Selection \
			or card.button.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		return -1
	var source: int = curr_cards.find(card) # 未入栏的候选卡下标为 -1。
	if source < 0 and not has_free_slot(card):
		return -1
	var last: int = curr_cards.size() if source < 0 else curr_cards.size() - 1 # 空位统一靠拢到队尾。
	for index: int in range(_first_visible_slot, mini(_first_visible_slot + _capacity, _placeholders.size())): # 翻页后仍按真实下标插入。
		var slot: Control = slot_at(index) # 使用实际布局，避开阳光计数和翻动按钮。
		if not slot.visible or not slot.get_global_rect().has_point(point):
			continue
		var target: int = mini(index, last) # 预选卡由关卡独立创建，没有可返回的候选容器。
		if target < curr_cards.size() and curr_cards[target].card_candidate_container == null:
			return -1
		return target
	return -1

## 正式战斗时切换卡片上下文、检查费用并连接一次成功结算信号。
func main_game_refresh_card():
	update_card_purple_sun_cost()
	for card: Card in curr_cards: # 当前槽位中待启用战斗交互的卡片。
		if not AllCards.is_battle_card(card.card_reference):
			card.set_card_disable()
			continue
		card.card_context = Card.CardContext.Battle
		card.cheat_ignore_sun_cost = cheat_infinite_sun_enabled
		if not card.signal_card_use_end.is_connected(card_use_end):
			card.signal_card_use_end.connect(card_use_end)
			_start_opening_cooldown(card)
		card.judge_sun_enough(sun_value)
	battle_cards_ready.emit()

## 只在 [param card] 首次进入本轮战斗时读取可选的开局冷却，不改动用卡后的冷却基数。
func _start_opening_cooldown(card: Card) -> void:
	var game: MainGameManager = Global.main_game # 只有实际进入普通战斗的卡槽才有开局时钟。
	if cheat_no_cooldown_enabled or not is_instance_valid(game) or game.is_test or card.cool_time <= 0.0 \
			or card.card_reference.card_type != ResourceCardReference.CardType.Plant:
		return
	var species: CharacterRegistry.PlantType = card.card_reference.content_id as CharacterRegistry.PlantType # 模仿卡也按实际要种下的物种读取。
	var opening: Variant = Global.character_registry.get_plant_info(species, CharacterRegistry.PlantInfoAttribute.StartingCoolTime) # 未配置的植物保持开局就绪。
	if opening is float and opening > 0.0:
		card.add_cooldown_penalty(opening)

## 下一轮重选前恢复选择上下文和冷却，解除本轮的使用结算。
func start_next_game_card_slot_battle_update():
	for card: Card in curr_cards: # 本轮保留、待恢复选卡交互的卡片。
		card.card_context = Card.CardContext.Selection
		## 卡牌冷却结束,可以点击
		card.set_card_cool_end()
		card.card_ready()
		if card.signal_card_use_end.is_connected(card_use_end):
			card.signal_card_use_end.disconnect(card_use_end)

## [param enabled] 为 true 时立即清空出战卡的剩余冷却，并重新检查费用与使用条件。
## 关闭时从下次用卡开始恢复正常计时。
func set_cheat_no_cooldown(enabled: bool) -> void:
	cheat_no_cooldown_enabled = enabled
	if not enabled:
		return
	for card: Card in curr_cards: # 只刷新已经进入战斗交互的卡牌。
		if card.card_context == Card.CardContext.Battle:
			card.set_card_cool_end()
			card.judge_sun_enough(sun_value)

## 按 [param enabled] 切换无限阳光，保留实际余额并立即刷新费用可用性。
func set_cheat_infinite_sun(enabled: bool) -> void:
	cheat_infinite_sun_enabled = enabled
	# 原计数器的位图字体只有数字，无限符号使用默认字体。
	var counter_font: Font = curr_sun_value.get_theme_default_font() if enabled else _sun_counter_font
	curr_sun_value.add_theme_font_override("font", counter_font)
	_refresh_sun_state()

## [param card] 成功使用后按当前开关结算阳光、冷却及冒险卡牌效果。
func card_use_end(card:Card):
	var paid_sun: int = card.claim_placement_payment(self) # 放置前已经预扣，成功只认领凭据。
	if paid_sun < 0:
		push_error("成功用卡缺少有效支付凭据")
		return
	if not cheat_no_cooldown_enabled:
		card.card_cool()
	_refresh_sun_state() # 种植已经改变前置地块，所有卡重新检查真实费用和资格。
	if AdventureCombatAccess.owns_combat(Global.game_para):
		var consumed_followup: bool = card.placement_consumed_followup() # 读取本次消费的标记；新奖励留给下一次种植。
		card.judge_sun_enough(sun_value)
		signal_card_committed.emit(card, consumed_followup, paid_sun)

## 按 [param uid] 查找当前战斗中的独立植物卡，找不到时返回 null。
func find_plant_card_by_uid(uid: String) -> Card:
	if uid.is_empty():
		return null
	# 冷却和费用收益归属实际出战卡，同种植物的其他卡不能代领。
	for card: Card in curr_cards:
		if is_instance_valid(card) and not card.is_queued_for_deletion() \
				and str(card.battle_card_data.get("uid", "")) == uid:
			return card
	return null

## 植物数量变化一帧后刷新植物紫卡价格，普通僵尸及僵王不查询植物计数。
func update_card_purple_sun_cost():
	await get_tree().process_frame
	# 本次仍在槽中的卡片。
	for card: Card in curr_cards:
		if card.card_reference.card_type != ResourceCardReference.CardType.Plant:
			continue
		# 紫卡的植物内容编号，用于查询本关同种植物数量。
		var plant_type: int = card.card_reference.content_id
		if card.is_purple_card:
			var count: int = int(Global.main_game.plant_cell_manager.curr_plant_num.get(plant_type, 0))
			card.set_sun_surcharge(50 * maxi(0, count))
			card.judge_sun_enough(sun_value)
