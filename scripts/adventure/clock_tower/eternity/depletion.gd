## 时间枯竭。以植物仍在运动的原有关节为模板叠印白釉，不侵入变装、冰冻、受伤和转职材质。
extends "res://scripts/adventure/clock_tower/workforce/imprint.gd"

## 锁销敲到刻盘的一瞬，交给钟楼现有的声场按时间合并同类响声。
signal struck(cue: StringName,point: Vector2)

## 和静态白印共用原生部件采样，不复制植物节点。
const Print := preload("res://scripts/adventure/clock_tower/workforce/imprint.gd")
## 受击时刻留在空气中的一张短曝光。与宿主一起进入战场的深度排序。
var fleeting: Print
## 从植物到光源的局部方向，低特效时为零。
var escape := Vector2.ZERO
## 距上一次剥离的秒数，负数表示影子已经消散。
var elapsed := -1.
## 一次动作中最多抽离半格，不遮盖邻格。
const FADE := .582
## 同一株植物只保留一份独立计时源。
var host: Plant000Base
## 层数对应失去的十分之一基速。
var layers := 0
## 直接读取原骨架的可见部件，随躯干一同被跨层带走。
var plates: Array[Sprite2D] = []
## 局部的苍白程度。
var veil := ShaderMaterial.new()
## 新增一层的光点衰减时间。
var impulse := .0
## 留在原生托盘图集里的十齿弧，随骨架和承台一起遮挡。
var mark: Node2D
## 弹出的沙漏单独跟随脚点。托盘与弹道各在独立的三维平面上，只改图集内部的层号无法错开两者。
var flash: Node2D
## 对应钟门上的沙漏、游丝、十枚短刻和停摆锁销。
var dial := ShaderMaterial.new()
## 这一格的流沙正在显示的层数，零表示只保留脚边刻度。
var notch := 0
## 当前沙漏的亮起时长，使用观者秒，避免快进一闪而过。
var age := .0
## 同帧收到多层时，各层独占的最短秒数。末层仍享有完整驻留。
const PITCH := .147
## 低特效保留读数与停摆，撤去喷射物和额外曝光。
var plain := false
## 同场逆转时，沙漏依次随三道反照回收。
var relay := false
## 沙漏靠近左肩或右肩。只在亮起前判断一次，不来回跳动。
var flank := -1.
## 同一株各关节轮流复用的四角坐标，直接给白釉提供相对脚点的位置。
var corners := PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
## 对应当前原生纹理的四个取样角，来自精灵的真实帧区。
var texels := PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
## 整片共用一个透明度，跟随原关节的显隐。
var tint := PackedColorArray([Color.WHITE])
## 低速采样白影，主体仍以原动画帧率前进。
var hold := .0

## 在 [param p] 首次枯竭时挂至躯干，躯干销毁时自动销毁。
func mount(p: Plant000Base) -> void:
	host = p
	# 压扁时身体会复制脚本和现有子节点。只有真身安装枯竭效果时才创建这对图层。
	mark = Node2D.new()
	flash = Node2D.new()
	veil.shader = preload("res://shaders/adventure/clock_tower/depletion.gdshader")
	material = veil
	z_index = 1
	host.body.add_child(self)
	dial.shader = preload("res://shaders/adventure/clock_tower/hour_mark.gdshader")
	mark.material = dial
	mark.z_index = 1
	mark.draw.connect(_dial)
	add_child(mark)
	flash.top_level = true
	flash.material = dial
	flash.z_index = 818 # 普通弹道之上、怀表层和近景飞翼之下。
	flash.draw.connect(_strike)
	flash.hide()
	add_child(flash)

