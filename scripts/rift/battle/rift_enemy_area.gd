## 敌方范围选择。真实攻防行索引用于友军光环，植物3×3复用原生爆炸几何。
extends RefCounted
class_name RiftEnemyArea

## [param actor] 当前是否为仍在原生索敌登记中的敌方活体。
static func alive(actor: Zombie000Base) -> bool:
	return is_instance_valid(actor) and not actor.is_death and not actor.is_hypno and not actor.retiring_from_battle and not actor.is_queued_for_deletion() and actor.is_inside_tree() and is_instance_valid(actor.hp_component) and not actor.hp_component.is_death

## [param game] 战场，[param at] 实际脚点，[param lane] 攻防行；两格与一格均使用当地列距。
static func pitch(game: MainGameManager,at: Vector2,lane: int) -> float:
	var cell: PlantCell=game.board.nearest_cell(at,lane) # 空洞/场外使用最近实际格的尺度。
	return maxf(1.0,game.board.local_pitch(cell).x) if cell!=null else 0.0

## [param game] 真实战场，[param at] 脚点，[param lane] 行，[param radius] 局部格距半径，[param excluded] 来源身份。
## 不建立第二份敌方列表；利用已有每行登记限制候选。
static func allies(game: MainGameManager,at: Vector2,lane: int,radius: int,excluded: int) -> Array[Zombie000Base]:
	var result: Array[Zombie000Base]=[] # 当前仍属于敌军的真实近邻。
	var width: float=pitch(game,at,lane) # 横向格距。
	if width<=0.0:
		return result
	var rows: Array[Array]=game.zombie_manager.all_zombies_2d # 原生攻防行。
	for y: int in range(maxi(0,lane-radius),mini(rows.size(),lane+radius+1)):
		for other: Zombie000Base in rows[y]:
			if not alive(other) or other.get_instance_id()==excluded:
				continue
			var distance_sq: float=pow((other.global_position.x-at.x)/width,2.0)+pow(float(y-lane),2.0) # 以逻辑格距度量，不受俯视行高影响。
			if distance_sq<=float(radius*radius):
				result.append(other)
	return result

## [param game] 战场，[param point] 冻结出场脚点，[param lane] 攻防行，[param seconds] 原生冻结秒。
static func freeze_at(game: MainGameManager,point: Vector2,lane: int,seconds: float) -> void:
	var profile: CombatExplosionProfile=AdventureZombieTierExplosionGeometry.at_point(game,point,lane,1) # 同殉爆3×3物理区域。
	var areas: Array[Area2D]=CombatExplosion.query_areas(game.get_world_2d().direct_space_state,profile,point)
	var seen: Dictionary={} # 多受击框的同株只施加一次。
	for area: Area2D in areas:
		var target: Plant000Base=area.owner as Plant000Base # 实际植物受击体。
		if is_instance_valid(target) and not target.is_death and absi(target.lane-lane)<=1 and not seen.has(target.get_instance_id()):
			seen[target.get_instance_id()]=true
			AdventurePlantNegativeEffects.apply(target,AdventurePlantNegativeEffects.Kind.ICE_FREEZE,0,seconds)

## [param plant] 真实植株，[param zombie] 压制来源，[param radius] 格距，[param width] 本次同步扫描的真实列距。
static func plant_in_range(plant: Plant000Base,zombie: Zombie000Base,radius: int,width: float) -> bool:
	if width<=0.0:
		return false
	for cell: PlantCell in plant.battle_placement_cells: # 多格占位按实际格点。
		if is_instance_valid(cell):
			var dx: float=(cell.get_spawn_global_position().x-zombie.global_position.x)/width
			var dy: float=float(cell.combat_lane-zombie.lane)
			if dx*dx+dy*dy<=float(radius*radius):
				return true
	return false
