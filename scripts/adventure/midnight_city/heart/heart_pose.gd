## 都市之心直接拍摄墓地下游白爵士的原生身体，战场、倒影和联播共用同一帧动画。
extends Node2D

## 二阶段湿发和蓝瞳共用一张透明原画，白礼帽阶段保留墓地下游原貌。
const RAIN_FACE := preload("res://assets/adventure/zombies/white_duke/metropolis/rain_face.png")
## 全息屏、边缘光和倒影材质共用的画布尺寸。
const SIZE := Vector2i(960, 896)
## 舞台内的战场落脚点。
const FEET := Vector2(475, 788)
## 从舞台像素到世界坐标的比例，保留足够的头顶空间给踮脚舞步。
const SCALE := .26
## 墨镜和礼帽离开头部的过场秒数。
const CHANGEOVER := 4.16
## 两阶段都把眼部、雨滴和反光映射到同一边长的面部坐标。
const FACE_UNIT := 888.
## 墓地下游头骨的原始取景，只用于标定眼镜反光。
const HAT_FRAME := Rect2(-9., -12.5, 71., 71.)
## 以颈根为支点等比收小湿发肖像，向上留出衬衣领口。
const RAIN_FRAME := Rect2(1., -2.6, 54.67, 54.67)
## 横栅镜近侧镜片的中心，供新闻画面和镜头锁定。
const MASKED_GAZE := Vector2(415., 529.)
## 雨中近侧蓝瞳中心，与 wet_skin 中的高光一致。
const REVEALED_GAZE := Vector2(414., 526.)
## 施法顺序及名称取自当前遭遇的灯阵。
const Score := preload("heart_score.gd")
## 战斗、登场、升空与谢幕使用各自的时间轴。
enum Mode { LIVE, ARRIVAL, CROWN, FAREWELL }

## 只在本次遭遇内存在的原生角色摄影棚。
var studio := SubViewport.new()
## 接受原生受击、变色和高度偏移的本体。
var actor := Sprite2D.new()
## 跟随鞋底的甲板倒影。
var mirror := Sprite2D.new()
## 贴合鞋尖的短接触影。
var contact := ShaderMaterial.new()
## 主体的雨水和轮廓光材质。
var ink := ShaderMaterial.new()
## 由原生头部动画映射到舞台的面部坐标。
var skull := Transform2D.IDENTITY
## 揭面前原角色戴着的礼帽和墨镜，抛出时沿用其真实纹理和变换。
var accessories: Array[Sprite2D] = []
## 揭面曝光点已经到达，同一场不会再次穿回外套。
var bare := false
## 真实手指的舞台坐标，作为施法灯光起点。
var fingertip := Vector2.ZERO
## 演员在灯下的可见度，入场前为零。
var presence := 0.
## 每位白爵士拥有私有动画副本，由演出时钟手动推进。
var _player: AnimationPlayer
## 墓地下游原生关节的直接父节点。
var _parts: Node2D
## 镜头跟踪的头骨，不因揭面而换节点。
var _head: Sprite2D
## 施法手势原画。
var _hand: Sprite2D
## 远近两只舞鞋的脚尖。
var _toes: Array[Sprite2D] = []
## 换行舞步随移动距离推进，不受游戏倍速影响。
var _stride := 0.
## 衣物共用的雨水材质。纹理和运动方向分别取自实际的衣片。
var _fabric := ShaderMaterial.new()
## 溅水使用舞台坐标，和皮肤、倒影一起进入直播画面。
var _spray: Node2D
## 近侧肩头的迎雨面。
var _shoulder: Sprite2D
## 近侧袖口滴水处。
var _cuff: Sprite2D
## 使用演出时钟，暂停时雨珠不会在角色表面继续移动。
var _rain_time := 0.
## 揭面后一小段时间衣料逐渐浸透。
var _wetness := 0.
## 记录最近一次肩头溅水和袖口滴水的周期编号，负值表示尚未发生。
var _impact_cycle := -1
## 当前这簇水花的起点，水珠飞出后不随肩头摆动。
var _impact_origin := Vector2.ZERO
## 袖口上一滴水离开布料时对应的周期编号。
var _drip_cycle := -1
## 袖口水珠脱离瞬间的舞台坐标。
var _drip_origin := Vector2.ZERO


