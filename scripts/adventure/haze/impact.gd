## 镜头受力和溅在玻璃上的污物。震动由各个爆心投影决定，污物一经撞上便留在镜片坐标上。
extends SubViewport

## 场景实际使用的画幅，逻辑像素。
const FRAME := Vector2(1066,600)
## 以半分辨率绘制的镜面。红通道存泥，绿通道存血，蓝通道存半透明污水。
var film := Node2D.new()
## 每一条记录保存一次撞击的来向、溅射批次和时刻。
var marks: Array[Dictionary] = []
## 下一次刷新下淌的泥水的时刻，单位秒。
var refresh_at := .0
## 上帧是否有残留，用于最后一次擦净镜片。
var dirty := false
## 场景后处理。
var air: ShaderMaterial
## 沿爆点和垂直方向的平移、滚转和退缩量。
var jolt := Vector4.ZERO
## 运动模糊方向，按全画幅归一。
var streak := Vector2.ZERO
## 直接闪光、失焦、黑边和滞留的灼斑。
var burn := Vector4.ZERO
## 画面上最亮的爆点或照明弹。
var glare := Vector2(.5,.5)
## 过场的冲击直接传递给相机，接管后只推移画面。
var story := false
## 沿用全局弱化设置。
var reduced := false

## 绑定 [param surface] 的屏幕材质，只在泥水运动时刷新镜面。
func setup(surface: ShaderMaterial) -> void:
	air = surface
	reduced = Global.config_service.optional_rendering_disabled
	size = Vector2i(288,162)
	canvas_transform = Transform2D.IDENTITY.scaled(Vector2(.5,.5))
	disable_3d = true
	transparent_bg = true
	handle_input_locally = false
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var ink := CanvasItemMaterial.new() # 同一处血泥混合时加深吸光。
	ink.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	film.material = ink
	film.draw.connect(_spatter)
	add_child(film)
	air.set_shader_parameter(&"lens",get_texture())

## [param age] 为过场秒数，切入实战时清除过场未落下的泥点。
func begin(age: float) -> void:
	if story and age<.0:
		marks.clear()
	story = age>=.0
	jolt = Vector4.ZERO
	streak = Vector2.ZERO
	burn = Vector4.ZERO
	glare = Vector2(.5,.5)
	if story:
		var pass_by := smoothstep(2.6,3.65,age)*(1.-smoothstep(3.69,4.45,age)) # 近机掠过时仅持续地轻颤。
		jolt = Vector4(.0022*sin(age*49.),.0064*cos(age*62.),.0065*sin(age*36.),.004)*pass_by
		var splash := maxf(.0,age-2.313) # 近处弹头穿过积水，只带来极短的抖动。
		burn.y = maxf(burn.y,.29*exp(-splash*6.31)*smoothstep(.0,.048,splash))
		var flare := age-8.68 # 开伞瞬间天空先失去层次，随后才看清坠机。
		burn.x = .62*smoothstep(.0,.124,flare)*exp(-4.9*maxf(.0,flare-.123))
		glare = Vector2(.761,.143)

