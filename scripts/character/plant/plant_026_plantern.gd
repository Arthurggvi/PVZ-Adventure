extends Plant000Base
class_name Plant026Plantern

## 灯罩配色在战场、卡面和图鉴间共用。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_plantern_promotion_art.gd")

## 随待机动画移动的灯罩精灵，提供局部照明的真实投光位置。
@onready var lantern_face: Sprite2D = $Body/BodyCorrect/Anim_face

## 只保存实际出战卡冻结的词条，不读后续库存变化。
var _promotion_rules: Dictionary = {}
## 战局共享运行时延迟加载，不为原版无转职路灯花增加静态依赖。
const PROMOTION_RUNTIME_PATH: String = "res://scripts/adventure/research/plantern_promotion_runtime.gd"

## 入树时从冻结卡片读取转数，原生待机继续控制灯罩与眨眼片。
func _ready() -> void:
	if plant_spawn_profile != null:
		PromotionArt.apply_to_body($Body/BodyCorrect, plant_spawn_profile.promotion_tier())
	super()

## [param event] 是本株冻结的转职事件；真形在进入战场前设置原生索敌门禁与血量下限。
func configure_promotion(event: Dictionary) -> void:
	_promotion_rules[str(event.kind)] = event.duplicate(true)
	if event.kind == "plantern_true_form":
		battle_hidden_from_zombies = true
		var hp := get_node(^"HpComponent") as HpComponentPlant # 出生前已有生命组件。
		hp.combat_minimum_hp = maxi(hp.combat_minimum_hp, int(event.minimum))

func ready_norm():
	super()
	_refresh_pot_reveal([])
	if not _promotion_rules.is_empty():
		_register_promotion_lamp.call_deferred()

## 种植事务完成后登记实际光源；战场共用一个暂停时钟。
func _register_promotion_lamp() -> void:
	var game: MainGameManager = Global.main_game # 必须是当前真实战局。
	if not is_instance_valid(game) or not is_inside_tree() or is_death or is_queued_for_deletion() or not game.is_ancestor_of(self):
		return
	var runtime: Node = game.get_node_or_null(^"PlanternPromotionRuntime") # 只有首次种植才构建。
	if runtime == null:
		var script: Script = load(PROMOTION_RUNTIME_PATH) as Script # 避免基础植物与灯光注册互相预载。
		runtime = script.new()
		runtime.name = &"PlanternPromotionRuntime"
		game.add_child(runtime)
	runtime.register_lamp(self, _promotion_rules)

## 移到 [param destination] 后，透视效果跟随新的相邻格。
func update_battle_cell(destination: PlantCell) -> void:
	var previous: Array[PlantCell] = plant_cell.get_plant_cell_surrounding() # 原照亮范围用于只撤销真正移出的罐子。
	super(destination)
	_refresh_pot_reveal(previous)

## 将 [param previous] 的照明登记移交到当前范围，重叠部分不重复触发罐子动画。
func _refresh_pot_reveal(previous: Array[PlantCell]) -> void:
	var nearby: Array[PlantCell] = plant_cell.get_plant_cell_surrounding() # 按当前棋盘拓扑取相邻格。
	for cell: PlantCell in previous: # 移出范围时只移除本株的照明来源。
		if cell not in nearby and is_instance_valid(cell.pot):
			cell.pot.erase_plant_can_look_pot(self)
	for cell: PlantCell in nearby: # 新照亮的罐子仍由原生入口控制透明状态。
		if is_instance_valid(cell.pot):
			cell.pot.add_plant_can_look_pot(self)