## [param radial] 是从擒纵光心指向植株脚点的向量。反求三道逆行波经过的秒数。
## 解 r/1297=(1-u)(1-0.392u)，根取上半行程，外侧先显。与 escapement.gdshaderinc 使用同一簇波前。
static func arrival(radial: Vector2) -> float:
	var a := radial.angle() # 拱肋折光以光心归一，避免正好沿一行或一列同时亮起。
	var d := radial.length()*(1.+.041*sin(3.*a+.328)+.018*cos(13.*a)+.082*sin(a)) # 世界像素。
	var u := (1.392-sqrt(.608*.608+1.568*clampf(d/1297.,.0,1.)))/.784 # 单段齿程内解的比例。
	var tooth := 0 if d>566. else 1 if d>343. else 2 # 远、中、近三段各有一次清楚的起音。
	return maxf(.0,.319*(float(tooth)+1.308*u-.222))

## 从 [param suns] 中只检查尚能拾取的阳光。左肩被遮而右肩空着时，沙漏朝另一边弹出。
func _shoulder(suns: Node) -> float:
	if not is_instance_valid(suns):
		return -1.
	var left := INF # 与左肩相邻阳光之间的最小间隔。
	var right := INF # 右侧有另一枚阳光时优先用空档较大的一边。
	for item: Node in suns.get_children(): # 只在新一次曝光时查询。
		if item is Sun and not item.collected and item.is_visible_in_tree():
			var offset: Vector2 = item.global_position-global_position # 以根部为零点。
			left = minf(left,offset.distance_squared_to(Vector2(-32.,-41.)))
			right = minf(right,offset.distance_squared_to(Vector2(32.,-41.)))
	return 1. if left<45.*45. and right>left else -1.

## 以记录簿中结算后的 [param count] 层更新白影。十层钳在零速，倒带允许从完全停滞中恢复。
## [param pull] 指向当帧收去时间的位置。零向量保留读数而关闭短曝光。
## [param gain] 是恢复快照后真正扣走的层数，十层继续受击时为零。
## [param delay] 为等待回拨波峰的秒数，负值即时亮起。[param suns] 是拾取物容器，只读阳光位置。
func reveal(count: int,pull: Vector2,gain: int,delay: float,suns: Node) -> void:
	if gain<=0 and count==layers:
		return
	var before := count-gain # 越过回拨边界时不用回拨前的旧层数起算。
	if count!=layers:
		host.set_action_slowdown(get_instance_id(),(10-count)*.1,true)
		veil.set_shader_parameter("spent",count*.1)
	plain = pull.is_zero_approx()
	if gain>0 and (notch==0 or before!=layers or (notch==layers and age>=PITCH)):
		notch = before+1
		relay = delay>=.0
		age = -maxf(delay,.0)
		flank = _shoulder(suns)
		flash.queue_redraw()
		dial.set_shader_parameter("flank",flank)
		dial.set_shader_parameter("relay",relay)
	elif gain<=0:
		notch = 0
	layers = count
	_set_dial()
	impulse = 1.
	hold = .0
	plates.clear()
	var top := .0 # 取当前骨架的最高点。矮小菌类和坚果上的分界都能爬到头顶。
	var inv := global_transform.affine_inverse() # 去掉场景镜头与板面位移。
	for part: Sprite2D in host.body.find_children("*","Sprite2D",true,false): # 动态换装时再次取得实际装配。
		plates.append(part)
		if part.is_visible_in_tree() and part.texture!=null and part.modulate.a*part.self_modulate.a>.03:
			var region := (inv*part.global_transform)*part.get_rect() # 只读本帧的零件包围盒。
			top = minf(top,region.position.y)
	veil.set_shader_parameter("height",clampf(-top,29.,104.))
	if not pull.is_zero_approx():
		escape = pull
		elapsed = .0
		if not is_instance_valid(fleeting):
			fleeting = Print.new()
			var print_ink := ShaderMaterial.new() # 脱离的白釉沿纵向羽化。
			print_ink.shader = veil.shader
			fleeting.material = print_ink
			add_child(fleeting)
			fleeting.draw.connect(_expose)
		fleeting.position = Vector2.ZERO
		fleeting.visible = true
		(fleeting.material as ShaderMaterial).set_shader_parameter("release",.0)
		fleeting.queue_redraw()
	queue_redraw()

