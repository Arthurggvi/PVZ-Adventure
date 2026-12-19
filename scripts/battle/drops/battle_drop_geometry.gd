## 战场掉落空间契约。合法击杀与拾取物位置独立；只在死亡或生成时计算，不按帧遍历棋盘。
extends RefCounted

## 保留点击区域，极小视口自动收窄。单位为视口像素，不是世界单位。
const PICKUP_MARGIN: float = 36.0

## [param active_x] 为本战场僵尸管理器的实际活动世界边界。
## [param visible_at_death] 是致死时冻结的受击框或本体入屏事实，不能靠夹取把场外击杀变成奖励。
static func accepts_zombie(world: Vector2, active_x: Vector2, visible_at_death: bool) -> bool:
	return visible_at_death and world.is_finite() and world.x >= active_x.x and world.x <= active_x.y

## 将来源世界点变换到掉落层世界坐标；跨 CanvasLayer 时不假设两者原点相同。
static func origin(world: Vector2, source_canvas: Transform2D, drop_canvas: Transform2D, view: Rect2) -> Vector2:
	return drop_canvas.affine_inverse() * clamp_screen(source_canvas * world, view)

## 抛物线偏移属于拾取物父节点局部空间，落点必须仍在屏内可拾取。
static func landing_offset(pickup: Node2D, relative: Vector2) -> Vector2:
	var parent := pickup.get_parent() as Node2D
	if parent == null:
		return relative
	var to_screen: Transform2D = parent.get_global_transform_with_canvas()
	return to_screen.affine_inverse() * clamp_screen(to_screen * (pickup.position + relative), pickup.get_viewport_rect()) - pickup.position

## [param point] 和 [param view] 同属视口坐标；适配小视口、相机缩放、偏移。
static func clamp_screen(point: Vector2, view: Rect2) -> Vector2:
	var margin: float = minf(PICKUP_MARGIN, minf(view.size.x, view.size.y) * 0.5)
	var safe: Rect2 = view.grow(-margin)
	return point.clamp(safe.position, safe.end)
