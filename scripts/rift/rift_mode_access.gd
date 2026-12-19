## 正式乱流的轻量入口许可；地图导航不因此加载构筑、战斗或UI资源。
extends RefCounted
class_name RiftModeAccess

## 正式玩法的统一显示名，供任务入口和解锁提示使用。
const DISPLAY_NAME := "时空乱流"
## 原教学域中的一次性传送事故。
const Progress = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")

## 正式模式场景与唯一内容配置。
const SCENE: String="res://scenes/rift/rift_lobby.tscn"
## 同一壳的游玩态，战斗直接返回路线。
const PLAY_SCENE: String="res://scenes/rift/rift_run.tscn"
const RULES: String="res://resources/rift/run_v1.tres"
const PAPER: String="res://assets/adventure/destination_picker/v1_2/art/paper/map_paper_blank.png"
## 从任何地图入口返回统一城镇，不保存来源节点。
const TOWN: String="res://scenes/main/01StartMenuCoastal.tscn"

## 检查正式模式的必需资源，避免资源损坏时暴露死入口。
static func has_content() -> bool:
	return ResourceLoader.exists(SCENE,"PackedScene") and ResourceLoader.exists(PLAY_SCENE,"PackedScene") and ResourceLoader.exists(RULES,"Resource")

## 当前已加载档案的正式入口；航海图、任务导航和模式根场景均经过该许可。
static func available() -> bool:
	return Global.save_service != null and Global.save_service.is_current_profile_loaded() \
		and is_unlocked(Global.global_game_state.adventure_state)

## [param state] 完成事故后才开放；已保存的正式旧局和已接管的旧内容仍可继续。
static func is_unlocked(state: AdventureState) -> bool:
	# 无解锁证据时不做文件查询。所有实际开放路径仍核对三项必需资源。
	if state == null:
		return false
	if state.tutorial_steps.get(Progress.TELEPORTER_ACCIDENT, false) or state.quests.facts.get("rift_layer", false):
		return has_content()
	var wallet: GlobalGameState = Global.global_game_state # 只允许同一档案的主存档提供兼容证据。
	return wallet != null and wallet.adventure_state == state and _has_prior_run(wallet.rift_checkpoint) and has_content()

## [param checkpoint] 为已校验的纯值存档。正式域、旧活动局和已结算记录均可恢复旧资格。
static func _has_prior_run(checkpoint: Dictionary) -> bool:
	var formal: Variant = checkpoint.get(RiftRunStorage.PRODUCTION, {}) # 正式模式曾经写入的领域。
	var ledger: Variant = checkpoint.get(RiftDailyRewardLedger.KEY, {}) # 不依赖活动局仍然存在。
	var legacy: Variant = checkpoint.get(RiftRunStorage.DEVELOPMENT, {}) # 只接管已批准的旧内容。
	var prior_formal: bool = checkpoint.has(RiftRunStorage.PRODUCTION) and (not formal is Dictionary or not formal.is_empty())
	if prior_formal or (ledger is Dictionary and PlantCardInstance.is_positive_integer(ledger.get("total_runs"))) or RiftRunStorage.has_recovered_formal(checkpoint):
		return true
	if not legacy is Dictionary:
		return false
	var runs: Variant = legacy.get("runs_by_content", {}) # 旧多版本快照。
	var active: Variant = legacy.get("active_run", {}) # 更早的单活动局快照。
	return (runs is Dictionary and runs.has(RiftRunStorage.PROMOTED_ID)) \
		or (active is Dictionary and active.get("content_id") == RiftRunStorage.PROMOTED_ID)

## 与原生切场队列共享正式桌面的按需资源清单。
static func dependencies() -> PackedStringArray:
	var paths:=PackedStringArray([RULES])
	var background: String="res://assets/rift/ui/launch/background.webp"
	if ResourceLoader.exists(background,"Texture2D"): paths.append(background)
	return paths
