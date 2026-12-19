## 从机尾的历史世界轨迹绘制有界烟团。脱离后随风扩张，机体消失后也可继续收尾。
extends RefCounted

## 复用炮塔导弹的软边烟图。偏灰的图像适合烟雾与少量喷口反光。
const SMOKE: Texture2D = preload("res://assets/adventure/zombies/cannon_turret/fx_smoke.png")
## 烟团生成后留在场景里的战斗秒数。
const LIFE := 0.82


## Fixed emission poses are immutable; the newest partial segment remains live.
class History:
	var _poses: Array[Transform2D] = []
	var _interval := 0.0
	var _first := 0

	func sample(trajectory: Callable, index: int, interval: float) -> Transform2D:
		if _interval != interval or index < _first:
			_poses.clear()
			_interval = interval
			_first = index
		if index >= _first + _poses.size():
			# A stalled frame can skip expired samples entirely.
			if index > _first + _poses.size():
				_poses.clear()
				_first = index
			_poses.append(trajectory.call(index * interval))
		return _poses[index - _first]

	func discard_before(index: int) -> void:
		var expired: int = mini(_poses.size(), maxi(0, index - _first))
		for sample_index: int in expired:
			_poses.pop_front()
		_first += expired


## [param item] 及 [param from_world] 定义画布。[param trajectory] 返回某战斗秒的世界姿态。
## [param age] 为飞行经过的战斗秒，[param stop] 为停喷时刻，[param exhaust] 是机身局部尾口。
## [param wind] 为世界风速，[param strength] 控制烟密度，[param reduced] 减少同屏采样。
static func draw_wake(item: CanvasItem, from_world: Transform2D, history: History, trajectory: Callable, age: float, stop: float,
		exhaust: Vector2, wind: Vector2, strength: float, reduced: bool) -> void:
	if age < 0.0 or age >= stop + LIFE:
		return
	var interval: float = 0.087 if reduced else 0.054 # 同一航迹在固定战斗时刻生成烟团。
	var cutoff: float = minf(age, stop) # 最新一段跟着机尾生长，到触地时封住烟头。
	var oldest: int = maxi(0, ceili((age - LIFE) / interval)) # 回收已经消隐的段。
	var newest: int = floori(cutoff / interval) # 触地后只画在空中扩散的尾烟。
	if oldest > newest:
		return
	history.discard_before(oldest)
	var pose: Transform2D = history.sample(trajectory, oldest, interval) # 相邻两段共享各自分界的机尾坐标。
	var tip: Vector2 = pose * exhaust
	for sample: int in range(oldest, newest + 1): # 旧烟先画，让近喷口盖住后方的散边。
		var emitted: float = sample * interval # 相邻帧保持同一烟团出生位置。
		var float_time: float = age - emitted # 已经漂移的战斗时间。
		var fade: float = clampf(float_time / LIFE, 0.0, 1.0) # 烟的膨胀和冷却进度。
		var next_pose: Transform2D = history.sample(trajectory, sample + 1, interval) if sample < newest else trajectory.call(cutoff) # 延伸到下一团起点或当前喷口。
		var next_tip: Vector2 = next_pose * exhaust
		var stream: Vector2 = next_tip - tip # 用实际距离拉长烟纹，高速时也不会断成孤立烟团。
		var swirl: float = sin(sample * 2.39996 + pose.origin.x * 0.014) # 各团错开卷向，避免周期图样。
		var scale: float = pose.x.length()
		var center: Vector2 = tip + stream * 0.47 + wind * float_time * (0.14 + 0.51 * fade) \
			+ Vector2(swirl * 17.0, (1.0 - swirl) * 8.0 * fade) * fade * scale # 老烟向航线外松散。
		var width: float = lerpf(74.0, 252.0, sqrt(fade)) * scale * (0.91 + 0.13 * swirl) # 烟辫由窄至宽。
		var stream_length: float = stream.length()
		var shape := Vector2(maxf(width * 1.12, stream_length * 2.55 + width * 0.45), width) # 相邻软边交叠，压过采样间距。
		var rotation: float = stream.angle() if stream_length > 0.1 else pose.get_rotation() # 烟纹沿俯冲曲线折向。
		var tint: Color = Color(0.18, 0.17, 0.175).lerp(Color(0.53, 0.54, 0.58), fade) # 喷口炭黑，旧烟淡入天空。
		tint.a = (1.0 - smoothstep(0.23, 1.0, fade)) * strength
		item.draw_set_transform_matrix(from_world * Transform2D(rotation, center))
		item.draw_texture_rect(SMOKE, Rect2(shape * -0.5, shape), false, tint)
		pose = next_pose
		tip = next_tip


## 从 [param pose] 的 [param exhaust] 向后点亮近机的烟口与几颗碎火。不会产生投射物。
static func draw_heat(item: CanvasItem, pose: Transform2D, exhaust: Vector2, age: float) -> void:
	var jet: float = 0.81 + 0.19 * sin(age * 72.0) # 火舌沿真实机尾微动。
	var glow := Vector2(66.0, 39.0) * jet # 窄暖光混在喷口的深烟里。
	item.draw_set_transform_matrix(pose)
	item.draw_texture_rect(SMOKE, Rect2(exhaust - Vector2(12.0, glow.y * 0.5), glow), false,
		Color(1.0, 0.37, 0.095, 0.85))
	item.draw_line(exhaust - Vector2(5.0, 0.0), exhaust + Vector2(26.0, 0.0) * jet,
		Color(1.0, 0.76, 0.39, 0.85), 5.0, true)
	for index: int in 3: # 局部小火星很快沉入旧烟。
		var spark: float = fposmod(age * 5.6 + index * 0.33, 1.0) # 固定错时，暂停后不会跳跃。
		var offset := Vector2(17.0 + 55.0 * spark, sin(index * 3.3 + age * 7.0) * spark * 24.0) # 沿喷口流向散离。
		item.draw_circle(exhaust + offset, lerpf(4.2, 1.3, spark), Color(1.0, 0.51, 0.15, 0.85 * (1.0 - spark)), true, -1.0, true)
