## 成批俯冲的装饰机。只有解析航迹和画笔，飞出屏幕时结束。
extends RefCounted

## 复用投射机队的战斗机原画及旋翼。
const Art := preload("res://scripts/adventure/garden_airship/sky_duke/sky_duke_flyby_plane.gd")
## 和真实俯冲机使用同一烟图。
const Smoke := preload("res://scripts/adventure/garden_airship/sky_duke/sky_duke_dive_smoke.gd")

## 单条视差航线。出生点钉在发令时的战场世界坐标。
class Track:
	## 队列中的进场时间和离场时限，单位战斗秒。
	var delay: float
	var duration: float
	## 曲线起终点，均在画幅外。
	var start: Vector2
	var finish: Vector2
	## 风切导致的中段偏转，单位世界像素。
	var arc: Vector2
	## 原图尺度和冷色透视。
	var scale: float
	var tint: Color
	## 旋翼初相。
	var phase: float
	var wake_history := Smoke.History.new()

	## 在 [param age] 对应时刻采样机身。机头始终朝向当前运动切线。
	func pose_at(age: float) -> Transform2D:
		var p: float = clampf(age / duration, 0.0, 1.0) # 全段加速掠下。
		var t: float = p * (0.51 + 0.49 * p) # 让远景先可读，接近下缘才加速离场。
		var path: Vector2 = finish - start # 主斜角与机尾烟迹一致。
		var center: Vector2 = start + path * t + arc * (4.0 * t * (1.0 - t)) # 入场缓弯。
		var tangent: Vector2 = path + arc * (4.0 - 8.0 * t) # 用曲线切向消除平移感。
		return Transform2D(tangent.angle() - PI, Vector2.ONE * scale * lerpf(0.78, 1.15, t), 0.0, center)


## 按真实远近层分开的有限轨道。
var far: Array[Track] = []
var near: Array[Track] = []
## 最后一截装饰烟散掉的战斗秒。
var end_at := 0.0


## 以 [param view] 的世界矩形排三批远机和少数近处掠机。[param seed_value] 独立于实际落点随机。
## [param strong] 加重二阶段机群，[param reduced] 降低装饰数量。
func configure(view: Rect2, seed_value: int, strong: bool, reduced: bool) -> void:
	var rng := RandomNumberGenerator.new() # 只服务装饰航线。
	rng.seed = seed_value
	var batch_size: int = (5 if strong else 4) if reduced else (8 if strong else 6) # 每批远景密度。
	var unit: float = minf(view.size.x / 1066.0, view.size.y / 600.0) # 和正式关卡参考机体比例对齐。
	for batch: int in 3: # 相邻批次有少量交错。
		for index: int in batch_size: # 每批都铺到战区两个端头。
			var lane: float = float(index) / float(batch_size - 1) # 分散所有落下方向。
			var x: float = lerpf(0.025, 1.27, lane) + rng.randf_range(-0.075, 0.075) # 每批保留空隙。
			var track := Track.new() # 不进入僵尸、弹体或碰撞系统。
			track.start = view.position + Vector2(x, rng.randf_range(-0.36, -0.09)) * view.size
			track.finish = view.position + Vector2(x - rng.randf_range(0.24, 0.47), 1.27) * view.size
			track.arc = Vector2(-rng.randf_range(0.010, 0.042), -0.055) * view.size
			track.scale = unit * rng.randf_range(0.088, 0.185)
			track.tint = Color(0.62, 0.73, 0.84, rng.randf_range(0.54, 0.82))
			track.delay = 0.065 + batch * 0.32 + rng.randf_range(0.0, 0.23)
			track.duration = rng.randf_range(0.70, 1.20)
			track.phase = rng.randf_range(0.0, TAU)
			far.append(track)
			end_at = maxf(end_at, track.delay + track.duration + Smoke.LIFE)
	var close_count: int = 2 if reduced else (4 if strong else 3) # 镜头两侧穿插少数高速大剪影。
	for index: int in close_count: # 近景尽量沿外缘活动，让出中间棋盘。
		var right: bool = index % 2 == 1 # 左侧与右侧掠出交替。
		var track := Track.new() # 前景只占一个画层。
		track.start = view.position + Vector2((1.28 if right else 0.245) + rng.randf_range(-0.035, 0.035), -0.43) * view.size
		track.finish = view.position + Vector2(0.83 if right else -0.28, 1.38) * view.size
		track.arc = Vector2(-0.035, -0.08) * view.size
		track.scale = unit * rng.randf_range(0.58, 0.77)
		track.tint = Color(0.72, 0.78, 0.84, 0.89)
		track.delay = 0.36 + index * 0.30
		track.duration = rng.randf_range(0.70, 0.87)
		track.phase = rng.randf_range(0.0, TAU)
		near.append(track)
		end_at = maxf(end_at, track.delay + track.duration + Smoke.LIFE)


## 在 [param item] 的 [param from_world] 中绘制 [param front] 指定的景深层。
## [param seconds] 和 [param wind] 与真实俯冲共享，[param reduced] 控制采样，[param body]、[param rotor] 共用原画。
func draw_layer(item: CanvasItem, from_world: Transform2D, front: bool, seconds: float, wind: Vector2,
		reduced: bool, body: Texture2D, rotor: Texture2D) -> void:
	if seconds >= end_at or body == null:
		return
	var tracks: Array[Track] = near if front else far # 只遍历当前景深。
	for track: Track in tracks: # 每架尾烟先于同层机身提交。
		var age: float = seconds - track.delay # 共享实际波次的战斗时钟。
		Smoke.draw_wake(item, from_world, track.wake_history, track.pose_at, age, track.duration, Art.EXHAUST, wind,
			0.60 if front else 0.56, reduced)
	for track: Track in tracks: # 机体离开下缘就消隐，装饰烟照常留在空中。
		var age: float = seconds - track.delay # 不启动单独的计时器。
		if age < 0.0 or age >= track.duration:
			continue
		var pose: Transform2D = from_world * track.pose_at(age) # 接入关卡镜头和画布变换。
		item.draw_set_transform_matrix(pose)
		item.draw_texture_rect_region(body, Art.BODY_RECT, Art.BODY_UV, track.tint)
		if rotor != null and front:
			item.draw_set_transform_matrix(pose * Transform2D(track.phase + age * 54.0,
				Vector2(1.65, 1.75), 0.0, Art.ROTOR_CENTER))
			item.draw_texture_rect(rotor, Art.ROTOR_RECT, false, Color(track.tint, 0.78))
	item.draw_set_transform_matrix(Transform2D.IDENTITY)
