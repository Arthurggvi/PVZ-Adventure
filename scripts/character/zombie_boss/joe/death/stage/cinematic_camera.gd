## 乔的终场分镜。瞄准点取自当前姿势的胸腔，画幅按实际视口换算为战场距离。
extends RefCounted

## 持有原生相机、入场缩放和炉膛地图边界的镜头租约。
var rig: RefCounted
## 传给场景透视投影的俯仰、偏航、摄影机距离倍率及 43° 至 68° 的视场混合量。
var lens := Vector4(0., 0., 1., 0.)
## 当前棋盘最靠近镜头的真实桥面入口，单位为世界像素。
var near_rail: Vector2
## 当前分镜，终场回到正视后导演可释放立体舞台。
var shot: int = -1

## [param native_rig] 已取得终场独占相机的租约。[param bridge_mouth] 是近侧栈桥的入画支点。
func bind(native_rig: RefCounted, bridge_mouth: Vector2) -> void:
	rig = native_rig
	near_rail = bridge_mouth

## 记录从上一镜切入 [param index] 的演出时刻 [param t]，单位为秒。
func _shot(index: int, t: float) -> void:
	if shot != index:
		shot = index
		print("D3_SHOT id=", shot, " at=", t)

## 求出让 [param source] 落在归一化画幅 [param framing] 的镜头中心。
## [param extent] 是当前景别下的可视世界尺寸，地图边界由租约最后校正。
func _aim(source: Vector2, framing: Vector2, extent: Vector2) -> Vector2:
	return source - (framing - Vector2(.5, .5)) * extent

## 采样从冲击开始经过 [param age] 秒的单次后坐力，负时间和值尾均为静止。
func _recoil(age: float) -> float:
	if age < 0. or age >= .80:
		return 0.
	return (1. - exp(-age * 65.)) * exp(-age * 7.5) * cos(age * 11.)

## 根据总谱 [param q] 驱动终场镜头。[param source] 在主爆前跟随胸腔，之后固定在爆心。
## [param head] 为当前头部锚点，仰拍时在脸和胸腔之间取景，给抬手与黑边留出余量。
func sample(q: Dictionary, source: Vector2, head: Vector2) -> void:
	var t: float = q.t # 当前演出秒数。
	var launch_age: float = q.launch_age # 能量柱破壳后的秒数。
	var age: float = q.age # 主爆后的秒数。
	var approach := smoothstep(.20, float(q.command) + .55, t) # 从棋盘进入人物半身镜头。
	var orbit := smoothstep(float(q.command) + 1.10, float(q.compress_at) + 1.20, t) # 从正面移动到炉桥下方。
	var reveal := smoothstep(.045, 1.08, launch_age) # 白热裂口贯穿近景时迅速退出，露出它跨越的桥面。
	var clamp_in := smoothstep(-.52, -.17, launch_age) * (1. - smoothstep(.012, .29, launch_age)) # 释放前压近胸腔，撞击时卸掉这段推力。
	var surge:float = q.stress # 持续放电中的三次不等距回冲，对应裂面的再次张开。
	var bridge_view := smoothstep(-3.06, -1.10, age) # 开闸后沿近侧栈桥降机位，主爆发生前已站定。
	var settle := smoothstep(1.27, 2.72, age) # 等最接近镜头的压力面越过近缘，再拉回原生棋盘。
	var wide := bridge_view * (1. - settle) # 桥面、角色和体积采用同一真实广角投影。

	var factor := lerpf(1., 1.55, approach) # 当前镜头相对原生相机的放大倍率。
	factor = lerpf(factor, 1.96, orbit)
	factor = lerpf(factor, 1.32, reveal)
	factor = lerpf(factor, 1.15, bridge_view)
	factor = lerpf(factor, 1., settle)
	factor += .115 * clamp_in + .033 * surge
	var framing := Vector2(.62, .46).lerp(Vector2(.51, .54), orbit) # 近景让胸腔落在中心稍下的位置。
	framing = framing.lerp(Vector2(.71, .56), reveal)
	framing = framing.lerp(Vector2(.65, .63), bridge_view)
	var extent: Vector2 = rig.cam.get_viewport_rect().size / (rig.zoom * factor) # 对应当前画幅的战场尺寸。
	var portrait: Vector2 = source.lerp(head, .48 * orbit * (1. - reveal)) # 近景参考头胸中点，拉远后转向电柱。
	var target: Vector2 = rig.centre.lerp(_aim(portrait, framing, extent), approach) # 从原生开场平滑接管。
	# 横移取实际桥头和胸口的视差，下方保留可读的近侧桥沿与远端支撑。
	target = target.lerp(near_rail, bridge_view * .105)
	target = target.lerp(rig.centre, settle)

	var pitch := lerpf(-.080, .115, reveal) * orbit # 从仰视胸像抬过源点，看见平台上表面。
	var yaw := lerpf(.115, -.075, reveal) * orbit # 炉壁与桥沿沿不同深度横移。
	var viewport_size: Vector2 = rig.cam.get_viewport_rect().size # 超宽窗口限制横转，避免远端立绘变成薄片。
	var yaw_limit := minf(1., 1.78 * viewport_size.y / maxf(1., viewport_size.x))
	pitch = lerpf(pitch, -.30, bridge_view)
	yaw = lerpf(yaw, -.265 * yaw_limit, bridge_view)
	var dolly := lerpf(.97, .985, reveal) # 广角段留出前板高度，避免撞进桥的遮挡平面。
	dolly = lerpf(dolly, 1.08, bridge_view)
	lens = Vector4(pitch * (1. - settle), yaw * (1. - settle), lerpf(1., dolly, orbit * (1. - settle)), wide)
	var launch_kick := _recoil(launch_age) # 左上方的主裂口把观察点向右下方顶开。
	var blast_kick := _recoil(age) # 远端破壳的短冲量，保住胸口和立柱的构图。
	var passing_front := _recoil(age - .74) # 压力面抵达贴地机位，比远端破壳延后。
	target += Vector2(43., 22.) * launch_kick + Vector2(-18., -5.) * blast_kick + Vector2(-40., 16.) * passing_front + Vector2(10., 5.) * surge
	var roll := lerpf(lerpf(-.018, .008, reveal), .083, bridge_view) * orbit * (1. - settle) # 近桥外缘斜向汇入胸口下方。

	if age >= 2.72:
		_shot(7, t)
	elif age >= 0.:
		_shot(6, t)
	elif age >= -3.06:
		_shot(5, t)
	elif launch_age >= 0.:
		_shot(4, t)
	elif t >= q.compress_at:
		_shot(3, t)
	elif t >= float(q.command) + 1.10:
		_shot(2, t)
	else:
		_shot(1 if t >= q.command else 0, t)
	rig.cam.stop_shake()
	rig.cam.global_position = target
	rig.cam.zoom = rig.zoom * factor
	rig.cam.rotation = roll - launch_kick * .039 - blast_kick * .014 + passing_front * .030
	rig.cam.force_update_scroll()
	rig.bounds.enforce(t)
