## 豆腐火鸡只使用战场的真实友军生成事务，不占自然刷怪名额。
extends RefCounted

## 与投手弹体一同预备，避免第一次落地才同步读入召唤物图集。
const ALLY_SCENE: PackedScene = preload("res://scenes/character/zombie/tofu_turkey.tscn")

## [param shot] 保存原战场及攻击来源，[param row] 和 [param x] 是落点快照。
## [param factor] 为已结算的离手攻击倍率；母株退场不会撤销已发火鸡。
static func commit(shot: RepeaterShotContext,row: int,x: float,factor: float) -> void:
	if shot == null or not shot.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return
	var manager: ZombieManager = shot.game.zombie_manager
	if not is_instance_valid(manager) or not manager.is_lane_open(row):
		return
	var parent: ZombieRow = manager.all_zombie_rows[row]
	var baseline: float = parent.zombie_create_position.global_position.y
	var cell: PlantCell = shot.board.nearest_cell(Vector2(x,baseline),row)
	if not is_instance_valid(cell):
		return
	var point := Vector2(x, baseline) # 原生角色 ready 统一应用实际坡面高度。
	if x < cell.get_global_rect().position.x - shot.cell_pitch.x or x > cell.get_global_rect().end.x + shot.cell_pitch.x:
		return # 盘外落空不产生新的可行走实体。
	manager.create_norm_zombie(CharacterRegistry.ZombieType.Z045TofuTurkey,parent,{
		Zombie000Base.E_ZInitAttr.Lane:row,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType:cell.get_spawn_terrain_type(),
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false,
		Zombie000Base.E_ZInitAttr.StartsHypnotized:true,
		Zombie000Base.E_ZInitAttr.AllowsLootDrops:false,
		Zombie000Base.E_ZInitAttr.IsMiniZombie:false,
	},point,func(z: Zombie000Base): z.configure_source(shot,factor),null,ALLY_SCENE)
