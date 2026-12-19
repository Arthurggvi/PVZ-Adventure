## 约翰技能只读取正式战局、原生占格和注册实体；不维护第二份战场名单。
extends RefCounted

## 本次真实动作的施放者，死亡后立即失效。
var boss: ZB000Base
## 施放者所属的正式战场，不能沿用到下一关。
var game: MainGameManager
## 动作开始时的轮次身份。
var _round: int = -1
## 动作开始时的冒险阶段身份。
var _phase: StagePhaseDefinition

## [param host] 必须为本场管理器已登记的正常僵王；返回是否取得本次战斗资格。
func begin(host: ZB000Base) -> bool:
	boss = host
	game = Global.main_game
	if not is_instance_valid(game) or not is_instance_valid(boss) or not game.is_ancestor_of(boss):
		return false
	_round = game.curr_game_round
	_phase = AdventureSession.get_active_phase(game.game_para)
	return is_active() and boss in game.zombie_manager.get_living_bosses()

## 返回原动作是否仍属于同一有效战局；准备阶段和展示角色不能造成伤害。
func is_active() -> bool:
	return is_instance_valid(boss) and not boss.is_death and boss.is_inside_tree() \
		and not boss.is_queued_for_deletion() and bool(boss.get("combat_enabled")) \
		and boss.character_init_type == Character000Base.E_CharacterInitType.IsNorm \
		and is_instance_valid(game) and game == Global.main_game and game.is_inside_tree() \
		and not game.is_queued_for_deletion() and game.get_tree().current_scene == game \
		and game.is_ancestor_of(boss) and game.curr_game_round == _round \
		and AdventureSession.get_active_phase(game.game_para) == _phase \
		and game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME \
		and not TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.GameOver, false) \
		and not TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.AdventureContinue, false)

## [param target] 仍在当前战场内存活才可被此次攻击使用；免疫继续交给原生入口。
func valid_target(target: Character000Base) -> bool:
	return is_instance_valid(game) and is_instance_valid(target) and target.is_inside_tree() and not target.is_death \
		and not target.is_queued_for_deletion() and game.is_ancestor_of(target) \
		and target.character_init_type == Character000Base.E_CharacterInitType.IsNorm \
		and is_instance_valid(target.hp_component) and not target.hp_component.is_death

## [param cells] 为原生棋盘的单次格子快照；返回去重后的活体，包含各占位层与伴生层。
func plants(cells: Array[PlantCell]) -> Array[Plant000Base]:
	var result: Array[Plant000Base] = [] # 多格植物在同次范围攻击中只出现一次。
	var seen: Dictionary[int, bool] = {} # 身份只保留在本次枚举，不延长植物生命周期。
	for cell: PlantCell in cells: # 现存真实格子；不以固定九列数组替代稀疏棋盘。
		if not is_instance_valid(cell) or cell.board != game.board or not cell.is_inside_tree():
			continue
		for plant: Plant000Base in cell.living_plants(): # 原生格内枚举包括承托和伴生实体。
			if valid_target(plant) and not seen.has(plant.get_instance_id()):
				seen[plant.get_instance_id()] = true
				result.append(plant)
	return result

## 释放动作的世界引用；已授予的原生限时状态继续由目标自身管理。
func release() -> void:
	boss = null
	game = null
	_round = -1
	_phase = null
