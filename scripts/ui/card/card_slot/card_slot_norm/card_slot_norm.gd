## 普通卡槽负责选择、重选与预选，所有内容统一使用卡牌引用。
extends Control
class_name CardSlotNorm

## 拖放交互只在普通选卡页装配，不改变战斗按钮的用途。
const SelectionDrag = preload("res://scripts/ui/card/card_slot/card_slot_norm/card_selection_drag.gd")
## 冒险选卡板共用的植物预览卡。
const PromotionDetails = preload("res://scripts/ui/card/card_slot/card_slot_norm/card_promotion_details.gd")
## 与入场及续战共用资源计划，不持有第二份缓存。
const BattleResources = preload("res://scripts/ui/transitions/battle_resource_plan.gd")
## 备战短提示不参与选卡提交；天梯必要扣次说明随候选板显隐。
const PreparationGuide = preload("res://scripts/adventure/tutorial/battle_preparation_guide.gd")
## 仅真实确认成功且候选板已收起时，允许退役单轮备战页。
var _selection_committed := false
## 等待原生开局事务期间锁定选卡，防止重复提交或点击改变卡组。
var _confirming := false
var _committed_hidden := false

## 移动选卡时的临时挂载节点，防止卡片被原卡槽遮挡。
@onready var temporary_card: Control = $TemporaryCard
## 备选卡页面与返回容器的管理节点。
@onready var card_slot_candidate: CardSlotCandidate = $CardSlotCandidate
## 出战卡槽及阳光结算节点。
@onready var card_slot_battle: CardSlotBattle = $CardSlotBattle
## 当前选卡板的拖放层，普通点击时隐藏。
var _selection_drag: SelectionDrag
## 重排期间每张卡只接受最新的移动，避免快速选择或取消后的旧回调覆盖新归属。
var _selection_motion := CardSelectionMotion.new()
## 冒险模式的右侧植物预览；关卡收起选卡板时停止跟踪卡牌。
var _promotion_details: PromotionDetails
## 本场唯一备战提示节点，读取当前卡槽而不是上次保存的阵容。
var _preparation_guide: PreparationGuide

## 使用 [param game_para] 初始化槽位、候选点击信号和不可取消的预选卡。
## 冒险候选页可能分帧装配；必须等全部 UID 索引完成后才连接交互或恢复预选。
func init_card_slot_norm(game_para: ResourceLevelData) -> void:
	# 仅英文启动时绑定场景自带的固定文案，原版场景与动态状态保持不变。
	if Global.localization.get_locale() != "zh_CN":
		if get_node_or_null("CardSlotCandidate/CancalCardButton/Label") != null and get_node("CardSlotCandidate/CancalCardButton/Label").text == "取消已选卡片":
			get_node("CardSlotCandidate/CancalCardButton/Label").text = Global.localization.revision_text("scene.card_slot.card_slot_norm.CardSlotCandidate.CancalCardButton.Label.text", "取消已选卡片")
		if get_node_or_null("CardSlotCandidate/LastPageButton/Label") != null and get_node("CardSlotCandidate/LastPageButton/Label").text == "上一页":
			get_node("CardSlotCandidate/LastPageButton/Label").text = Global.localization.revision_text("scene.card_slot.card_slot_norm.CardSlotCandidate.LastPageButton.Label.text", "上一页")
		if get_node_or_null("CardSlotCandidate/NextPageButton/Label") != null and get_node("CardSlotCandidate/NextPageButton/Label").text == "下一页":
			get_node("CardSlotCandidate/NextPageButton/Label").text = Global.localization.revision_text("scene.card_slot.card_slot_norm.CardSlotCandidate.NextPageButton.Label.text", "下一页")
		if get_node_or_null("CardSlotCandidate/ReCardButton/Label") != null and get_node("CardSlotCandidate/ReCardButton/Label").text == "重选上次卡片":
			get_node("CardSlotCandidate/ReCardButton/Label").text = Global.localization.revision_text("scene.card_slot.card_slot_norm.CardSlotCandidate.ReCardButton.Label.text", "重选上次卡片")
		if get_node_or_null("CardSlotCandidate/AllImitaterCard/Panel/Label") != null and get_node("CardSlotCandidate/AllImitaterCard/Panel/Label").text == "选择种子来复制":
			get_node("CardSlotCandidate/AllImitaterCard/Panel/Label").text = Global.localization.revision_text("scene.card_slot.card_slot_norm.CardSlotCandidate.AllImitaterCard.Panel.Label.text", "选择种子来复制")
		if get_node_or_null("CardSlotCandidate/AllImitaterCard/Panel/ImitaterLastPageButton/Label") != null and get_node("CardSlotCandidate/AllImitaterCard/Panel/ImitaterLastPageButton/Label").text == "上一页":
			get_node("CardSlotCandidate/AllImitaterCard/Panel/ImitaterLastPageButton/Label").text = Global.localization.revision_text("scene.card_slot.card_slot_norm.CardSlotCandidate.AllImitaterCard.Panel.ImitaterLastPageButton.Label.text", "上一页")
		if get_node_or_null("CardSlotCandidate/AllImitaterCard/Panel/ImitaterNextPageButton/Label") != null and get_node("CardSlotCandidate/AllImitaterCard/Panel/ImitaterNextPageButton/Label").text == "下一页":
			get_node("CardSlotCandidate/AllImitaterCard/Panel/ImitaterNextPageButton/Label").text = Global.localization.revision_text("scene.card_slot.card_slot_norm.CardSlotCandidate.AllImitaterCard.Panel.ImitaterNextPageButton.Label.text", "下一页")
	if not card_slot_candidate.is_content_ready():
		await card_slot_candidate.content_ready
		if not is_inside_tree() or is_queued_for_deletion():
			return
	card_slot_battle.selected_card_limit = game_para.battle_policy.native_card_selection_limit() \
		if game_para.battle_policy != null else 0
	card_slot_battle.init_card_slot_battle(game_para.max_choosed_card_num, game_para.start_sun)
	# 手机上由长按显示完整技能，右侧只保留敌人预览和备战引导。
	if AdventureCombatAccess.owns_combat(game_para) and not Global.mobile.enabled:
		_promotion_details = PromotionDetails.new()
		_promotion_details.chooser = card_slot_candidate
		add_child(_promotion_details)
	_selection_drag = SelectionDrag.new(self)
	add_child(_selection_drag)
	for container: CardCandidateContainer in card_slot_candidate.get_all_candidates(): # 选入后同一按钮继续支持排序。
		container.card.signal_card_click.connect(_on_card_click)
		_selection_drag.bind_card(container.card)
	if not game_para.prechosen_cards.is_empty():
		init_pre_choosed_card(game_para.prechosen_cards)
	if AdventureCombatAccess.owns_combat(game_para):
		_preparation_guide = PreparationGuide.new()
		add_child(_preparation_guide)
		_preparation_guide.setup(self, game_para)