## 将 [param node] 已经装配好的原版身体送入透明视口，保留原有角色、动画播放器和特效。
func setup(node: WhiteDukeVisual) -> void:
	_player = node.player
	_player.stop()
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	# 私有动画库中的召唤回调由都市灯阵接管，防止同一拍重复触发音效和灯光。
	var library := _player.get_animation_library(&"") # 都市镜头不使用墓地传送，传送特效留在原世界画布。
	library.remove_animation(&"teleport_in")
	library.remove_animation(&"teleport_out")
	var point := _player.get_animation(&"point") # 原版白爵士在该片段中另加了召唤音轨。
	for track: int in point.get_track_count(): # 保留全部形变与手势轨。
		if point.track_get_type(track) == Animation.TYPE_METHOD:
			point.track_set_enabled(track, false)
	var halo := node.get_node("Phase2FX") as WhiteFlameSpotlightEffect # 沿用原版心跳，收窄雨夜色散。
	halo.modulate.a = .29
	halo._heartbeat_material.set_shader_parameter(&"refraction_gain", .24)
	studio.name = "DukeCostume"
	studio.size = SIZE
	studio.transparent_bg = true
	studio.disable_3d = true
	studio.gui_disable_input = true
	studio.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	node.add_child(studio)
	studio.add_child(self)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# 复用出生时的完整比例，只平移原场景脚点，不单独拉伸四肢。
	scale = node.scale / SCALE
	position = FEET + Vector2(8., -9.) * scale
	node.scale = Vector2.ONE
	var body := node.get_node("Body") as Node2D # 动画的所有轨道仍从 Body/BodyCorrect 开始。
	body.reparent(self, false)
	_player.root_node = _player.get_path_to(self)
	_parts = body.get_node("BodyCorrect")
	_head = _parts.get_node("Anim_head1")
	_hand = _parts.get_node("Zombie_Jackson_innerarm_hand")
	_toes = [_parts.get_node("Zombie_Jackson_outerleg_toe"), _parts.get_node("Zombie_Jackson_innerleg_toe")]
	accessories = [_parts.get_node("Anim_hair/WhiteDuke_Fedora"), _head.get_node("WhiteDuke_Glasses")]
	_install_projection(node)
	perform(0., 0., Mode.ARRIVAL, 0., -1, 0., Color.WHITE, 0.)


## 保留原头骨的全部动画关键帧，仅在揭面时切换湿发和表情。
func _fit_face() -> void:
	_parts.get_node("Anim_hair").hide()
	_parts.get_node("Anim_head2").hide()
	_head.texture = null
	var face := Sprite2D.new() # 湿发、鼻梁和下颌都画在一张图上，随头骨整体旋转。
	face.name = "RainFace"
	face.texture = RAIN_FACE
	face.centered = false
	face.scale = Vector2.ONE * (RAIN_FRAME.size.x / RAIN_FACE.get_width())
	face.position = RAIN_FRAME.position
	_head.add_child(face)


## 将 [param node] 的实时投影放在原来的受击节点下。贴地影不参与全息投映。
func _install_projection(node: WhiteDukeVisual) -> void:
	var patch := ColorRect.new() # 脚下阴影在世界空间单独绘制。
	patch.name = "GroundContact"
	patch.size = Vector2(720., 164.)
	patch.position = patch.size * (-.5 * SCALE)
	patch.scale = Vector2.ONE * SCALE
	patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	patch.visibility_layer = 2
	contact.shader = preload("contact.gdshader")
	patch.material = contact
	node.add_child(patch)
	ink.shader = preload("downpour.gdshader")
	for piece: Sprite2D in [mirror, actor]: # 同一人只拍一次，避免倒影与手势错帧。
		piece.texture = studio.get_texture()
		piece.centered = false
		piece.offset = -FEET
		piece.scale = Vector2.ONE * SCALE
		piece.material = ink
		piece.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		node.add_child(piece)
	mirror.name = "WetDeck"
	mirror.material = ink.duplicate() as ShaderMaterial
	(mirror.material as ShaderMaterial).set_shader_parameter(&"reflection", true)
	mirror.scale.y = -SCALE * .53
	actor.name = "Conductor"


