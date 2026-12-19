## 钟表手艺的击发痕迹。轨迹沿受击实体的真实位移绘制，所有短弧共享一层战场画布。
extends Node2D

## 保留画布原有的 64 段抗锯齿内外缘，无需重复拆分多边形。
const Disc := preload("res://scripts/fx/canvas_disc.gd")
## 与首饰使用同一套珐琅和指针颜色。
const Dial := preload("res://scripts/adventure/clock_tower/workforce/dial.gd")
## 淬火后的薄金属边。
const GOLD := Color("ffcd68")
## 表盘冷光。
const BLUE := Color("67f9ff")
## 倒拨与掷表的蓝紫折射。
const VIOLET := Color("ba90ff")
## 已经落下的碎片与投影光圈，成熟即回收。
var rings: Array[Dictionary] = []
## 护门后方的角色。
var wards := {}
## 当前同拍的秒针。
var pulse := {}
## 植物脚下恢复速度的刻度。
var slows := {}
## 当前加速已过的秒数。
var elapsed := .0
## 同场战斗时间。
var clock := .0
## 上一次清屏前有没有残像。
var painted := false

## 只在首领对全场取样的同步调用中有效。怀表局部回溯仍用自己的时间曲线。
var escapement := Callable()
## 机芯和投出的表共用已装配的轴帽和锤头。仅本局持有，换装与复生均不复制顶点。
var fittings := Dial.Fittings.new()
## 指针的轴帽和针尖保持固定半径，仅随指针移动、变色。随当前战场释放。
var _hub: ArrayMesh
## 针尖使用独立半径，避免缩放改变羽化厚度。
var _tip: ArrayMesh
## 护盾主体共用的 28 点弧面。
var _ward: ArrayMesh
## 护盾流动高光的 7 点弧面。
var _shine: ArrayMesh
## 24 点扫弧、带墨边指针及两端铆钉组成同一枚报时指针，等到真的报时才装配。
var _chime: ArrayMesh
## 将 0.81 与 1.0 映射到整数色阶，报时时按实际亮度还原。
const CHIME_TINT := 200.0 / 255.0


## [param actor] 的位置已完成结算。移动回溯沿 [param path] 退回。[param alive] 为真时标记重生。
func rewind(actor: Zombie000Base,path: PackedVector2Array,alive: bool) -> void:
	if path.size()>1 and actor.zombie_type!=CharacterRegistry.ZombieType.Z065Loom:
		var image := preload("res://scripts/adventure/clock_tower/workforce/returning.gd").new() # 和本体进入同一行的深度比较。
		image.cast(actor,path,alive,escapement)
		if not alive:
			return
	_new(actor.global_position-Vector2(0,42),44. if alive else 33.,.812,BLUE if alive else VIOLET,2)

## [param p] 座钟基脚或发声钟心。
func strike(p: Vector2) -> void:
	_new(p,119.,.664,GOLD,0)

## [param p] 的金属机括脱扣。
func release(p: Vector2) -> void:
	_new(p,75.,.411,GOLD,1)

## 以 [param p] 为中心的怀表炸裂，[param step] 是当前实体间距。
func shatter(p: Vector2,step: float) -> void:
	_new(p,step*1.5,.977,BLUE,3)

## [param p] 为碎表击中的格点，[param step] 是该行格距。
func frost(p: Vector2,step: float) -> void:
	_new(p,step*1.5,.937,VIOLET,3)

## 创建一种极短的机芯反光。[param p] 中心，[param radius] 范围，[param span] 有效秒，[param color] 边光，[param kind] 运动类型。
func _new(p: Vector2,radius: float,span: float,color: Color,kind: int) -> void:
	rings.append({"point":p,"radius":radius,"age":.0,"span":span,"color":color,"kind":kind})

## [param p] 为投掷手所在位置，建立一个真的可翻转表盘。
func cast(p: Vector2) -> Dial:
	var dial := Dial.new() # 掷表使用干净的白色表面。
	dial.fittings = fittings
	dial.position = p
	dial.scale = Vector2.ONE*.7
	add_child(dial)
	return dial

