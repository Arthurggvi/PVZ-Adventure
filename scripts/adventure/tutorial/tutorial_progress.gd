## 各教学共享玩家档案事务，不修改玩法状态。
extends RefCounted

## 地图剧情与玩法提示沿用同一个档案域，不需要升级存档结构。
const EDGAR_ESCAPE := "edgar_escape"
const WONDERLAND_ARRIVAL := "wonderland_arrival"
const TELEPORTER_ACCIDENT := "teleporter_accident"
const SAIL_TO_WONDERLAND := "guide_sail_to_wonderland"
const WONDERLAND_QUEST := "guide_wonderland_quest"
const SAIL_TO_RIFT := "guide_sail_to_rift"
const DAILY_TRIAL := "guide_daily_trial"
## 天梯邀请函听完后开放入口；航海图提示可随时收起。
const LADDER_INVITATION := "ladder_invitation"
const SAIL_TO_LADDER := "guide_ladder_intro"
## 天梯页面三步阅读状态，不与航海图导航提示混用。
const LADDER_PAGE_GUIDE := "guide_ladder_page"
## 仅由神殿终末胜利事务写入，用于区分已结算的真击杀与快捷通关。
const DOCTOR_DEFEATED := "temple_doctor_defeated"
## 旧版的组合标记保留为历史收据，不再用于新剧情写入。
const HOME_OPENING := "home_opening"
## 新版对白完成与物品交付是两个独立的持久事实。
const HOME_DIALOGUE_COMPLETE := "home_opening_dialogue_complete"
const HOME_GIFT_GRANTED := "home_opening_gift_granted"
## 旧版实际探索大陆但未播放航线前情的兼容资格；不伪造博士击败或对白完成。
const LEGACY_WONDERLAND_ROUTE := "legacy_wonderland_route"
## 由实际浇水事务登记，用于限领首次浇水机会并交接百货引导。
const HOME_FIRST_WATER := "home_first_water"
## 去滨海城镇找家园的提醒；抵达家园后由屋内说明接手。
const HOME_VISIT_GUIDE := "guide_home_visit"
## 家园内摆放、播种及浇水提示是否已收起。
const HOME_SETUP_GUIDE := "guide_home_setup"
## 百货引导是否已收起，或已在看过每日货架后关闭窗口。
const HOME_MARKET_GUIDE := "guide_home_market"

## 剧情与玩法的完成记录，由对应的对白或玩法事务保存。
const ALLOWED_STEPS := [
	EDGAR_ESCAPE, WONDERLAND_ARRIVAL, TELEPORTER_ACCIDENT, LADDER_INVITATION,
	"quest_notice", "research_dave", "library_tour", "shop_dave",
	"character_skill_desktop", "character_skill_mobile",
	HOME_OPENING, HOME_DIALOGUE_COMPLETE, HOME_GIFT_GRANTED, HOME_FIRST_WATER, LEGACY_WONDERLAND_ROUTE,
]
const RIFT_STEPS := [
	"rift_skip", "rift_lobby", "rift_base", "rift_ammo", "rift_route",
	"rift_bag", "rift_inventory", "rift_equip", "rift_shop", "rift_forge",
	"rift_event", "rift_level", "rift_trial", "rift_trial_two", "rift_contracts",
	"rift_elite", "rift_boss", "rift_theme", "rift_deploy", "rift_start",
	"rift_ash", "rift_victory", "rift_defeat", "rift_final",
	"rift_rewind",
]
## 冒险短提示独立登记；关闭说明不会伪造任何操作或任务证据。
const JOURNEY_STEPS := [
	SAIL_TO_WONDERLAND, WONDERLAND_QUEST, SAIL_TO_RIFT, DAILY_TRIAL, SAIL_TO_LADDER, LADDER_PAGE_GUIDE,
	"adventure_guides_disabled", "guide_first_reward", "guide_library_intro",
	"guide_craft", "guide_craft_ready", "guide_enhance", "guide_enhance_risk", "guide_promotion",
	"guide_library_today", "guide_library_convert", "guide_library_synthesize",
	"guide_equipment", "guide_outfit", "guide_character",
	"guide_start_cards", "guide_start_wallnut", "guide_water_prepare", "guide_water_select",
	"guide_water", "guide_church", "guide_snow", "guide_airship", "guide_mushroom", "guide_school",
	"guide_night", "guide_start_sunflower", "guide_start_wallnut_placed", "guide_church_remains",
	"guide_church_blocked", "guide_mushroom_infection",
	HOME_VISIT_GUIDE, HOME_SETUP_GUIDE, HOME_MARKET_GUIDE,
]

## 历史航线的前情可以明确豁免，但原始对白标记始终保留真实语义。
static func story_resolved(state: AdventureState, step: String) -> bool:
	if state == null:
		return false
	if step == HOME_OPENING:
		return state.tutorial_steps.get(HOME_DIALOGUE_COMPLETE, false) or state.tutorial_steps.get(HOME_OPENING, false)
	if state.tutorial_steps.get(step, false):
		return true
	return step in [EDGAR_ESCAPE, WONDERLAND_ARRIVAL] and state.tutorial_steps.get(LEGACY_WONDERLAND_ROUTE, false) \
		and AdventureStageCatalog.has_wonderland_progress(state)

## 业务里程碑和对白、礼包完成均为独立查询。
static func home_eligible(state: AdventureState) -> bool:
	return AdventureStageCatalog.is_cleared(state, AdventureStageCatalog.LAWN_ID, StagePhaseDefinition.Kind.NORMAL)

static func home_opening_pending(state: AdventureState) -> bool:
	return home_eligible(state) and not story_resolved(state, HOME_OPENING)

static func home_gift_granted(state: AdventureState) -> bool:
	return state != null and (state.tutorial_steps.get(HOME_OPENING, false) or state.tutorial_steps.get(HOME_GIFT_GRANTED, false))

## 只保存当前对白的真实完成事实，不冒充旧版组合收据。
static func complete_story(state: AdventureState, wallet: GlobalGameState, persist: Callable, step: String) -> bool:
	return mark_step(state, wallet, persist, HOME_DIALOGUE_COMPLETE if step == HOME_OPENING else step)

## [param state] 必须已结算神殿终末。旧档只有原始通关记录，终末的必杀契约可作历史依据。
static func temple_doctor_defeated(state: AdventureState) -> bool:
	return AdventureStageCatalog.temple_doctor_defeated(state)

## 保存一个已完成的节点，失败时还原内存档案。
static func mark_step(state: AdventureState, wallet: GlobalGameState, persist: Callable, step: String) -> bool:
	return update_steps(state, wallet, persist, {step: true})

## 同一次档案事务内更新多个已登记节点；关闭或重置教学不动其他字段。
static func update_steps(state: AdventureState, wallet: GlobalGameState, persist: Callable, steps: Dictionary) -> bool:
	if state == null or wallet == null or wallet.adventure_state != state or not persist.is_valid():
		return false
	for step in steps:
		if not step is String or (step not in ALLOWED_STEPS and step not in RIFT_STEPS and step not in JOURNEY_STEPS) or not steps[step] is bool:
			return false
	var before: Dictionary = state.tutorial_steps.duplicate()
	for step in steps:
		if steps[step]:
			state.tutorial_steps[step] = true
		else:
			state.tutorial_steps.erase(step)
	if state.tutorial_steps == before:
		return true
	if persist.call() != true:
		state.tutorial_steps.assign(before)
		return false
	return true
