## Global adventure toolbar metadata; no parallel player progress or saved UI flags.
extends RefCounted
class_name AdventureToolbarFeatures

## 家园和百货都读取戴夫礼包的持久化开放记录。
const Progress := preload("res://scripts/adventure/tutorial/tutorial_progress.gd")

const ENTRIES: Array[Dictionary] = [
	{"id": "player", "label": "玩家", "asset": "icon_player.png"},
	{"id": "map", "label": "地图", "asset": "icon_map.png"},
	{"id": "inventory", "label": "背包", "asset": "icon_inventory.png"},
	{"id": "quests", "label": "任务", "asset": "icon_quests.png"},
	{"id": "research", "label": "研究室", "asset": "icon_research.png"},
	{"id": "almanac", "label": "图鉴", "asset": "icon_deck.png"},
	{"id": "settings", "label": "设置", "asset": "icon_settings.png"},
]

## 告示栏和试炼结算共用的大厅路径，交由 SceneTransition 加载。
const DAILY_TRIAL_LOBBY := "res://scenes/daily_trial/daily_trial_lobby.tscn"

## 只由场景建筑提供的入口，参与同一权限门面但不重复占用底部工具栏。
const SCENE_FEATURES: Array[String] = ["library", "shop", "daily_trial", "home", "furniture_market"]

## Only existing, selected user profiles may open the canonical adventure entrance.
static func can_open_map() -> bool:
	if Global.user_manager == null or Global.global_game_state == null:
		return false
	var name: String = Global.user_manager.curr_user_name
	return not name.is_empty() and Global.user_manager.all_user_name.has(name) \
		and Global.global_game_state.adventure_state != null and Global.save_service.is_current_profile_loaded()

## 档案已结算神殿普通，或旧档已保存过悬赏。入口不读取首领资源。
static func can_open_daily_trial() -> bool:
	if Global.save_service == null \
			or not Global.save_service.is_current_profile_loaded():
		return false
	var wallet: GlobalGameState = Global.global_game_state # 与试炼大厅共用的当前档案。
	var offer: Variant = wallet.daily_trial_checkpoint.get("offer") # 未写过悬赏的旧档可能没有此字段。
	return AdventureStageCatalog.is_cleared(wallet.adventure_state, AdventureStageRegistry.EDGAR_TEMPLE_ID, StagePhaseDefinition.Kind.NORMAL) \
		or (offer is Dictionary and DailyTrialCheckpoint.valid_offer(offer))

## 对白开放家园；礼包经济事务在家园入口独立重试。
static func can_open_home() -> bool:
	if Global.save_service == null or not Global.save_service.is_current_profile_loaded() or Global.global_game_state == null:
		return false
	var state: AdventureState = Global.global_game_state.adventure_state # 每次都读取当前玩家的开放记录。
	return Progress.story_resolved(state, Progress.HOME_OPENING)

## 查询 [param feature_id] 是否为工具栏或建筑支持的功能。
static func is_known(feature_id: String) -> bool:
	if feature_id in SCENE_FEATURES:
		return true
	for entry: Dictionary in ENTRIES:
		if entry.id == feature_id:
			return true
	return false
