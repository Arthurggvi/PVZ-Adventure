## 电能豌豆起手资格与真实中球、侧球和电弧范围统一。只在原冷却到期时查询。
extends RefCounted

const Query=preload("res://scripts/battle/plant_target_query.gd")
const Routes=preload("res://scripts/battle/plant_projectile_routes.gd")

## [param plant] 的实际炮口 [param mouth] 与冻结转职 [param rules]；不改变发射轨迹。
static func has_target(plant: Plant000Base, detector: DetectComponent, mouth: Vector2,
		rules: ElectricPeaPromotions) -> bool:
	var game: MainGameManager=Global.main_game # 正式战场身份。
	if not is_instance_valid(game) or game.board==null or not plant.phase_allows_aim():
		return false
	if not game.board.has_linear_projectile_obstacles() and not is_instance_valid(game.main_game_slope) and ElectricPeaFlightQuery.has_forward_target(plant,detector):
		return true # 保留原生行索引的快速路径。
	var targets: Array[Character000Base]=game.plant_target_query.field(game) # 共享名册，不建立第二套索引。
	if targets.is_empty():
		return false
	var pitch: Vector2=game.board.local_pitch(plant.plant_cell).abs() # 与离手快照共用格距。
	var radius: float=ElectricPeaBolt.RANGE_CELLS*maxf(1.0,pitch.x)
	var screen: Rect2=(plant.get_canvas_transform().affine_inverse()*plant.get_viewport_rect()).grow(ElectricPeaFlightQuery.HALF_SIZE)
	var slope: MainGameSlope=game.main_game_slope # 球体相对坡面飞行。
	var ground: Vector2=plant.plant_cell.get_global_rect().get_center()
	if game.board.uses_projected_combat_lanes():
		ground=plant.plant_cell.get_spawn_global_position()
	var height: float=ground.y-ElectricPeaFlightQuery.height_at(slope,ground.x)-mouth.y+ElectricPeaFlightQuery.height_at(slope,mouth.x)
	var angles:=PackedFloat32Array([0.0]) # 原生中球及真实侧球方向。
	if rules.spread_cells>0.0:
		var angle: float=ElectricPeaVolley.spread_half_angle(pitch,rules.spread_cells)
		angles.append(-angle)
		angles.append(angle)
	var segments: Array[Vector4]=[] # 一次规划全部射线，候选循环只读取冻结段。
	var straight: Array[bool]=[] # 中球保持来源行。
	var broad_bounds: Array[Rect2]=[] # 每条路径的宽相包围盒只计算一次。
	for angle: float in angles:
		var ray: Vector2=Vector2.from_angle(angle)
		var dx: float=maxf(0.0,screen.end.x-mouth.x)
		var start_y: float=mouth.y-ElectricPeaFlightQuery.height_at(slope,mouth.x)
		var end_y: float=start_y+dx*ray.y/ray.x
		var end: Vector2=Vector2(mouth.x+dx,end_y+ElectricPeaFlightQuery.height_at(slope,mouth.x+dx))
		var points: Array[Vector2]=ElectricPeaFlightQuery.path_points(mouth,end,slope,start_y,end_y)
		for i: int in range(1,points.size()):
			var a: Vector2=points[i-1]
			var b: Vector2=points[i]
			if not screen.has_point(a):
				break
			var cut: bool=false
			if b.y<screen.position.y or b.y>screen.end.y:
				var edge: float=screen.position.y if b.y<a.y else screen.end.y
				b=a.lerp(b,clampf((edge-a.y)/(b.y-a.y),0.0,1.0))
				cut=true
			var mask: int = AttackInteraction.blocking_mask(AttackInteraction.Kind.PROJECTILE, rules.split_count <= 0)
			var endpoint: Vector2 = AttackPath.end_at(game, a, b, plant.lane if is_zero_approx(angle) else -1, mask)
			if not endpoint.is_equal_approx(b):
				b=endpoint
				cut=true
			segments.append(Vector4(a.x,a.y,b.x,b.y))
			broad_bounds.append(Rect2(a.min(b),(b-a).abs()).grow(radius))
			straight.append(is_zero_approx(angle))
			if cut:
				break
	if segments.is_empty():
		return false
	var probe:=RectangleShape2D.new() # 同原生电球30像素矩形；只在扩展查询中构造一次。
	probe.size=Vector2.ONE*ElectricPeaFlightQuery.HALF_SIZE*2.0
	for reference: Variant in targets:
		if not is_instance_valid(reference) or not ElectricPeaFlightQuery.can_hit(reference):
			continue
		var target: Character000Base=reference
		var rect: Rect2=Query.bounds(target) # 真受击框，不使用根节点猜测范围。
		if not rect.has_area() or rect.end.x+radius<mouth.x:
			continue
		var impact: Vector2=ElectricPeaFlightQuery.target_position(target)
		for index: int in segments.size():
			var segment: Vector4=segments[index]
			var a:=Vector2(segment.x,segment.y)
			var b:=Vector2(segment.z,segment.w)
			if not broad_bounds[index].intersects(rect,true):
				continue
			if (not straight[index] or not target is EnemyStructureBase or target.lane==plant.lane) \
					and is_finite(Routes.entry_fraction(rect.grow(ElectricPeaFlightQuery.HALF_SIZE),a,b)) \
					and Routes.intersects(target,a,b,probe):
				return true
			var nearest: Vector2=Geometry2D.get_closest_point_to_segment(impact,a,b)
			if nearest.distance_squared_to(impact)>radius*radius:
				continue
			if straight[index]:
				if ElectricPeaBolt.covers_discharge_lane(game,target,plant.lane):
					return true
			else:
				# 圆与轨迹交集端点、最近点均参与实际行投影，不能只按源行裁剪侧球。
				var along: Vector2=(b-a).normalized()
				var span: float=sqrt(maxf(0.0,radius*radius-nearest.distance_squared_to(impact)))
				for sample: Vector2 in [nearest,Geometry2D.get_closest_point_to_segment(nearest-along*span,a,b),Geometry2D.get_closest_point_to_segment(nearest+along*span,a,b)]:
					var foot: Vector2=sample+Vector2(0,height)
					var row: int=game.board.lane_at_foot_y(game.to_local(foot).y) if game.board.uses_projected_combat_lanes() else ElectricPeaFlightQuery.nearest_lane(game.board,foot,slope,plant.lane)
					if ElectricPeaBolt.covers_discharge_lane(game,target,row) and sample.distance_squared_to(impact)<=radius*radius+0.01:
						return true
	return false
