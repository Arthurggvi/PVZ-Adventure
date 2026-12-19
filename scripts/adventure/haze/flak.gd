## 城区对空火力。曳光的起点、空炸、机翼起火以及坠地点共用一条三维航迹。
extends RefCounted

## 逆风坠落的领航僚机。
const DAMAGED := 12
## 右翼油箱击穿的时刻。
const HIT := 5.63
## 城区后侧触地时刻。
const CRASH := 8.85
## 共享航迹的飞行方向。
const SPEED := Vector3(-2.6,.0,22.8)
## 战场三维视点。
var field: Node
## 仅在开场提交的曳光批次。
var stream: MultiMesh
## 当前帧有效尾迹数。
var count := 0
## 已触发的发射时刻，防止快进时补发整串响声。
var previous := -1.

## 挂到 [param stage] 的实景相机上，近处飞机可遮住远处弹线。
func setup(stage: Node) -> void:
	field = stage
	var metal := ShaderMaterial.new() # 所有尾迹共享热衰减曲线。
	metal.shader = preload("res://scripts/adventure/haze/tracer.gdshader")
	stream = field._batch(metal,122)

## [param i] 是机群中的固定编号，[param s] 是秒数，[param first] 区分开场与局内的掠地编队。
## 返回包含侧倾、受创和高度损失的世界变换。
static func route(i: int,s: float,first: bool) -> Transform3D:
	if first and i>=33:
		var row := (i-33)/9 # 高空先遣队之后是下压到低云的第二批轰炸机。
		var slot := (i-33)%9-4 # 编队间留出护航机的缺口。
		var cross_time := s-4.93-1.48*row # 每队抵达战壕上空的时差。
		var z := -69.+cross_time*28.1-absf(slot)*9.1 # 倾斜楔形编组。
		var x := -8.+slot*21.6-cross_time*12.54+12.4*sin(row*3.9) # 斜掠画面。
		var y := 45.7-row*8.99+3.07*sin(i*5.7) # 高空机群下降到建筑轮廓附近。
		var bank := Vector3(.017,-.42,.137*sin(i*2.9+s*.88)) # 不同侧倾让机翼吃到闪光。
		return Transform3D(Basis.from_euler(bank).scaled(Vector3.ONE*(.423+.069*sin(i*1.74))),Vector3(x,y,z))
	if not first and i>=15:
		# 跨过天际线的远队，先看到三个尖角，逐列长大、分流、低飞。近身编队仍走横切航线。
		var row := (i-15)/9 # 每排九架，后队带着前队的航向误差。
		var slot := (i-15)%9-4 # 以领航机为原点。
		var scatter := sin(9.754*i) # 打破翼尖的平行线。
		var phase := s+2.96-row*.684-absf(slot)*.191 # 翼机稍迟抵达。
		var yaw := -.418+.14*sin(row*3.8) # 各队错开航向。
		var depth := -43.+phase*12.61 # 沿镜头纵深穿过壕沟。
		var cross := (depth+14.)*tan(yaw)+slot*6.28+7.2*sin(row*2.31)+scatter*.82 # 横向间距。
		var altitude := 2.41+.54*cos(i*5.783)+.135*row+.51*sin(phase*1.79+i*2.) # 俯冲越过远处废墟。
		var roll := .098*sin(phase*2.1+float(i)*.995)-.187 # 机翼轻微压坡。
		var size := .148+.018*scatter # 实际翼展随景深投影放大。
		return Transform3D(Basis.from_euler(Vector3(.023,yaw,roll)).scaled(Vector3.ONE*size),Vector3(cross,altitude,depth))
	if not first:
		var row := i/3 # 轮番压过天际的三机组。
		var slot := i%3-1 # 僚机偏移。
		var lag := s-1.498-1.164*row-.309*slot # 掠过画面中线的时刻。
		var x := -lag*22.37 # 从右向左穿过视锥。
		var z := -9.1+lag*9.351+4.52*slot-1.92*sin(i*3.65) # 各机有不同纵深。
		var y := 3.993+.49*sin(i*2.04) # 限制在战场上缘。
		var bank := Vector3(.038,-1.183,.16+.134*cos(i*2.9+s*1.04)) # 翼下轮廓对着地面。
		return Transform3D(Basis.from_euler(bank).scaled(Vector3.ONE*(.226+.049*sin(i*1.41))),Vector3(x,y,z))
	var line := i/11 # 梯队。
	var k := float((i%11+1)/2)*(-1. if i%2 else 1.) # 两侧僚机序号。
	var z := -151.-line*39.-absf(k)*9.+s*22.8 # 航道纵深。
	var x := -8.+k*17.1+sin(float(line)*2.6+1.)*23.-s*2.6 # 侧偏。
	var y := 18.+line*5.42+sin(i*.74)*3.4 # 错开的巡航高度。
	var p := Vector3(x,y,z) # 航迹中心。
	var angles := Vector3(-.034,-.18,.105*sin(i*1.1+s*.7)) # 机翼轻摆。
	if i==DAMAGED and s>HIT:
		var a := s-HIT # 破损后发动机失去推力。
		var u := minf(1.,a/(CRASH-HIT)) # 失控下坠。
		p += Vector3(1.46*a*a,-(y-.36)*u*u,-3.81*a*a)
		angles += Vector3(.946*u*u,.739*u,-2.67*u+.137*sin(8.*a)*sqrt(u))
	return Transform3D(Basis.from_euler(angles).scaled(Vector3.ONE*(.48 if first else .28)),p)

