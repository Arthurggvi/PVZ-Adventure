## 原生离手几何适配。只确定目标、入行和单程距离，不生成额外攻击或改变取弹。
extends RefCounted
class_name RiftShotGeometry

## [param entry] 离手快照；[param attack] 原生组件；[param topology] 真实拓扑；[param site] 逻辑发射方向。
static func configure(entry: Dictionary,attack: AttackComponentBulletBase,topology: String,site: int) -> bool:
	var game: MainGameManager=Global.main_game
	var plant: Plant000Base=attack.owner as Plant000Base
	var params: Dictionary=entry.parameters
	match topology:
		"lanes":
			var rows: Array[ZombieRow]=game.zombie_manager.all_zombie_rows
			var lane: int=plant.lane+site-1
			if not game.zombie_manager.is_lane_open(lane):
				lane=plant.lane # 延续原生边行合流。
			params[Bullet000NormBase.E_InitParasAttr.BulletLane]=lane
			params[Bullet000NormBase.E_InitParasAttr.IsActivateLane]=true
			params[Bullet000NormBase.E_InitParasAttr.Direction]=attack.detect_component.ray_area_direction[1]
			entry["lane_shift"]=rows[lane].zombie_create_position.global_position.y-rows[plant.lane].zombie_create_position.global_position.y
		"tracking":
			var target: Character000Base=params.get(Bullet000NormBase.E_InitParasAttr.Enemy)
			if not is_instance_valid(target):
				return false
			params[Bullet000NormBase.E_InitParasAttr.BulletLane]=target.lane
			params[Bullet000NormBase.E_InitParasAttr.IsActivateLane]=false
			entry["track_target"]=weakref(target)
		"returning":
			var edges: Vector2=BloomerangEmitter.battle_edges(plant)
			var origin: Vector2=entry.origin
			entry["return_distance"]=maxf(1.0,edges.y-origin.x)
	return true

## 清除旧路线；重新瞄准、径向派生不得残留前一条路线的权限。
static func clear_route(shot: Dictionary) -> void:
	for key: String in ["track_target","lane_shift","return_distance","return_span"]:
		shot.erase(key)

## [param shot] 待发弹；[param entry] 当前真实几何。保留基座未截断的折返航程，按实际载荷射程限制。
static func project(shot: Dictionary,entry: Dictionary) -> void:
	clear_route(shot)
	if entry.has("track_target"):
		shot["track_target"]=entry.track_target
	if entry.has("lane_shift"):
		shot["lane_shift"]=entry.lane_shift
	if entry.has("return_distance"):
		var span: float=float(entry.get("return_span",entry.return_distance))
		var limit: float=float(shot.range_px)
		shot["return_span"]=span
		shot["return_distance"]=minf(limit,span) if limit>0 else span

## 原位重放及换弹复制共用当前离手几何；只持有弱目标与冻结落点，不复用旧伤害上下文。
## 换基座时重新组合当前基座射程与原弹药固有射程，原位重放保留已经计算的射程。
static func copy_release(shot: Dictionary,release: Dictionary,rebase_range: bool=false) -> void:
	shot.parameters=release.parameters.duplicate()
	shot.parameters.erase(Bullet000NormBase.E_InitParasAttr.Enemy)
	shot.parameters.erase(Bullet000NormBase.E_InitParasAttr.AttackContext)
	shot.lobbed=bool(release.lobbed)
	shot.lob_speed=release.lob_speed
	shot.pitch=float(release.pitch)
	shot.statuses=int(release.statuses)
	shot["root_world"]=release.get("root_world",Vector2.ZERO)
	shot["aim_world"]=release.get("aim_world",release.parameters.get(Bullet000NormBase.E_InitParasAttr.EnemyGloPos,Vector2.ZERO))
	if rebase_range and shot.has("ammo_range_cells") and release.has("base_range_cells"):
		shot["base_range_cells"]=float(release.base_range_cells)
		shot["base_range_bonus_cells"]=float(release.base_range_bonus_cells)
		var cells: float=range_cells(float(shot.base_range_cells),float(shot.ammo_range_cells))
		shot.range_px=shot.pitch*(cells+float(shot.base_range_bonus_cells) if cells>0.0 else 0.0)
	if shot.lobbed:
		shot.parameters[Bullet000NormBase.E_InitParasAttr.EnemyGloPos]=shot.aim_world
	else:
		shot.parameters.erase(Bullet000NormBase.E_InitParasAttr.EnemyGloPos)
	project(shot,release)

## 零表示没有额外射程限制；两种有限射程取更短值。
static func range_cells(base: float,ammo: float) -> float:
	return minf(base,ammo) if base>0.0 and ammo>0.0 else maxf(base,ammo)

## [param bullet] 已入树弹体；[param shift] 原生行基准之间的实际世界高度差。
static func enter_lane(bullet: Bullet000NormBase,shift: float) -> void:
	if is_zero_approx(shift):
		return
	if bullet is BulletLinear000Base:
		bullet.change_y(bullet.global_position.y+shift) # 复用真实三线入行。
		return
	var tween: Tween=bullet.create_tween() # 跨弹道素材没有线性基类时沿用同一入行曲线。
	tween.tween_property(bullet,"global_position:y",bullet.global_position.y+shift,0.3).set_trans(Tween.TRANS_SINE)