## 在原生头骨上揭面，脱下外套，复用原版袖型作为深色衬衫。全程沿用一阶段的手势、四肢和步态。
func unmask() -> void:
	if bare:
		return
	bare = true
	_fit_face()
	_fabric.shader = preload("rain_fabric.gdshader")
	_shoulder = _parts.get_node("Zombie_Jackson_outerarm_upper/WhiteDuke_near_upper")
	_cuff = _parts.get_node("Zombie_outerarm_lower/WhiteDuke_near_lower")
	_spray = Node2D.new()
	_spray.name = "RainSpray"
	_spray.z_index = 5
	studio.add_child(_spray)
	_spray.draw.connect(_draw_spray)
	# 原生上臂和前臂纹理是透明锚点，袖片必须随手臂保留。
	_parts.get_node("Zombie_Jackson_body1/WhiteDuke_undercoat").hide()
	_parts.get_node("Zombie_Jackson_body1/WhiteDuke_back_continuous").hide()
	for prop: Sprite2D in accessories: # 揭面时道具改由镜头节点抛出。
		prop.hide()
	for part: Sprite2D in _parts.get_children(): # 原衣褶、领结和明暗关系仍来自原装内搭。
		var label := String(part.name) # 只给衣料着色，保留白手套和舞鞋。
		if label.ends_with("upper") or label.ends_with("lower") or label.ends_with("body2"):
			if label.contains("arm"):
				part.modulate = Color("65769a")
				for sleeve: Sprite2D in part.get_children(): # 实际衣袖是手臂锚点的子图。
					sleeve.material = _fabric
			else:
				part.modulate = Color("44465f")
				part.material = _fabric
		elif label.ends_with("body1"):
			part.modulate = Color("56638a")
			part.material = _fabric
		elif label.ends_with("colar"):
			part.modulate = Color("bd5960")
			part.material = _fabric


## 肩峰溅起的几滴雨沿短弧落回布面，袖口的水滴向下脱离。所有位移均为舞台像素。
func _draw_spray() -> void:
	if _wetness <= .0:
		return
	var pulse := _rain_time * 2.86 # 每秒落在肩上的可见大雨滴数。
	var cycle := floori(pulse) # 同一次打击锁定落点，避免水花左右跳动。
	var age := (pulse - cycle) / 2.86 # 落雨前摇与飞溅共用的局部秒数。
	var origin := _shoulder.to_global(Vector2(10. + 3. * sin(cycle * 8.9), 2.)) # 袖山的原图局部坐标。
	var glint := Color(.81, .94, 1., .96 * _wetness) # 雨滴迎光的一侧偏冷白。
	if age < .055:
		var point := origin + Vector2(-238., -828.) * (.055 - age) # 风向与城市斜雨相同。
		_spray.draw_line(point - Vector2(5., 18.), point, glint, 3.1, true)
	elif age < .235:
		if cycle != _impact_cycle:
			_impact_cycle = cycle
			_impact_origin = origin
		var t := age - .055 # 溅开后的秒数。
		glint.a *= 1. - smoothstep(.06, .18, t)
		for index: int in 3: # 三粒水的初速和弹起高度略有不同。
			var speed := Vector2(128. * index - 73., -163. - 67. * sin(cycle * 3.3 + index)) # 初始像素速度。
			var arc := _impact_origin + speed * t + Vector2.DOWN * 1130. * t * t # 向下的重力加速度。
			var tangent := speed + Vector2.DOWN * 2260. * t # 水珠沿当前速度方向轻微拉长。
			_spray.draw_line(arc - tangent * .031, arc, glint, 4.6 - .48 * index, true)
	var drip := (_rain_time + .13) / .64 # 袖口汇水后每隔约半秒滴落。
	var release := floori(drip) # 本次积水所属周期。
	var falling := (drip - release) * .64 - .14 # 负值时水珠还贴在袖扣上。
	if falling >= .34:
		return
	if release != _drip_cycle or falling < .0:
		_drip_origin = _cuff.to_global(Vector2(11., 18.))
		if falling >= .0:
			_drip_cycle = release
	var duration := maxf(falling, .0) # 只在脱离后计算自由落体。
	var drop := _drip_origin + Vector2(44., 1080. * duration) * duration # 下落带少量侧风。
	var alpha := _wetness * smoothstep(-.14, .0, falling) * (1. - smoothstep(.21, .34, duration)) # 到裤脚前淡出。
	_spray.draw_line(drop - Vector2(0., 4. + 31. * duration), drop, Color(.7, .89, 1., .87 * alpha), 4.2, true)
	_spray.draw_circle(drop, 2.8, Color(.86, .95, 1., alpha), true, -1., true)


