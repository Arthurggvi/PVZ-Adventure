## 战场局部动画层，仅为一次提交的物件建立短命绘制节点。
extends Control
class_name RiftBattleEffects

## 无参数。绘制层绝不参与命中，暂停和倍速都不改变反馈长度。
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 70

## [param texture] 实物印画，[param from] 起点，[param to] 终点，[param extent] 视口图幅，[param kind] 部署/回收/移位。
func travel(texture: Texture2D, from: Vector2, to: Vector2, extent: Vector2, kind: String = "deploy") -> void:
	if texture == null or not is_inside_tree(): return
	var inverse: Transform2D = get_global_transform_with_canvas().affine_inverse() # 视口坐标回到本层。
	var flight: Flight = Flight.new() # 只有这张原画和它的接触阴影在移动。
	flight.art = texture
	flight.start_at = inverse*from
	flight.land_at = inverse*to
	flight.extent = (inverse.basis_xform(extent)).abs()
	flight.recalled = kind in ["recall","recycle","return"]
	flight.lift = clampf(flight.start_at.distance_to(flight.land_at)*.17,10,55)
	add_child(flight)
	var move: Tween = flight.create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	move.tween_method(flight.advance,0.0,1.0,.30 if flight.recalled else .25)
	move.tween_callback(flight.queue_free)

## [param rect] 视口中的反馈位置，[param tint] 事务对应的颜色。
func pulse(rect: Rect2, tint: Color) -> void:
	if not is_inside_tree() or not rect.has_area(): return
	var local: Rect2 = get_global_transform_with_canvas().affine_inverse()*rect # 局部包围盒。
	var ring: Impression = Impression.new() # 一次性椭圆压印。
	ring.position = local.get_center()
	ring.extent = local.size
	ring.ink = tint
	add_child(ring)
	var fade: Tween = ring.create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade.tween_method(ring.advance,0.0,1.0,.26)
	fade.tween_callback(ring.queue_free)

## 物件抛物线，阴影走地面，原图轻轻离开地面再落回。
class Flight extends Control:
	var art: Texture2D ## 随提交带来的静态印画。
	var start_at: Vector2 ## 起点。
	var land_at: Vector2 ## 终点。
	var extent: Vector2 ## 原画可用范围。
	var recalled: bool ## 回收时缩入工具栏。
	var lift: float ## 有限抛物高度。
	var phase: float = 0.0 ## 物理时间归一化进度。

	## 无参数。禁止瞬时图层阻挡投放。
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		advance(0.0)

	## [param t] 单调时间，主体位置缓出、拱顶和阴影同源。
	func advance(t: float) -> void:
		phase = t
		position = start_at.lerp(land_at,1.0-pow(1.0-t,2))
		queue_redraw()

	## 无参数。绘制局部接触影和一张原图。
	func _draw() -> void:
		var arch: float = sin(PI*phase) # 落点与起点处高度归零。
		var scale_art: float = lerpf(1.0,.79,phase) if recalled else lerpf(.83,1.0,phase)
		var art_size: Vector2 = extent*scale_art # 由指尖大小回落到场景大小。
		draw_set_transform(Vector2(0,extent.y*.30),0,Vector2(1,.27))
		draw_circle(Vector2.ZERO,maxf(2,extent.x*.25*(1-arch*.22)),Color(0.08,.09,.07,.25*(1-.4*arch)),true,-1,true)
		draw_set_transform(Vector2(0,-lift*arch),arch*.045*(-1 if land_at.x<start_at.x else 1))
		RiftBattleSkin.picture(self,Rect2(-art_size*.5,art_size),art)

## 两道断开的铜印在有限区域显现后淡去。
class Impression extends Control:
	var extent: Vector2 ## 格子或物件可见尺寸。
	var ink: Color ## 成败/动作的真实色。
	var phase: float = 0.0 ## 一次性时间。

	## 无参数。落点环没有点击面积。
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## [param t] 动画进度。
	func advance(t: float) -> void:
		phase = t
		queue_redraw()

	## 无参数。线条局限在目标周围。
	func _draw() -> void:
		var radius: float = maxf(3,extent.x*.42) # 常规格不超过格宽。
		var ratio: float = clampf(extent.y/maxf(1,extent.x),.24,1.0) # 适应细长物件和棋格。
		draw_set_transform(Vector2.ZERO,0,Vector2(1,ratio)*(.74+.26*phase))
		var dye: Color = Color(ink,ink.a*(1-phase)) # 视觉延时完全独立于权威状态。
		for i: int in 4:
			var angle: float = PI*.5*i+.10+phase*.11
			draw_arc(Vector2.ZERO,radius,angle,angle+1.28,10,dye,2,true)
			draw_arc(Vector2.ZERO,radius-3,angle,angle+.24,4,Color(dye,.5*dye.a),1,true)
