## 靶场使用原生泳池战斗，只借用角色和装备效果。试种卡、场地及伤害记录随离场销毁。
extends BattleModePolicy

## 按原生资源计划预热地形和本场所需的敌方模板。
const Plan = preload("res://scripts/ui/transitions/battle_resource_plan.gd")
## 单场靶位、面板及操作。
const Field = preload("res://scripts/home/range/range_field.gd")
## 靶场无固定出战快照，装备在进场时冻结，卡片由出战栏逐张持有。
class PracticeContext extends AdventureCombatContext:
	## 从 [param state] 只读取本场装备和技能，[param source] 是无波次的练习阶段。
	func _init(source: StagePhaseDefinition, state: AdventureState) -> void:
		super(source, state)
		if state != null:
			_effects = PlayerEffects.resolve(state.equipment)

## 不接入主线或关卡奖励。
var _context: PracticeContext

## [param transition] 为家园自己的切场器，[param repository] 只用于核对正式购买记录。返回请求是否接纳。
static func enter(transition: Node, repository: HomeRepository) -> bool:
	if transition == null or transition.busy or not _permitted(repository):
		return false
	var environment := AdventureBattleEnvironment.new() # 无雾夜间水陆同场，蘑菇也可直接使用。
	environment.scene = MainSceneRegistry.MainScenes.MainGameBack
	environment.background = ConstLevelData.GameBg.Fog
	environment.music = ConstLevelData.GameBGM.Fog
	environment.daytime = false
	environment.daytime_sun = false
	environment.lawn_mowers = false
	environment.zombie_can_reach_home = false
	environment.initial_sun = 1000
	var level := AdventureBattleEnvironmentAdapter.project_environment(environment) # 独立关卡，没有正式遭遇或剧情。
	if level == null:
		return false
	var phase := StagePhaseDefinition.new() # 空阶段沿用冒险的转职协同和种植信号。
	phase.phase_id = &"home.practice"
	phase.drop_table = DropTable.new()
	phase.drop_table.allow_empty = true
	AdventureBattleEnvironmentAdapter.project_phase(level, phase)
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.max_choosed_card_num = Field.CAPACITY
	level.game_round = 1
	level.zombie_refresh_types.assign(Field.SPECIES)
	var policy := new() # 切场失败时与临时资源一同释放。
	policy._context = PracticeContext.new(phase, Global.global_game_state.adventure_state)
	level.battle_policy = policy
	var path: String = Global.main_scene_registry.MainScenesMap[level.game_sences] # 不另建战斗模板。
	return transition.change_scene(path, _commit.bind(level), Plan.paths(level, phase), 0.0, true, {}, _permitted.bind(repository))

## 切场前后都要求 [param repository] 仍指向已购买的当前家园，防止换档串用。
static func _permitted(repository: HomeRepository) -> bool:
	return repository != null and repository.is_current() and AdventureToolbarFeatures.can_open_home() \
		and repository.view().get("range_unlocked", false)

## 只在战场被接纳时提交 [param level]，原场景在失败路径不产生战斗状态。
static func _commit(level: ResourceLevelData) -> void:
	Global.game_para = level

## 使用原生手持、种植、战斗和卡栏。
func uses_native_combat_flow() -> bool:
	return true

## 按图鉴选择，无需背包候选。
func uses_inventory_candidates() -> bool:
	return false

## 阻断局内掉落、收录与正式进度。
func allows_profile_rewards() -> bool:
	return false

## 练习不占用正式档案的首次技能引导。
func allows_profile_tutorials() -> bool:
	return false

## 靶场没有开场倒数。
func shows_native_opening_warning() -> bool:
	return false

## 人物技能首次进场即可使用。
func native_skills_ready_on_start() -> bool:
	return true

## 仅提供本次独立练习的战斗能力。
func adventure_context() -> AdventureCombatContext:
	return _context

## [param game] 的初始化已结束，关闭无意义的波次条。
func prepare_battle(game: MainGameManager) -> void:
	game.zombie_manager.zombie_wave_manager.flag_progress_bar.hide()
	game.get_node("%BattlePauseMenu/Actions/ExitButton/Label").text = "返回家园"

## [param game] 已处于可种植状态，在场内挂载练习工具。
func native_battle_started(game: MainGameManager) -> void:
	_context.active = _context.is_current()
	var field := Field.new() # 场地自持全部实体和状态，策略不持有反向引用。
	field.name = &"PracticeRange"
	game.add_child(field)
	field.start(game, _context)

## [param _game] 无通关或失败判定，移动靶离场由靶位回收。
func request_breach(_game: MainGameManager) -> void:
	pass

## 从 [param game] 的暂停菜单回到家园。失败时保留菜单与本局。
func request_exit(game: MainGameManager) -> bool:
	var transition := game.get_node_or_null("SceneTransition") # 复用统一的切场和失败恢复。
	return transition != null and not transition.busy and transition.change_scene(
			HomeEntry.HOME, TreePauseManager.end_tree_pause_clear_all_pause_factors)

## [param _game] 离场时收回本场权限。
func release_battle(_game: MainGameManager) -> void:
	_context.active = false