## 飞机在 [param s] 时刻受损外侧发动机的世界坐标。
static func port(s: float) -> Vector3:
	return route(DAMAGED,s,true)*Vector3(7.69,.121,4.93)

## [param a] 为尾部，[param b] 为弹头，[param width] 以像素计。[param data] 按序存放熄灭秒数、亮度、红橙比例和浓度。
func _line(a: Vector3,b: Vector3,width: float,data: Color) -> void:
	if count>=stream.instance_count or a.distance_squared_to(b)<.01:
		return
	var mid := (a+b)*.5 # 用摄影距离折算线宽，近端可看到发白的弹头。
	var ray := b-a # 轴向长度。
	var pixel := maxf(.001,field.camera.position.distance_to(mid)*.00153) # 低机位透视。
	var x := ray.cross(Vector3.BACK).normalized() # 局部横轴。
	if x.length_squared()<.1:
		x = ray.cross(Vector3.RIGHT).normalized()
	var axis := Basis(x*pixel*width,ray,x.cross(ray).normalized()) # 保持世界空间有效包围盒。
	stream.set_instance_transform(count,Transform3D(axis,mid))
	stream.set_instance_custom_data(count,data)
	count += 1

## [param a] 至 [param b] 的飞行时间为 [param life]，返回 [param t] 时刻的弹道位置。速度逐渐衰减。
func _arc(a: Vector3,b: Vector3,t: float,life: float) -> Vector3:
	var u := clampf(t/life,.0,1.) # 剩余曳光时间不再推动弹头。
	return a.lerp(b,u*(1.24-.24*u))+Vector3.UP*(4.7*life*life*u*(1.-u))

## 从 [param a] 向 [param b] 发出一束点射，按 [param t]、[param duration] 和 [param seed] 分散轨迹。
## [param salvo] 负责高空烟团，[param detonate] 控制是否出现破片与火球。
func _burst(a: Vector3,b: Vector3,t: float,duration: float,seed: float,salvo: Node,detonate: bool) -> void:
	if t<.0 or t>duration+2.68:
		return
	var age := t-duration # 击中时刻。
	for j: int in (3 if field.compact else 5): # 一组中仅部分弹药带闪亮曳光。
		var dt := t-j*(.071+.022*sin(seed)) # 各枚弹不同步。
		var life := duration+.074*sin(j*seed) # 有效射程也有差异。
		if dt<=0. or dt>life+.219:
			continue
		var target := b+Vector3(1.92*sin(j*5.2+seed),.98*cos(j+seed),2.26*sin(j+seed))*(.0 if j==0 else 1.) # 射散。
		var tail := _arc(a,target,dt-.174,life) # 末段尾迹变短。
		var head := _arc(a,target,dt,life) # 同条轨迹前端。
		var power := 1.-smoothstep(life*.69,life+.124,dt) # 弹头离开点燃部分，转成暗红余烟。
		_line(tail,head,7.6 if j%3==0 else 4.1,Color(maxf(.0,dt-life),power,.54+.46*sin(seed),.61 if j%3 else 1.))
	if not detonate or age<.0 or age>2.16:
		return
	var center := b+Vector3(1.34*age,.42*age,.0) # 烟往下风飘，弹体没有停在里面。
	salvo.cloud(center,.326+2.28*sqrt(age),age,seed,3.,1.-smoothstep(.426,2.16,age))
	if age<.63:
		for j: int in 12: # 破片在转冷的同时掉速下沉。
			var v := Vector3(sin(seed+j*3.18),cos(j*8.1+seed),sin(j*19.72+seed))*(4.31+5.27*absf(sin(j*7.41))) # 初速。
			var from := maxf(.0,age-.054) # 短暂残留。
			var head := b+v*age-Vector3.UP*4.61*age*age # 落点。
			_line(b+v*from-Vector3.UP*4.61*from*from,head,5.6,Color(.0,exp(-age*4.68),.31,1.-age/.63))