## [param pixel] 为爆心投影，[param age] 为引爆后秒数，[param power] 为传到相机的冲量，[param delay] 为气浪迟于闪光的时间。
func hit(pixel: Vector2,age: float,power: float,delay: float) -> void:
	if age<.0 or age>1.89:
		return
	var source := (pixel/FRAME).clamp(Vector2(-.2,-.2),Vector2(1.2,1.2)) # 越过近裁剪面的碎片不改变冲击来向。
	var peak := power*exp(-maxf(.0,age-.032)*13.1) # 保证低帧率下第一帧也能捕捉起爆光。
	if peak>burn.x:
		glare = source
		burn.x = peak
	if not story:
		power *= 1.-.12*smoothstep(.0,.31,age)
	var t := age-delay # 压力到达后第一下为单向的推撞。
	if t<.0:
		return
	var side := clampf(3.56*(source.x-.5),-1.,1.) # 源自右侧的爆炸将机身向左拧。
	var lift := .84+clampf(source.y-.5,-.23,.31) # 地面越近，抬头越猛。
	var slam := (1.-exp(-t*72.))*exp(-t*9.53) # 先后坐、触底、回摆。
	var recoil := sin(31.2*t+.37)*exp(-t*5.69)*(1.-exp(-t*56.)) # 反向回弹，跟随后坐力衰减。
	var shiver := exp(-t*4.89)*(1.-exp(-t*15.)) # 撞击传给机身的高频余颤。
	var stumble := smoothstep(.19,.365,t)*(1.-smoothstep(.397,1.11,t)) # 被压倒后镜头朝向脚边。
	var x := -side*(.059*slam+.033*recoil)+(.012*sin(t*63.)+.007*cos(t*39.))*shiver # 画幅水平方向的平移比例。
	var y := -lift*(.107*slam+.073*recoil-.057*stumble)+(.036*cos(t*73.)-.018*sin(t*49.))*shiver # 仰头和俯身叠加后的垂直平移比例。
	var roll := side*(.173*slam+.059*recoil-.077*stumble)+.022*shiver*sin(t*46.) # 机身偏转角，单位弧度。
	jolt += Vector4(x,y,roll,.116*slam-.047*stumble)*power
	streak += Vector2(side*.022,.043*lift)*(recoil*1.26+slam)*power
	burn.y = maxf(burn.y,power*(.49*slam+.71*shiver+.167*stumble))
	burn.z = maxf(burn.z,power*smoothstep(.045,.168,t)*exp(-3.016*maxf(.0,t-.213)))
	burn.w = maxf(burn.w,power*exp(-4.63*t))

## 将过场位移施加给 [param camera]，使废墟、积水倒影和远处天空都能产生视差。
func move_camera(camera: Camera3D) -> void:
	var k := .14 if reduced else 1. # 减弱时保留方向。
	camera.position += Vector3(jolt.x*2.03,-jolt.y*.79,jolt.w*2.73)*k
	camera.rotation += Vector3(-jolt.y,-jolt.x*1.46,jolt.z)*k
	camera.fov += jolt.w*31.*k

## [param at] 处飞来的脏水在 [param now] 秒撞上镜片。[param strength] 决定数量，[param blood] 混入血色，[param graze] 表示子弹掠过浅水。
func soil(at: Vector2,now: float,strength: float,blood: bool,graze: bool=false) -> void:
	if reduced:
		return
	if marks.size()>=3:
		marks.pop_front()
	var side := 1. if at.x>=533. else -1. # 近侧积泥多，远侧只有斜飞的细粒。
	var key := int(91.+absf(at.x*.17+at.y*.37)) if not story else (1607 if blood else 216) # 过场的飞溅方向可重复。
	marks.append({"at":at/FRAME,"born":now,"power":strength,"blood":blood,"graze":graze,"key":(1097 if graze else key),"side":side,"age":.0})
	refresh_at = now

## [param now] 是当前场景秒数。处理叠加上限和残留，阵地中央只短时失焦。
func finish(now: float) -> void:
	var push := Vector2(jolt.x,jolt.y).limit_length(.081)*.68 # 实战中的画面偏移不越过一格。
	air.set_shader_parameter(&"jolt",Vector4.ZERO if story else Vector4(push.x,push.y,clampf(jolt.z,-.074,.074),absf(jolt.w)))
	air.set_shader_parameter(&"streak",streak.limit_length(.067))
	air.set_shader_parameter(&"burn",burn.min(Vector4(1.24,.98,1.,1.)))
	air.set_shader_parameter(&"glare",glare)
	var active := false # 空闲时禁止刷新取样用的视口。
	for i: int in range(marks.size()-1,-1,-1): # 逆序淘汰已流干的印迹。
		var s := marks[i] # 污迹参数。
		s.age = (now-float(s.born))*(1.83 if s.graze else 1.)
		if s.age>5.62:
			marks.remove_at(i)
		elif s.age>=.0:
			active = true
	if active and (now>=refresh_at or not dirty):
		refresh_at = now+(.028 if marks.back().age<.54 else .084)
		film.queue_redraw()
		render_target_update_mode = SubViewport.UPDATE_ONCE
	elif dirty and not active:
		film.queue_redraw()
		render_target_update_mode = SubViewport.UPDATE_ONCE
	dirty = active
	air.set_shader_parameter(&"fouled",active)

