## 原生阶段环境适配；不启用原冒险波次、掉落或阶段胜负。
extends RefCounted
class_name RiftThemeEnvironment

## [param level] 当前新关卡参数，[param phase] 本主题真实阶段。
static func apply_music(level: ResourceLevelData,phase: StagePhaseDefinition) -> void:
	var music: BattleMusicProfile=level.battle_music_profile.duplicate() as BattleMusicProfile if level.battle_music_profile!=null else BattleMusicProfile.new()
	if phase.battle_music!=null:
		music.normal_music=phase.battle_music
	if phase.boss_music!=null:
		music.boss_music=phase.boss_music
	level.battle_music_profile=music

## [param game] 已装配棋盘，[param encounter] 已冻结遭遇，[param seed_value] 本场种子。
## 普通墓碑以原生可攻击墓碑生成，备战时位置确定；不抽玩家当前阵容。
static func prepare_graves(game: MainGameManager,encounter: RiftEncounterDefinition,seed_value: int) -> bool:
	if encounter.graves<=0:
		return true
	var choices: Array[PlantCell]=[]
	for cell: PlantCell in game.board.cells():
		if cell.row_col.y>=2 and cell.row_col.y<5 and cell.can_common_plant and cell.get_curr_plant_num()==0 and not is_instance_valid(cell.tombstone):
			choices.append(cell)
	choices.sort_custom(func(a: PlantCell,b: PlantCell): return str(a.cell_id)<str(b.cell_id))
	if choices.size()<encounter.graves:
		return false
	var rng: RandomNumberGenerator=RiftRandom.stream(seed_value,"theme:graves")
	var scene: PackedScene=TombStoneManager.scene_for_kind(&"pvz2")
	if scene==null:
		return false
	for index: int in encounter.graves:
		var target: PlantCell=choices.pop_at(rng.randi_range(0,choices.size()-1))
		if target.create_tombstone(scene)==null:
			return false
	return true