## 将舞台上的 [param anchor] 投影到战场，升空时跟随原生抬升高度。
func deck_point(anchor: Vector2) -> Vector2:
	return actor.to_global(anchor - FEET)


## 返回镜头和新闻联播共用的近侧眼睛位置。
func gaze_point() -> Vector2:
	return skull * (REVEALED_GAZE if bare else MASKED_GAZE)


## 在原动画 [param clip] 上取 [param at] 秒的姿势。用 [param dt] 过渡片段，定位时直接取帧。
func _sample(clip: StringName, at: float, dt: float) -> void:
	if _player.assigned_animation != clip or not _player.is_playing():
		_player.play(clip, .14 if dt > 0. else 0.)
	var frame := clampf(at, 0., _player.current_animation_length - .001) # 避免触发墓地下游的结束回调。
	var step := minf(frame, dt * maxf(0., _player.speed_scale)) # 让跨片段混合只消耗实际经过的时间。
	_player.seek(frame - step)
	_player.advance(step / _player.speed_scale if step > 0. else 0.)


## 将 [param beat] 的起落和 [param action] 的主拍映射到整套原生舞步，使用 [param dt] 秒过渡。
func _conduct(beat: float, action: int, dt: float) -> void:
	if action == Score.Act.LOST:
		var cover := smoothstep(-.73, 0., beat) # 迷惘在重拍挡住视线，停留后再放手。
		_sample(&"armraise", .35 * cover + .48 * smoothstep(.52, 1.42, beat), dt)
	elif action == Score.Act.FIRE or action == Score.Act.ABYSS:
		var start := .29 if action == Score.Act.FIRE else .52 # 横扫和下压在同一舞步的不同位置发力。
		var phase := start * smoothstep(-.68, 0., beat) + (.83 - start) * smoothstep(.0, 1.07, beat) # 抬起再落下。
		_sample(&"armraise", phase, dt)
	else:
		var release := .83 if action == Score.Act.HUNGER else .48 # 召唤比指认的停拍更长。
		var peak := WhiteDukeVisual.SUMMON_POSE_PEAK # 原动画换成伸指手型的准确时刻。
		var lift := smoothstep(-.76, 0., beat) * (1. - smoothstep(release, 1.47, beat)) # 收势时沿同一条弧线放下手。
		_sample(&"point", peak * lift, dt)