## [param dial] 从 [param start] 到 [param end]，进度 [param t] 代入抛物线。表背会真实地转过画面。
func throw_to(dial: Dial,start: Vector2,end: Vector2,t: float) -> void:
	dial.position = start.lerp(end,t)-Vector2(.0,487.*t*(1.-t))
	dial.rotation = -t*TAU*1.2
	dial.scale = Vector2(.81*cos(3.*TAU*t),.81)
	dial.read(-TAU*t*2.)
	if t<.96 and posmod(int(t*120.),3)==0:
		_new(dial.position,12.,.237,VIOLET,1)

## [param delta] 为战斗秒，[param armor] 为铁门阴影，[param beat] 为本拍受益者，[param remaining] 决定共同对针的时刻。
func advance(delta: float,armor: Dictionary,beat: Dictionary,remaining: float) -> void:
	clock += delta
	elapsed = 1.5-remaining
	wards = armor
	pulse = beat
	for i: int in range(rings.size()-1,-1,-1): # 同帧可有复数炸裂。
		rings[i].age += delta
		if rings[i].age>=rings[i].span:
			rings.remove_at(i)
	var dirty := not (rings.is_empty() and wards.is_empty() and pulse.is_empty() and slows.is_empty()) # 空闲不送绘制命令。
	if dirty or painted:
		queue_redraw()
	painted = dirty

## 以 [param pos] 为轴，[param rad] 长度，[param angle] 方向，[param tint] 颜色的一根轻薄秒针。
func _needle(pos: Vector2,rad: float,angle: float,tint: Color) -> void:
	var v := Vector2.from_angle(angle) # 尖端与配重。
	var p := pos+rad*v # 正向细针顶点。
	draw_line(pos-rad*.21*v,p,Color(.09,.036,.11,tint.a*.81),4.1,true)
	draw_line(pos-rad*.21*v,p,tint,1.76,true)
	if _hub == null:
		_hub = Disc.light_mesh(2.54)
		_tip = Disc.light_mesh(1.96)
	draw_mesh(_hub, null, Transform2D(0.0, pos), tint)
	draw_mesh(_tip, null, Transform2D(0.0, p), Color(Color.WHITE, tint.a))


## 返回指向本地横轴的完整报时指针，保留原有扫过角度、描边和两枚销轴。
static func _chime_surface() -> ArrayMesh:
	var plate := Dial.Plate.new() # 第一次敲钟时在当局装配。
	var brass := Color(GOLD, CHIME_TINT) # 与报时的金色轮廓一致。
	var edge := -2.04 # 扫弧落后指针的弧度。
	plate.band(Vector2.ZERO, 25.0, edge, 0.0, 24, Color(GOLD, 0.81 * CHIME_TINT), 1.56)
	var tip := Vector2(31.0, 0.0) # 针尖相对钟心的径向位置。
	plate.mark(-0.21 * tip, tip, Color(0.09, 0.036, 0.11, 0.81 * CHIME_TINT), 4.1)
	plate.mark(-0.21 * tip, tip, brass, 1.76)
	plate.dot(Vector2.ZERO, 2.54, brass)
	plate.dot(tip, 1.96, Color(Color.WHITE, CHIME_TINT))
	return plate.complete()


## 护门的亮弧绘完才叠加报时。震动与亮度共用同一个钟声时间，初始偏角仍按实例计算。
func _draw_chime() -> void:
	if pulse.is_empty():
		return
	if _chime == null:
		_chime = _chime_surface()
	var t := elapsed # 公共钟声经过的游戏秒。
	var approach := 1.0 - smoothstep(0.0, 0.232, t) # 到达十二点时各自的偏角消失。
	var vibration := sin(t * 129.0) * 0.153 * exp(-5.0 * absf(t - 0.23)) # 对齐后齿隙余振。
	var offset := Vector2(approach * 4.0 * cos(t * 116.0), -62.0) # 只摇动报时指针。
	var alpha := 1.0 - 0.72 * smoothstep(0.29, 0.72, t) - 0.28 * smoothstep(1.26, 1.5, t) # 末尾逐渐熄灭。
	var tint := Color(1.0, 1.0, 1.0, alpha / CHIME_TINT) # 恢复顶点色中预留的亮度。
	for id: int in pulse: # 与原来按脉冲名单逐个绘制的顺序相同。
		var actor := instance_from_id(id) as Zombie000Base # 同步退场时跳过这一枚针。
		if not is_instance_valid(actor):
			continue
		var angle := -PI * 0.5 + approach * (2.24 + fposmod(float(id % 173) * 4.13, TAU)) + vibration # 每根针的初始方向。
		var placement := Transform2D(angle, actor.global_position + offset) # 与原生身体同一世界位置。
		draw_mesh(_chime, null, placement, tint)