## 新亮起的沙漏优先于常驻刻度。同拍用实际结算后的层数决定位次。
func prominence() -> int:
	return layers+(16 if notch!=0 and age>=.0 else 0)

## 同格叠种时只显示 [param selected] 的读数，短曝光跟随原骨架当帧的脚点。
func place(selected: bool) -> void:
	mark.visible = selected
	_align()

## 齿弧由摄像机投影后的真实托盘承载。共同材质用白色顶点标识刻度，黑色顶点标识弹出的沙漏。
func _dial() -> void:
	mark.draw_rect(Rect2(-56.,-46.,60.,56.),Color.WHITE)

## 沙漏只覆盖弹出一侧的薄轮和碎金范围，另一侧的发射口留空。
func _strike() -> void:
	flash.draw_rect(Rect2(-110. if flank<.0 else -56.,-122.,166.,151.),Color.BLACK)

## [member flash] 仍随节点回收，只绕开关卡在绘制阶段对原生格子的离屏重定向。
func _align() -> void:
	flash.visible = notch>0 and age>=.0 and mark.is_visible_in_tree()
	if flash.visible:
		flash.global_position = global_position

## 每个时标的前端是刚被收走的一层，十层单独留出锁针的一拍。
func _set_dial() -> void:
	_align()
	var lit := notch>0 and age>=.0 # 等候波前时只照亮根部刚生效的刻度。
	dial.set_shader_parameter("dial",Vector4(layers,notch if lit else 0,maxf(age,.0),float(plain)))

## [param seconds] 是这一帧的观者秒。同一帧扣走多层或三束圣光同时扫中时，按序点亮每一层。
func _advance_dial(seconds: float) -> void:
	var fresh := age<.039 # 碎金刚要张开，首个顶针尚未敲下。
	age += seconds
	if age>=PITCH and notch<layers:
		# 一帧最多推进一层。短暂停顿后从冲压点继续，使中间层也能真正画出来。
		age = minf(age-PITCH,.073)
		notch += 1
		fresh = true
	if fresh and age>=.039 and mark.is_visible_in_tree():
		struck.emit(&"standstill" if notch==10 else &"notch",global_position)
	var end := (1.036 if notch==10 else .716)*(.66 if relay else 1.) # 回拨时给下一齿的沙漏让位。
	if age>=end:
		notch = 0
	_set_dial()

## 只在真正失去一层时刻印一次部件，不跟进下一帧的攻击姿势。叠加新层时以最新一次为准。
func _expose() -> void:
	var inv := global_transform.affine_inverse() # 板面旋转之前的局部姿势。
	for part: Sprite2D in plates: # 装备和替换贴图仍按原图集坐标取样。
		if is_instance_valid(part) and part.is_visible_in_tree() and part.texture!=null and host.body.is_ancestor_of(part):
			fleeting.impress(part,inv*part.global_transform)

## [param delta] 是流逝的世界秒。停止的原件无需反复重绘，仍保留生命结束时的拆卸。
func _process(delta: float) -> void:
	if not is_instance_valid(host) or host.is_death or host.is_queued_for_deletion():
		queue_free()
		return
	if notch>0:
		_advance_dial(delta/maxf(1.,Engine.time_scale))
	if elapsed>=.0:
		elapsed += delta
		if elapsed>=FADE:
			elapsed = -1.
			fleeting.hide()
		else:
			var step := elapsed/FADE # 刚离体时慢，向光心抬升后迅速散失。
			fleeting.position = escape*(7.4*step+43.2*step*step)
			(fleeting.material as ShaderMaterial).set_shader_parameter("release",step)
	if impulse>.0:
		impulse = maxf(.0,impulse-delta*3.9)
		veil.set_shader_parameter("pulse",impulse*impulse)
	hold -= delta
	if hold<=.0:
		hold = .083 if layers>=10 else .032
		queue_redraw()