## 按 [param scene] 选择片段，[param beat] 为幕内或施法秒数，[param action] 为技能编号。
## [param now] 是主时钟，[param dt] 为帧间隔，[param stride] 是本帧换行位移。
func _direct(now: float, dt: float, scene: int, beat: float, action: int, stride: float) -> void:
	presence = 1.
	match scene:
		Mode.ARRIVAL:
			presence = smoothstep(1.36, 2.14, beat)
			if beat >= 2. and beat < 3.94:
				_sample(&"armraise", .83 * smoothstep(2., 3.94, beat), dt)
				return
			if beat >= 3.94 and beat < 6.45:
				_conduct(beat - 4.63, Score.Act.HUNGER, dt)
				return
		Mode.CROWN:
			var reach := smoothstep(1.96, 3.78, beat) * (1. - smoothstep(4.19, 4.8, beat)) # 白闪时手掠过帽檐。
			_sample(&"armraise", .35 * reach, dt)
			return
		Mode.FAREWELL:
			# 原倒地片段后段用于无头的普通僵尸。白爵士在身体仍完整的最后一拍消散。
			_sample(&"death", 1.73 * smoothstep(.0, 3.3, beat), dt)
			return
		Mode.LIVE:
			if action >= 0 and beat >= -.8 and beat < 1.5:
				_conduct(beat, action, dt)
				return
			if absf(stride) > .01:
				_stride = fposmod(_stride + absf(stride) / 139., 1.)
				_sample(&"walk", _stride * _player.get_animation(&"walk").length, dt)
				return
	var cycle := _player.get_animation(&"moonwalk").length # 待机和墓地下游使用相同的循环和默认速度。
	_sample(&"moonwalk", fposmod(now * _player.speed_scale, cycle), dt)


## 用 [param now] 和 [param dt] 秒更新 [param scene] 表演。[param beat] 为相对时间，
## [param action] 为技能编号，[param stride] 为换行位移。[param hue] 和 [param kick] 控制轮廓光与重拍。
func perform(now: float, dt: float, scene: int, beat: float, action: int, stride: float, hue: Color, kick: float) -> void:
	_direct(now, dt, scene, beat, action, stride)
	var frame := RAIN_FRAME if bare else HAT_FRAME # 眼部光效与当前画幅同尺度。
	skull = _head.global_transform * Transform2D(0., frame.size / FACE_UNIT, 0., frame.position)
	if bare:
		_rain_time = now
		_wetness = smoothstep(CHANGEOVER, CHANGEOVER + .68, beat) if scene == Mode.CROWN else 1.
		_fabric.set_shader_parameter(&"weather", Vector3(now, _wetness, kick))
		_fabric.set_shader_parameter(&"lamp", hue)
		_spray.queue_redraw()
	var tip := Vector2(13., 2.) if _hand.texture.get_height() == 31 else _hand.get_rect().get_center() # 伸指时出光对准食指。
	fingertip = _hand.to_global(tip)
	var vanish := smoothstep(3.11, 3.74, beat) if scene == Mode.FAREWELL else 0. # 谢幕消散。
	for mat: ShaderMaterial in [ink, mirror.material]: # 身体与倒影处于同一束光中。
		mat.set_shader_parameter(&"seconds", now)
		mat.set_shader_parameter(&"head", Vector4(skull.origin.x, skull.origin.y, skull.get_rotation(), skull.x.length()))
		mat.set_shader_parameter(&"appearance", Vector4(float(bare), presence, vanish, kick))
		mat.set_shader_parameter(&"spill", hue)
	var touch := presence * (1. - smoothstep(.0, .17, vanish)) # 凌空和消散时渐隐脚底投影。
	if scene == Mode.CROWN:
		touch *= 1. - smoothstep(.07, .45, beat) * (1. - smoothstep(5.91, 6.36, beat))
	var near := _toes[0].to_global(_toes[0].get_rect().get_center()) - FEET # 近侧脚尖。
	var far := _toes[1].to_global(_toes[1].get_rect().get_center()) - FEET # 远侧脚尖。
	contact.set_shader_parameter(&"stance", Vector4(near.x, 0., far.x, -28.))
	contact.set_shader_parameter(&"touch", touch)
	actor.visible = presence > .001 and vanish < 1.
	mirror.visible = actor.visible and scene != Mode.CROWN
