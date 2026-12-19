extends Plant000Base
class_name Plant028Blover

## 本株的吹风动作实际生效时通知战场。种下后提前退场不会发出，联动与原生驱雾共用一帧。
signal wind_started

## 原生待机和吹风动画共用的转职叶片配色。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_blover_promotion_art.gd")
const Cast = preload("res://scripts/adventure/research/adventure_blover_cast.gd")
var _promotion_rules: Dictionary[String, Dictionary] = {}

## 研究出生事务注入独立冻结词条，不读取运行中的库存。
func configure_promotion(event: Dictionary) -> void:
	_promotion_rules[str(event.kind)] = event.duplicate(true)

## 只有正式出战并响应吹散种子的植株加入此组。
const SEED_WIND_RECIPIENTS: StringName = &"blover_seed_recipients"
## 同一次三叶草吹风最多吹散两株蒲公英的绒球。
const MAX_SEED_RECIPIENTS: int = 2
## 三叶草从种下到退场的时长，单位为战斗秒。
@export var blover_time:float = 2.0

## 已经到达过吹风动作帧，防止重复触发作用。
var is_blow_away_once:=false

## 从出战快照读取转数，叶片原有的动画轨道随后照常运行。
func _ready() -> void:
	if plant_spawn_profile != null:
		PromotionArt.apply_to_body($Body/BodyCorrect, plant_spawn_profile.promotion_tier())
	super()

## 在正常出战中沿用一次性植株的退场延迟。
func ready_norm():
	super()
	await get_tree().create_timer(blover_time, false).timeout
	hp_component.Hp_loss_death()

## 在动画的吹风帧同步驱散迷雾、吹退僵尸并触发种子联动。
func blow_away_fog():
	if is_blow_away_once:
		return
	is_blow_away_once = true
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(self):
		return
	if is_instance_valid(game.background_manager.fog):
		game.background_manager.fog.be_flow_away()

	wind_started.emit()
	Cast.perform(self, _promotion_rules)
	_blow_dandelion_seeds()

## 与原本吹散雾和吹退僵尸使用同一吹风帧。已吹秃或暂停的植株不占名额。
func _blow_dandelion_seeds() -> void:
	var game: MainGameManager = Global.main_game # 只影响这张棋盘上的植物。
	if not is_instance_valid(game) or not game.is_ancestor_of(self):
		return
	var recipients: Array[Node] = get_tree().get_nodes_in_group(SEED_WIND_RECIPIENTS) # 只枚举本类联动目标，不遍历棋盘。
	recipients.shuffle()
	var affected: int = 0 # 实际成功开始吹散的植株数量。
	for plant: Node in recipients: # 失效对象和其他预览场景直接跳过。
		if not is_instance_valid(plant) or not game.is_ancestor_of(plant):
			continue
		if plant.call(&"start_blover_seed_burst", game):
			affected += 1
			if affected >= MAX_SEED_RECIPIENTS:
				return

