## 研究札记的等级刻度。实体金钻表示当前等级，空槽表示可提升，亮边标出下一格。
extends Control

## 一格刻度占用的最大半径，会按控件宽度自适应。
const MAX_DIAMOND: float = 14.0
## 模板里的当前实际等级，0 时所有刻度均为空。
var _rank: int = 0
## 预览的下一格，0 表示只显示持有等级。
var _next: int = 0
## 成功时点亮的新刻度强度，0 为静止。
var _flash: float = 0.0
## 快速连续购买时复用最新的一次呼吸。
var _animation: Tween

## 以 [param rank] 和可选 [param preview] 刷新现有刻度。
func present(rank: int, preview: int = 0) -> void:
	_rank = rank
	_next = preview if preview > rank else 0
	queue_redraw()

## 清除上一技能的瞬时高光，允许同一刻度控件改绑。
func clear_flash() -> void:
	if _animation != null:
		_animation.kill()
		_animation = null
	_set_flash(0.0)

## 成功点亮本次获得的格子；仅影响表现。
func light_latest() -> void:
	clear_flash()
	_set_flash(1.0)
	_animation = create_tween()
	_animation.tween_method(_set_flash, 1.0, 0.0, 0.63).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## 更新单次点亮的归一化强度 [param intensity]。
func _set_flash(intensity: float) -> void:
	_flash = intensity
	queue_redraw()

## 各级形状一致，空心与实心在无颜色条件下仍能区分。
func _draw() -> void:
	var count: int = CharacterSkillRoster.MAX_RANK # 与养成目录的上限共用。
	var spacing: float = size.x / count # 整排均匀分布。
	var radius: float = minf(MAX_DIAMOND, minf(size.y * 0.35, spacing * 0.38)) # 小按钮依旧保留内外两层。
	for i: int in range(count): # 按左至右依次点亮。
		var at := Vector2((i + 0.5) * spacing, size.y * 0.50) # 当前菱形中心。
		var filled: bool = i < _rank # 满心金片表示实际拥有。
		var preview: bool = i + 1 == _next # 亮边内为空心，仍区别于已拥有。
		var pulse: float = _flash if filled and i == _rank - 1 else 0.0 # 只照亮最新取得的等级。
		var edge := Color("ffd989") if filled or preview else Color("997651") # 暗面保留空槽轮廓。
		var face := Color("bc772b").lerp(Color("fff1b5"), pulse) if filled else Color("3d281d") # 空心可在小视口分辨。
		if preview or pulse > 0.0:
			draw_circle(at, radius * (1.35 + pulse * 0.2), Color(1.0, 0.74, 0.30, 0.20 + pulse * 0.26), true, -1.0, true)
		var points := PackedVector2Array([at + Vector2(0,-radius), at + Vector2(radius,0), # 薄金菱形对应每一级。
			at + Vector2(0,radius), at + Vector2(-radius,0)])
		draw_colored_polygon(points, face)
		points.append(points[0])
		draw_polyline(points, edge, 2.0, true)
		if filled:
			draw_polyline(PackedVector2Array([points[3], points[0], points[1]]), Color("fff3bc"), 1.2, true)
