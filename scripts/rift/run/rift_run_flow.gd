## Run 唯一流转规则；场景只发出事实与用户选择，不直接修改经济或房间编号。
extends RefCounted
class_name RiftRunFlow

## [param state] 仓库事务候选，[param id] 含卡种的冻结候选身份。只发放所选卡，第二轮提交成功后装弹并进入路线。
static func choose_starter(state: RiftRunState, id: String) -> bool:
	if not state.is_starter_draft():
		return false
	for offer: Dictionary in state.data.starter_offers: # 刷新界面前的旧按钮不能命中另一轮。
		if id != RiftStartProfile.offer_id(offer):
			continue
		if state.data.phase == RiftRunState.START_BASE:
			var loot: RiftLootProfile = state.progression_profile("starter").loot_for(state.build.catalog) # 仍在首层首房的开局阶段。
			var next_offers: Array[Dictionary] = state.rules.start_profile.offers(state.build.catalog, loot, int(state.data.seed), str(offer.definition)) # 依所选基座的容量冻结弹药候选。
			if next_offers.is_empty() or RiftCommerceInventory.grant(state.build, offer).is_empty():
				return false
			state.data.phase = RiftRunState.START_PROJECTILE
			state.data["starter_offers"] = next_offers
			return true
		var base: String = state.build.base_ids()[0] # 第一轮唯一入账的基座。
		var projectile: String = RiftCommerceInventory.grant(state.build, offer) # 入账的是界面上展示的实例。
		if projectile.is_empty() or not state.build.try_equip(base, 0, projectile):
			return false # 候选整体由仓库丢弃，保留原选择。
		state.data.erase("starter_offers")
		state.data.phase = RiftRunState.ROUTE
		state.refresh_route()
		return true
	return false

## [param state] 当前候选；[param id] 必须是已冻结的路线之一。
static func select_room(state: RiftRunState, id: String) -> bool:
	if state.data.phase != RiftRunState.ROUTE or not id in state.data.route:
		return false
	if not RiftEventJourney.choose_branch(state,id):
		return false
	if id==RiftEventJourney.FORWARD:
		return true
	state.data.selected = id
	state.data.phase = RiftRunState.ROOM
	state.data.used_actions = []
	return RiftCommerceFlow.enter(state) and RiftEventFlow.enter(state)

## [param uid]、[param slot]、[param projectile] 装配请求；房间外与战中共用同一构筑事务。
static func equip(state: RiftRunState, uid: String, slot: int, projectile: String) -> bool:
	return not state.is_starter_draft() and state.data.phase != RiftRunState.FINISHED and not RiftCommerceFlow.pending(state) and not RiftEventFlow.active(state) and state.build.try_equip(uid, slot, projectile)

## [param id] 已配置房间行动；[param args] 仅由用户选择 UID/书目索引。
static func room_action(state: RiftRunState, id: String, args: Dictionary) -> bool:
	if state.data.phase != RiftRunState.ROOM:
		return false
	if RiftEventFlow.active(state):
		return RiftEventFlow.apply(state,id,args)
	if RiftCommerceFlow.active(state):
		return RiftCommerceFlow.apply(state,id,args) # 仍由唯一Run仓库CAS提交。
	var room: Dictionary = state.room_definition() # 房间权限为当前已冻结选择。
	var kind: String = str(room.get("kind", "")) # 战斗不允许买卖或附魔。
	if RiftRunRules.is_combat(kind) or not id in room.get("actions", []) or id in state.data.used_actions:
		return false
	var scope: String=action_scope(state,id) # 报价和奖励同一用途。
	if not RiftRoomTransactions.apply(state, kind, state.rules.actions[id], args, scope):
		return false
	state.data.used_actions.append(id)
	if kind == "event":
		_complete_room(state)
	return true

## 商店及铁匠完成后主动离开；事件必须提交其中一个选择。
static func leave_room(state: RiftRunState) -> bool:
	if state.data.phase != RiftRunState.ROOM or not state.rules.kind_of(state.data.selected) in ["shop", "blacksmith"] or RiftCommerceFlow.pending(state):
		return false
	_complete_room(state)
	return true