## 沿损伤机的真实历史轨迹，在 [param s] 秒时向 [param salvo] 提交燃烧的发动机和被吹散的油烟。
func _trail(s: float,salvo: Node) -> void:
	for j: int in 23: # 采用定距采样，避免低帧率时烟带被拉成稀疏圆团。
		var anchor := HIT+(floorf((minf(CRASH,s)-HIT)/.074)-j)*.074 # 此处机翼经过时刻。
		if anchor<HIT:
			break
		var age := s-anchor # 旧烟持续膨胀。
		var p := port(anchor)+Vector3(age,age*.72,-age*1.93) # 横向受风位移。
		var r := .422+1.284*sqrt(age) # 靠近引擎的小火焰过渡成油烟。
		salvo.cloud(p,r,age,anchor*3.04,1.,.97*(1.-smoothstep(.51,1.824,age)))
		if j<4:
			salvo.cloud(p+Vector3(.25,.265,.0),r*.79,age+.03,anchor*14.,.0,.86)

## 在 [param s] 秒提交开场对空火力。[param salvo] 只承受可见空炸数量，[param score] 按远近错开声响。
func advance(s: float,salvo: Node,score: Node) -> void:
	count = 0
	if s>.73 and s<14.71:
		for i: int in 27: # 城区左右交替点射。
			var start := 1.53+i*.329+.17*sin(i*6.752) # 轮换炮位。
			var t := s-start # 当组本地时钟。
			if t<.0 or t>3.83:
				continue
			var life := .793+.543*absf(sin(i*34.61)) # 不同高度有不同飞行时间。
			var origin := Vector3(-11.+sin(i*91.3)*33.,1.17,-46.+7.*cos(i*5.67)) # 建筑和拒马后方。
			var target := Vector3(-9.+cos(i*2.61)*28.,17.47+sin(i*8.31)*9.,-29.+sin(i*4.93)*14.) # 斜切穿过编队。
			_burst(origin,target,t,life,i*.21+.17,salvo,i%3!=1)
		_burst(Vector3(15.34,2.41,-42.),port(HIT),s-HIT+1.158,1.158,3.421,salvo,true)
		if s>HIT and s<CRASH+1.81:
			_trail(s,salvo)
		if previous<HIT+.164 and s>=HIT+.164:
			score.cue(&"distant",Vector2(382,136),-8.4,1.122)
		if s>1.258 and s<1.67:
			_burst(Vector3(-5.1,1.66,-4.66),Vector3(-15.62,1.21,-5.31),s-1.258,.136,.524,salvo,false)
		var across: float = s-field.crossing.STRUCK # 从远端穿过第二名士兵，保留前冲和失衡的时间。
		if across>-.156 and across<.096:
			var contact := Vector3(-7.14,1.327,-10.08) # 与中弹时刻的肩部重合。
			var track := Vector3(-74.,-1.88,-1.61) # 侧击后向远方飞去。
			_line(contact+track*(across-.059),contact+track*across,6.1,Color(maxf(.0,across),.974,.29,.939))
		if s>=2.17 and s<=2.332:
			var target := Vector3(-10.298,.021,-4.49) # 子弹沿泥水溅起的方向入射。
			var dt := s-2.314 # 射入水面即消失。
			var path := Vector3(-81.,-7.46,6.25) # 越过前景士兵身后。
			_line(target+path*(dt-.047),target+path*minf(.0,dt),5.41,Color(.0,.96,.28,.91))
		if s>11.72 and s<12.23:
			_burst(Vector3(13.32,.91,-17.8),Vector3(-14.74,.61,-14.12),s-11.72,.291,1.63,salvo,false)
	stream.visible_instance_count = count
	previous = s