## 使用源精灵的真实区域、翻转及当前帧。多次浅印沿同一方向错开，十层时白影与本体重合。
func _draw() -> void:
	# 受碾时躯干的动画副本会先入树，不携带原株和白釉部件。
	if plates.is_empty() or not is_instance_valid(host):
		return
	var inv := global_transform.affine_inverse() # 所有白影沿画面竖轴留下同方向延迟。
	var delay := Vector2(-.63,-1.47)*(1.-layers*.1+impulse) # 升阶时短暂脱开，落印后和本体对齐。
	var body := host.body # 此次曝光只沿同一副骨架读取。
	for part: Sprite2D in plates: # 已掉落或更换的局部不会单独留在空中。
		if not is_instance_valid(part) or not part.is_visible_in_tree():
			continue
		var image := part.texture # 只持有本次绘制时的真实关节贴图。
		if image == null or not body.is_ancestor_of(part):
			continue
		var frame := inv*part.global_transform # 当前关节相对于躯干的真实姿态。
		frame.origin += delay
		_glaze(part, frame, image)

## 从当前 [param image] 取 [param part] 的实际图集帧和镜像，按 [param frame] 将四角放到以根为原点的同一平面。
## 避免用关节自身的局部纵坐标判断枯竭深度。翻面和升降时，分界严格跟随承台与骨架。
func _glaze(part: Sprite2D, frame: Transform2D, image: Texture2D) -> void:
	var area := part.get_rect() # 精灵中心、偏移与单帧大小。
	var a := Vector2.ZERO # 整张关节图左上角。
	var b := Vector2.ONE # 整张关节图右下角。
	if part.region_enabled or part.hframes != 1 or part.vframes != 1 or image is AtlasTexture:
		var region := part.region_rect if part.region_enabled else Rect2(Vector2.ZERO,image.get_size()) # 实际的取样区域。
		region.size /= Vector2(part.hframes,part.vframes)
		region.position += Vector2(part.frame_coords)*region.size
		while image is AtlasTexture: # 多层图集逐级回到整图，避免借到邻近零件。
			var atlas := image as AtlasTexture # 裁框外若有留白则需要等量裁掉几何。
			if atlas.atlas==null:
				return
			var slice := Rect2(atlas.margin.position,atlas.get_size()-atlas.margin.size) # 图像真正占据的区域。
			var clipped := region.intersection(slice) # 相交前按精灵朝向调整可见的四角。
			if not clipped.has_area():
				return
			area.position.x += region.end.x-clipped.end.x if part.flip_h else clipped.position.x-region.position.x
			area.position.y += region.end.y-clipped.end.y if part.flip_v else clipped.position.y-region.position.y
			area.size = clipped.size
			region = Rect2(clipped.position+atlas.region.position-slice.position,clipped.size)
			image = atlas.atlas
		var size := image.get_size() # 图集展开后的实际纹理尺寸。
		a = region.position / size # 左上角纹理坐标。
		b = region.end / size # 右下角纹理坐标。
	if part.flip_h:
		var u := a.x # 只交换取样端点，保持关节在原来位置。
		a.x = b.x
		b.x = u
	if part.flip_v:
		var v := a.y # 同样处理纵向反射。
		a.y = b.y
		b.y = v
	texels[0] = a
	texels[1] = Vector2(b.x,a.y)
	texels[2] = b
	texels[3] = Vector2(a.x,b.y)
	corners[0] = frame*area.position
	corners[1] = frame*Vector2(area.end.x,area.position.y)
	corners[2] = frame*area.end
	corners[3] = frame*Vector2(area.position.x,area.end.y)
	tint[0] = Color(1.,1.,1.,part.modulate.a*part.self_modulate.a)
	draw_primitive(corners,tint,texels,image)

## 关卡结算或首领离场只移除自身的慢速来源。
func clear() -> void:
	if is_instance_valid(host) and not host.is_death:
		host.set_action_slowdown(get_instance_id(),1.,true)
	queue_free()