## [param victory] 来自唯一战斗结算锁；[param battle_build] 真实战后构筑（不含物理阵容）。
## [param affix_sun] 局内收益，[param classic_rewards] 原有战后奖励，[param facts] 新版真实统计。[param receipt] 仅观察真实入账。普通战败扣一次容错；Boss失败终止。
static func settle_battle(state: RiftRunState, victory: bool, battle_build: Dictionary, affix_sun: int = 0, classic_rewards: Dictionary = {}, facts: Dictionary = {}, receipt: RiftBattleReceipt = null,allow_rewind: bool=true) -> bool:
	var boss: bool = state.data.phase == RiftRunState.BOSS and state.rules.cycle != null # 强制额外战斗，不走普通房间选择。
	if not boss and (state.data.phase != RiftRunState.ROOM or not RiftRunRules.is_combat(state.rules.kind_of(state.data.selected))):
		return false
	var updated: RiftBuildState = RiftBuildCodec.decode(state.rules.build_catalog, battle_build) # 只接受合法战后构筑。
	if updated == null or not updated.formation().is_empty() or updated.capacity_limit != state.build.capacity_limit:
		return false
	if updated.inventory.to_dict() != state.build.inventory.to_dict():
		return false # 本阶段战斗只能修改装配，不能自行发卡、附魔、升星或增加容量。
	if affix_sun < 0 or affix_sun > (RiftClassicRewards.death_sun_bound(state.build)+RiftBaseAdapter.income_bound(state.build)) or not RiftClassicRewards.valid(state,classic_rewards) or (not victory and (affix_sun!=0 or not classic_rewards.is_empty())):
		return false # 只接纳合法的真实卡牌死亡及复生收益。
	if RiftEventJourney.pending_rewind(state):
		return false
	if allow_rewind and not victory and not boss and RiftEventJourney.can_rewind(state):
		state.build=updated
		if receipt!=null:
			receipt.begin(state,false,false)
		return RiftEventJourney.hold_defeat(state,facts)
	if not RiftRunStatistics.battle(state,victory,boss,facts):
		return false # 统计随真实战果提交。
	state.build = updated
	if receipt != null:
		receipt.begin(state, victory, boss)
	if victory:
		RiftClassicRewards.apply(state,classic_rewards) # 先按战前阳光计算利息，再加基础收益。
		if receipt != null:
			receipt.after_classic(state, classic_rewards)
		var room: Dictionary = state.room_definition() # 结算与入场使用同一已冻结进度。
		var profile: RiftProgressionProfile = state.progression_profile(str(room.kind)) # 各领域独立解析。
		state.data.sun = int(state.data.sun) + profile.growth.clear_sun + int(state.data.bonus_sun) + affix_sun
		state.data.xp = int(state.data.xp) + profile.growth.reward_xp(int(room.xp))
		if receipt != null:
			receipt.after_room_reward(state, affix_sun)
		var scope: String = "victory:%d:%d:%s" % [int(state.data.floor),int(state.data.room),str(state.data.selected) if not boss else str(state.data.boss_id)] # 同一已提交房间胜利才有奖励资格。
		if not RiftRewardBundle.apply(state,profile.growth.victory_rewards,scope,str(room.kind)):
			return false # 整个候选事务由仓库拒绝，不发部分奖励。
		if receipt != null:
			receipt.after_bundle(state)
		RiftEventContracts.settle(state,true,boss)
		RiftEventRunPerks.settle(state,boss)
		state.data.wins = int(state.data.wins) + 1
		if boss:
			state.data.boss_wins = int(state.data.boss_wins) + 1
		_complete_room(state)
	elif boss:
		RiftCycleFlow.finish(state, "boss_defeat") # Boss 失败立即终止，不用普通容错换重试。
	else:
		RiftEventContracts.settle(state,false,false)
		RiftEventRunPerks.settle(state,false)
		state.data.losses = int(state.data.losses) + 1
		state.data.lives = int(state.data.lives) - 1
		if int(state.data.lives) <= 0:
			RiftCycleFlow.finish(state, "no_lives")
		elif state.rules.loss_resolution == "advance":
			state.after_room() # 由显式内容契约决定是否推进。
	return true

## [param id] 必须是已冻结的等级奖励之一，每个等级仅领取一次。
static func choose_level(state: RiftRunState, id: String) -> bool:
	if state.data.phase != RiftRunState.LEVEL or not id in state.data.level_offers or not state.has_level():
		return false
	var next_level: int = int(state.data.level) + 1 # 即将领取的等级。
	if not RiftRoomTransactions.apply(state, "level", state.rules.level_rewards[id], {}, "level:%d:%s" % [next_level, id]):
		return false
	if state.rules.level_curve!=null:
		state.build.capacity_limit+=state.rules.level_curve.capacity_gain(next_level)
	state.data.level = next_level
	if state.has_level():
		state.data.level_offers = RiftOfferGenerator.levels(state.rules,int(state.data.seed),next_level+1,int(state.data.bonus_sun))
	else:
		state.advance_room()
	return true

## 普通房间完成次数与战斗获胜次数分开；非战斗基础收益暂不擅自发放。
static func _complete_room(state: RiftRunState) -> void:
	state.data.cleared = int(state.data.cleared) + 1
	state.after_room()

## [param state] 已提交房间，[param id] 动作身份；统一报价与奖励用途。
static func action_scope(state: RiftRunState,id: String) -> String:
	return "room:%d:%d:%s:%s"%[int(state.data.floor),int(state.data.room),state.data.selected,id]

## [param state] 仓库事务中的活动检查点。按已入账成绩结算，清除未完成的房间操作和待选奖励。
static func retire(state: RiftRunState) -> bool:
	if not can_retire(state):
		return false
	RiftCycleFlow.finish(state,"retired")
	return true

## [param state] 已解码的检查点。只要本局仍在进行并支持结算，就可以主动结束。
static func can_retire(state: RiftRunState) -> bool:
	return state!=null and state.rules.settlement!=null and state.data.phase!=RiftRunState.FINISHED and not RiftEventJourney.pending_rewind(state)