## 飞溅由湿痕、成团的泥浆和随后滑下来的细股血水构成。每个溅点有独立的着镜时间。
func _spatter() -> void:
	var rand := RandomNumberGenerator.new() # 每次更新回放同一组空间采样。
	for s: Dictionary in marks: # 最多叠三次近爆。
		rand.seed = s.key
		var origin := Vector2(s.at)*Vector2(size)*2. # 镜头中心到爆心的方向用于拉长泥滴。
		var main := story and bool(s.blood) and not bool(s.graze) # 唯一一次正面迎上碎片的近爆。
		var age := float(s.age) # 按秒控制飞溅和干涸。
		var opacity := minf(1.,float(s.power))*(1.-smoothstep(1.87,5.6,age)) # 降雨稀释。
		for group: int in (21 if main else 8): # 相邻落点来自同一块炸散的湿土。
			var wet := bool(s.blood) and (group==1 or group==5 or group==13) # 少量污血分布在泥点中间。
			var side := float(s.side)*(-1. if group%3==1 else 1.) # 大块落在爆心一边。
			var u := rand.randf_range(.012,.269 if main else .124) # 实战让出中央种植区。
			var v := rand.randf_range(.15,1.06) # 风从下缘往上扫。
			if group==0:
				u = .057
				v = .829
			elif group==1:
				u = .117 if main else .039
				v = .694
			elif group==2:
				u = .089
				v = .269
			elif group==4:
				u = .006
				v = .907
			elif group==5:
				u = .163 if main else .041
				v = .148
			if s.graze:
				side = -1. if group<5 else 1.
				u = .119+.057*group if group<5 else .06
				v = .67+.049*group+.093*rand.randf()
				wet = group in [0,2,4]
			var center := Vector2(1.-u if side>.0 else u,v)*Vector2(size)*2. # 一簇的撞击中心。
			var axis := center-origin # 飞行方向。
			var tilt := axis.angle() # 污滴的斜向划痕。
			var scale := (float([2.38,1.73,1.02,.51,1.55,.87][group]) if group<6 else rand.randf_range(.29,.61))*(1. if main else .61) # 临近镜头的尺寸分布。
			if s.graze:
				scale *= .687
			var time := age-.018*float(group)-rand.randf_range(.0,.041) # 分批溅上。
			for i: int in (29 if main else 17): # 主体带出小液滴。
				var t := time-rand.randf_range(.0,.12 if i>4 else .032) # 接触后的秒数。
				var a := tilt+rand.randf_range(-.48,.48) # 尾迹散角。
				var d := rand.randf_range(-1.,1.) # 沿冲击方向的距离。
				var r := scale*(rand.randf_range(3.4,9.7) if i<4 else .92+3.8*pow(rand.randf(),2.)) # 头部半径。
				var offset := Vector2(d*(24. if i<4 else 101.),rand.randfn(.0,4. if i<4 else 14.)).rotated(a) # 侧方的卫星滴。
				var stretch := rand.randf_range(.91,2.21)+exp(-maxf(.0,t)*39.)*1.07 # 撞上后失速收圆。
				var run := rand.randf_range(.0,1.) # 湿泥有屈服阈值。
				var k := opacity*rand.randf_range(.49,1.06) # 印迹厚度。
				if t<.0:
					continue
				var flow := maxf(.0,t-.13)*maxf(.0,run-.48)*r*(6.07 if wet else 2.45) # 黏滞下淌。
				var start := center+offset # 镜面接触点。
				var pos := start+Vector2(.034*flow+.43*sin(flow),flow) # 流到的位置。
				var mix_in := Color(.022,k,.18*k) if wet else Color(k,.0,.23*k) # 以通道保存液体厚度。
				if flow>.83 or i<6:
					film.draw_set_transform(Vector2.ZERO)
					if i<6:
						var end := start-Vector2.from_angle(a)*r*(2.74+absf(d)*3.) # 向来向收尖的一根细痕。
						film.draw_line(end,start,mix_in*.76,r*(.476+.41*run),true)
					if flow>.83:
						film.draw_line(start,pos,mix_in*.81,r*.84,true)
				film.draw_set_transform(pos,a,Vector2(stretch,1.))
				film.draw_circle(Vector2.ZERO,r*(1.06+run*.42),Color(.0,.0,k*.31))
				film.draw_circle(Vector2.ZERO,r,mix_in)
		film.draw_set_transform(Vector2.ZERO)
