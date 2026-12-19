## 单次离手从同一枪口生成中路电球及两道固定角度的锥形射线。
extends RefCounted
class_name ElectricPeaVolley

## 锥形侧弹相对中路的最大夹角，单位为度；避免持续扩散过快离开棋盘。
const MAX_SPREAD_HALF_ANGLE: float = 14.0

## [param pitch] 与 [param cells] 同时供起手几何和实际侧球离手。
static func spread_half_angle(pitch: Vector2,cells: float) -> float:
	return minf(atan2(maxf(1.0,pitch.y),cells*maxf(1.0,pitch.x)),deg_to_rad(MAX_SPREAD_HALF_ANGLE))


## [param shot] 为此次出手快照；从 [param mouth] 离手，[param origin] 仅冻结枪口到地格中心的高度。
static func emit(shot: ElectricPeaShotContext, origin: PlantCell, mouth: Vector2, height_offset: float = INF) -> void:
	_emit_ball(shot, mouth, Vector2.RIGHT, origin, 1.0, height_offset)
	if shot.promotions.spread_cells <= 0.0:
		return
	var half_angle: float = spread_half_angle(shot.cell_pitch,shot.promotions.spread_cells) # 与起手资格共用真实角度。
	for offset: int in [-1, 1]: # 边行仍朝板外发散，离屏后按弹体统一规则回收。
		var direction := Vector2.from_angle(float(offset) * half_angle) # 两侧相同夹角和实际速率。
		_emit_ball(shot, mouth, direction, origin, shot.promotions.side_damage_multiplier, height_offset)


## 从 [param mouth] 生成 [param shot] 对应电球；[param direction] 固定射线方向，[param origin] 提供地面高度。
## [param damage_weight] 区分中球和侧球；共享出手快照不受单颗电球权重污染。
static func _emit_ball(shot: ElectricPeaShotContext, mouth: Vector2, direction: Vector2, origin: PlantCell, damage_weight: float = 1.0, height_offset: float = INF) -> void:
	var projectile := ElectricPeaProjectile.new() # 扩散电球各自进行移动、放电及回收。
	projectile.shot = shot
	projectile.damage_weight = damage_weight
	projectile.flight_direction = direction
	projectile.launch_origin = origin
	projectile.frozen_launch_height_offset = height_offset
	projectile.position = shot.game.bullets.to_local(mouth)
	ProjectileRuntime.attach(shot.game.bullets, projectile)