## 按上次出战顺序替换手选卡。先确定最终卡槽，再对差异播放一次移动动画。
func _on_re_card_button_pressed() -> void:
	if _selection_committed or not is_instance_valid(_selection_drag) or not _is_choosing() or _selection_drag.visible:
		return
	var candidates: Array[CardCandidateContainer] = [] # 只查当前候选索引，允许跨页，缺失项由卡栏过滤。
	if AdventureCombatAccess.owns_combat(Global.game_para):
		for uid: String in Global.global_game_state.adventure_state.selected_card_uids: # 同种卡按实例区分。
			candidates.append(card_slot_candidate.get_adventure_candidate(uid))
	else:
		Global.save_service.load_selected_cards()
		for reference: ResourceCardReference in Global.global_game_state.selected_cards: # 完整身份包含模仿标记。
			candidates.append(card_slot_candidate.get_candidate(reference))
	var previous: Array[Card] = card_slot_battle.curr_cards.duplicate() # 旧位置用于判定哪些卡需要退回或换位。
	if not card_slot_battle.restore_selection(candidates):
		return
	var cards: Array[Card] = card_slot_battle.curr_cards # 与快捷键共享的最终顺序。
	for card: Card in previous: # 先释放旧模仿者，再接纳可能不同的新模仿目标。
		if not cards.has(card):
			_return_card(card)
	for index: int in range(cards.size()): # 留在原位的卡沿用已有移动，不重启动画。
		var card: Card = cards[index] # 当前显示位的最终所属卡。
		if index < previous.size() and previous[index] == card:
			continue
		if not card.is_choosed_pre_card and card.card_reference.is_imitater:
			card.reparent(card_slot_candidate.card_imitater, false)
			card_slot_candidate.imitater_be_choosed()
		card.is_choosed_pre_card = true
		move_card_to(card, card_slot_battle.slot_at(index))
	SoundManager.play_other_SFX("tap")
	if is_instance_valid(_promotion_details):
		_promotion_details.remember_touch_choice(cards.back())
	if is_instance_valid(_preparation_guide):
		_preparation_guide.refresh()

## 倒序取消已选卡片；未连接点击信号的系统预选卡保持不变。
func _on_cancal_card_button_pressed() -> void:
	if _confirming:
		return
	# 倒序取消避免移动后改变后续索引。
	for index: int in range(card_slot_battle.curr_cards.size() - 1, -1, -1):
		card_slot_battle.curr_cards[index]._on_button_pressed()