## 保护、报时和减速不依赖屏幕坐标，移行后第一帧即可继续跟随。
func _draw() -> void:
	for id: int in wards: # 同一种门防御只出现一组淡蓝色铰链。
		var z := instance_from_id(id) as Zombie000Base # 死亡可与重绘同帧。
		if is_instance_valid(z):
			var at := z.global_position+Vector2(-23.,-63.) # 右侧缺口朝向庇护来源。
			var spin := sin(clock*3.+at.x*.037) # 边缘有沿队伍传播的反光。
			draw_set_transform(at,.0,Vector2(.58,1.))
			if _ward == null:
				_ward = Disc.arc_mesh(44., 4.27-2.09, 28, 2.2)
				_shine = Disc.arc_mesh(49., 3.38-2.99, 7, 2.3)
			draw_mesh(_ward, null, Transform2D(2.09, Vector2.ZERO), Color(BLUE, .46 + .17 * spin))
			draw_mesh(_shine, null, Transform2D(2.99 + spin * .68, Vector2.ZERO), Color(1., 1., .92, .91))
	draw_set_transform(Vector2.ZERO)
	_draw_chime()
	for id: int in slows: # 随三秒衰减逐步缺失的蓝紫刻线。
		var plant := instance_from_id(id) as Plant000Base # 地面透视跟随植株。
		if is_instance_valid(plant):
			var left := clampf((float(slows[id])-clock)/3.,.0,1.) # 本次掷表的剩余份额。
			draw_set_transform(plant.global_position+Vector2(0,-8),.0,Vector2(1.,.51))
			draw_arc(Vector2.ZERO,38.,-PI*.5,TAU*left-PI*.5,40,Color(VIOLET,.39+.43*left),3.,true)
			_needle(Vector2.ZERO,31.,TAU*left-PI*.5,Color(BLUE,.89*left))
	draw_set_transform(Vector2.ZERO)
	for flash: Dictionary in rings: # 在角色之上绘制极短的二次反光。
		_echo(flash)

## [param q] 包含一台机芯的触发点、最大半径和材质。表玻璃碎片按重力而非匀速散开。
func _echo(q: Dictionary) -> void:
	var t: float = q.age/q.span # 归一化时间。
	var p: Vector2 = q.point # 表盘中心。
	var color: Color = q.color # 由机械种类决定的反射。
	var r: float = q.radius*(1.-pow(1.-t,3.)) # 冲击波快速扩散后放缓。
	var light := (1.-t)*(1.-t) # 软衰减。
	if q.kind!=1:
		draw_set_transform(p,.0,Vector2(1.,.614 if q.kind!=2 else 1.))
		draw_arc(Vector2.ZERO,r,.0,TAU,64,Color(color,light*.21),8.,true)
		draw_arc(Vector2.ZERO,r,.0,TAU,64,Color(color,light),1.9,true)
		for i: int in range(12): # 反方向收拢的效应使用逆向指针。
			var v := Vector2.from_angle(TAU*i/12.-(1.-t)*(1.-t)) # 同一组放射状刻度。
			draw_line(r*v,(r+8.)*v,Color(color,light*.9),1.78,true)
		if q.kind>=2:
			_needle(Vector2.ZERO,r,-PI*.5+2.*TAU*light,Color(color,1.-t))
		draw_set_transform(Vector2.ZERO)
	if q.kind==1 or q.kind==3:
		for i: int in range(17 if q.kind==3 else 7): # 少数狭长的薄片。
			var v := Vector2.from_angle(i*2.401) # 金角分布。
			var shift := v*r*(.53+.51*sin(i*3.57)) # 反射面原先的位置。
			var tip := p+shift+Vector2(.0,(t*t-t*.64)*float(q.radius)*1.3) # 下坠会越过外环。
			draw_line(tip,tip+v*light*19.,Color(color,1.-t),2.77,true)
