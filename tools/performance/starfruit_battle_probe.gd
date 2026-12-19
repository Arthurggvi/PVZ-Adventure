## 十星杨桃四转专项。与电能豌豆共用真实五列布阵、波次、结算和退出边界。
extends "res://tools/performance/electric_battle_probe.gd"


## 区分输出标记，避免用电能豌豆的报告代替杨桃。
func _mode() -> String:
	return "starfruit"


## 在装配完场景后重新对齐布阵种子，避免异步准备耗用的随机数改变陨星落点。
func _populate() -> void:
	seed(BATTLE_SEED)
	super._populate()


## 返回十星四转快照，每次种植均通过研究目录校验贯穿和流光的依赖。
func _profile() -> PlantSpawnProfile:
	var record := PlantCardInstance.new() # 每株独立出生。
	record.uid = "PC000030"
	record.plant_type = 30
	record.stars = 10
	var books := _selected_books() # 严格按一至四转传入。
	for index: int in 4: # 正式转职编号从一开始。
		record.set_promotion(index + 1, "promotion_starfruit_" + books[index])
	assert(AdventurePromotionCatalog.is_valid_chain(record))
	return PlantSpawnProfile.create(record.to_dict(), AdventureResearchBattleEffects.new())


## 在 [param cell] 创建真实杨桃，保留原生动画、蓄力、索敌和碰撞，返回已布阵的实例。
func _place_attacker(cell: PlantCell) -> Plant000Base:
	var plant := cell.create_plant(30, false, false, false, false, _profile(), PlantCell.PlacementOrigin.LevelSetup) # 走正式种植工厂。
	assert(plant is Plant030StarFruit)
	return plant


## 只统计进入弹道根的 [param child]，包含陨星炸开的红星，排除独立的特效节点。
func _on_shot(child: Node) -> void:
	if child is Bullet008Star:
		_shots += 1