## 开始游戏并保存独立的选卡引用，由 SaveService 统一序列化。
func _on_texture_button_pressed() -> void:
	if _confirming or _selection_committed:
		return
	if AdventureCombatAccess.owns_combat(Global.game_para):
		var level: ResourceLevelData = Global.game_para # 异步返回时不可启动另一局。
		var button: BaseButton = $CardSlotCandidate/TextureButton # 阻止连点，写入失败后保留本次选择。
		_confirming = true
		if is_instance_valid(_selection_drag):
			_selection_drag.cancel_drag()
		button.disabled = true
		var accepted: bool = await AdventureCombatAccess.confirm_cards(level, card_slot_battle.curr_cards)
		if not is_inside_tree() or is_queued_for_deletion() or level != Global.game_para:
			return
		_confirming = false
		button.disabled = false
		if not accepted:
			SoundManager.play_other_SFX("buzzer")
			return
		Global.mobile.confirm()
		_selection_committed = Global.game_para.game_round == 1
		if is_instance_valid(_preparation_guide):
			_preparation_guide.set_open(false)
		EventBus.push_event("card_slot_norm_start_game")
		return
	EventBus.push_event("card_slot_norm_start_game")
	Global.global_game_state.selected_cards.clear()
	# 保存引用副本，避免运行中的卡片修改影响持久化身份。
	for card: Card in card_slot_battle.curr_cards:
		Global.global_game_state.selected_cards.append(card.card_reference.copy_reference())
	Global.save_service.save_selected_cards()

## 按 [param references] 的顺序创建不可取消的预选卡；无效或未注册的出战引用不会进入卡槽。
func init_pre_choosed_card(references: Array[ResourceCardReference]) -> void:
	CardPreselectedSetup.populate(card_slot_battle, card_slot_candidate, references, pre_choosed_card)
	card_disconnect_click_in_choose()

## 返回当前是否处于开局选卡或下一轮重选阶段。
func _is_choosing() -> bool:
	if _confirming:
		return false
	return Global.main_game.main_game_progress == MainGameManager.E_MainGameProgress.CHOOSE_CARD \
		or Global.main_game.main_game_progress == MainGameManager.E_MainGameProgress.RE_CHOOSE_CARD

## 单击 [param card] 时追加或取消选卡；拖动中忽略数字快捷键，避免改变源卡归属。
func _on_card_click(card: Card) -> void:
	if Global.mobile.enabled and card_slot_candidate.reading_card == card:
		return
	if not _is_choosing() or _selection_drag.visible or not AllCards.is_battle_card(card.card_reference):
		return
	if not card.is_choosed_pre_card:
		place_card(card)
		return
	var previous: int = card_slot_battle.remove_card(card) # 从移走的位置开始补齐后续槽位。
	if previous < 0:
		return
	SoundManager.play_other_SFX("tap")
	for index: int in range(previous, card_slot_battle.curr_cards.size()): # 移除点之前的卡保持不动。
		move_card_to(card_slot_battle.curr_cards[index], card_slot_battle.slot_at(index))
	_return_card(card)
	if is_instance_valid(_preparation_guide):
		_preparation_guide.refresh()

## 立即解除 [param card] 的选中状态。模仿者入口随逻辑卡槽解锁，旧动画不能解锁后来选入的卡。
func _return_card(card: Card) -> void:
	card.is_choosed_pre_card = false
	if card.card_reference.is_imitater:
		card_slot_candidate.imitater_be_choosed_cancel()
		if await move_card_to(card, card_slot_candidate.card_imitater):
			card.reparent(card.card_candidate_container, false)
	else:
		move_card_to(card, card.card_candidate_container)

