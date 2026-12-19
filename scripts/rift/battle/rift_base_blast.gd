## 灰烬固有范围投影。只调用统一原生爆炸筛选、伤害与击杀回执。
extends RefCounted
class_name RiftBaseBlast

## [param bomb] 实际原生引信；[param radius] 爆心外的逻辑格数。特效、消耗和亡语仍由原组件触发。
static func resolve(bomb: BombComponentNorm,radius: int) -> bool:
	var plant: Plant000Base=bomb.owner as Plant000Base
	if not is_instance_valid(plant) or not is_instance_valid(plant.plant_cell) or not RiftShotEmitter.is_battle_active(Global.main_game):
		return true
	var cell: PlantCell=plant.plant_cell
	var pitch: Vector2=cell.board.local_pitch(cell)
	var shape:=RectangleShape2D.new()
	shape.size=pitch*float(2*radius+1)
	var point: Vector2=cell.get_global_rect().get_center() # 爆心为真实种植格中心，不能使用左上角。
	var areas: Array[Area2D]=CombatExplosion.query_shape(plant.get_world_2d().direct_space_state,shape,Transform2D(0,point),bomb.area_2d_bomb.collision_mask)
	CombatExplosion.resolve_plant_blast(areas,plant.lane,radius,bomb.can_attack_zombie_status,bomb.resolved_damage(),bomb.is_cherry_bomb,plant.capture_attack_context(),bomb.boss_blast_damage_cap())
	return true