## 单击时 [param index] 为 -1，将 [param card] 追加到末尾。拖放时使用已校验的最终下标，
## 从 [param origin] 指定的预览左上角接续动画。只移动受影响的区间，保留快捷键共享的数组。
func place_card(card: Card, index: int = -1, origin: Vector2 = Vector2.ZERO) -> void:
	if _confirming:
		return
	var cards: Array[Card] = card_slot_battle.curr_cards # 同一数组供确认阵容、快捷键和战斗使用。
	var previous: int = cards.find(card) # 新选卡先按原有规则入栏，再移到目标位置。
	var is_new: bool = previous < 0 # 已选卡重排不重复计费或切换模仿者状态。
	var imitate: bool = card.card_reference.is_imitater # 只有新选模仿卡需要关闭弹层。
	if is_new:
		if imitate and card_slot_candidate.card_imitater.is_be_choosed_imitater:
			return
		if card_slot_battle.append_card(card) == null:
			SoundManager.play_other_SFX("buzzer")
			if imitate:
				card_slot_candidate.imitater_card_slot_disappear()
			return
		card.is_choosed_pre_card = true
		previous = cards.size() - 1
		if imitate and index < 0:
			card.reparent(card_slot_candidate.card_imitater, false)
	elif index < 0 or previous == index:
		return
	SoundManager.play_other_SFX("tap")
	if index < 0:
		index = previous
	else:
		card.global_position = origin
	if previous != index:
		cards.remove_at(previous)
		cards.insert(index, card)
	for affected: int in range(mini(previous, index), maxi(previous, index) + 1): # 仅新选卡需要滚动窗口。
		move_card_to(cards[affected], card_slot_battle.slot_at(affected), is_new and affected == index)
	if is_new and imitate:
		card_slot_candidate.imitater_be_choosed()
	if is_new and _promotion_details != null:
		_promotion_details.remember_touch_choice(card)
	if is_instance_valid(_preparation_guide):
		_preparation_guide.refresh()

## 将 [param card] 动画移动到 [param target_parent]；[param reveal_target] 只为新选中的卡滚动视野。
## 先等待动态显示位布局，移动期间暂停按钮交互，动画仍为 0.2 秒。
func move_card_to(card: Card, target_parent: Control, reveal_target: bool = false) -> bool:
	var moved: bool = await _selection_motion.move(self, card, target_parent, temporary_card, card_slot_battle, reveal_target)
	_release_committed_candidates() # 快速确认时由最后一项真实移动触发释放。
	return moved

## 预选卡不连接选择处理；如存在已连接处理则解除，保持不可取消。
func card_disconnect_click_in_choose() -> void:
	# 系统预选卡不会恢复为候选卡。
	for card: Card in card_slot_battle.curr_cards:
		if card.signal_card_click.is_connected(_on_card_click):
			card.signal_card_click.disconnect(_on_card_click)

## 将 [param card] 挂到 [param target_parent]；罐子模式仍保留原有零冷却规则。
func pre_choosed_card(card: Card, target_parent: Control) -> void:
	target_parent.add_child(card)
	card.position = Vector2.ZERO
	if Global.main_game.game_para.is_pot_mode:
		match card.card_reference.card_type:
			ResourceCardReference.CardType.Plant:
				if Global.global_read_data.zero_cd_plnat_card_type_on_pot_mode.has(card.card_reference.content_id):
					card.card_change_cool_time(0)
			ResourceCardReference.CardType.Zombie:
				card.card_change_cool_time(0)

## 根据 [param is_appeal] 同步选卡占位和候选板开合，等待原有 0.2 秒移动完成。
func move_card_slot_candidate(is_appeal: bool) -> void:
	if not is_appeal and is_instance_valid(_selection_drag):
		_selection_drag.cancel_drag()
	card_slot_battle.set_selection_open(is_appeal)
	if is_instance_valid(_preparation_guide):
		_preparation_guide.set_open(is_appeal)
	if _promotion_details != null:
		_promotion_details.set_tracking_enabled(is_appeal)
	# 候选卡槽位移动画。
	var tween: Tween = create_tween()
	tween.tween_property(card_slot_candidate, "position", Vector2(0, 89.0) if is_appeal else Vector2(0, 615.0), 0.2)
	await tween.finished
	if is_appeal and is_instance_valid(_preparation_guide):
		_preparation_guide.refresh.call_deferred() # 等原生流程正式进入选卡状态，再定位已经展开的控件。
	if not is_appeal and _selection_committed:
		_committed_hidden = true
		_release_committed_candidates()

## 只有选卡成功、离场动画完成且没有在途重挂时才撤销候选所有权。
func _release_committed_candidates() -> void:
	if not _committed_hidden or not _selection_motion.is_idle() or not is_inside_tree() or is_queued_for_deletion():
		return
	if not is_instance_valid(Global.main_game) or not Global.main_game.is_ancestor_of(self):
		return
	if card_slot_candidate.release_committed_pages(card_slot_battle.curr_cards):
		BattleResources.commit_selection(Global.main_game, card_slot_battle.curr_cards)

## 根据 [param is_appeal] 移动出战卡槽；[param appeal_time] 是动画耗时，单位秒。
func move_card_slot_battle(is_appeal: bool, appeal_time: float = 0.2) -> void:
	# 出战卡槽位移动画。
	var tween: Tween = create_tween()
	tween.tween_property(card_slot_battle, "position", Vector2(0, 0) if is_appeal else Vector2(0, -100.0), appeal_time)
	await tween.finished

