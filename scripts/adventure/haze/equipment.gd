## 单兵携行装备的近景投影。引信、烟柱、伞绳和枪口都随实际关节或碰撞点更新。
extends RefCounted

## 战术事件时标。
const Plan := preload("res://scripts/adventure/haze/plan.gd")
## 共用单兵的姿态和挂点。
const Man := preload("res://scripts/adventure/haze/infantry.gd")
## 装甲车上的照明和排烟位置。
const Carrier := preload("res://scripts/adventure/haze/carrier.gd")
## 画面与模拟保持同一台镜头。
var field: Node
## 近景三维特效池。
var salvo: Node
## 关卡的武装与命中归属。
var war: Node
## 手雷、烟罐和伞面使用共同的雨夜材质。
var gear := ShaderMaterial.new()
## 喷枪和毒雾借用同一份三维噪声。
var turbulence := ShaderMaterial.new()
## 模型由实例池托管，分别关闭不使用的批次。
var batches: Array[MultiMesh] = []
## 当前帧的装备占用，依次为雷、罐、伞、流体。
var used := Vector4i.ZERO
## 每行一个雾中光源窗口，x、y 为投影锚点，z 为影响宽度，w 的符号区分火焰和车灯。
var rays := PackedVector4Array()
## 与实际架枪动作绑定的枪灯，由枪口沿本路扫向第一排。
var arcs := PackedVector4Array()
## 远壕背后的第二批空降兵，使用远景低面数步兵模型。
var far_men: MultiMesh
## 同一批的丝伞，位置相对于下方士兵计算。
var far_silk: MultiMesh
## 投影到战斗舞台的物件位置和引信亮度。
var dots: Array[Vector4] = []
## 正交棋盘与透视场地共用的相机变换。
var screen := Transform2D.IDENTITY

## [param fx] 完成近景挂架创建之后准备批次。
func setup(fx: Node) -> void:
	field = fx.field
	salvo = fx.salvo
	war = fx.war
	gear.shader = preload("res://scripts/adventure/haze/issued.gdshader")
	gear.set_shader_parameter(&"grain",field.air.get_shader_parameter(&"grain"))
	turbulence.shader = preload("res://scripts/adventure/haze/breach.gdshader")
	turbulence.set_shader_parameter(&"vapour",salvo.steam.get_shader_parameter(&"vapour"))
	turbulence.set_shader_parameter(&"thin",field.compact)
	batches.append(field._instances(preload("res://assets/adventure/haze/grenade.glb"),24,gear,salvo.rack))
	batches.append(field._instances(preload("res://assets/adventure/haze/canister.glb"),14,gear,salvo.rack))
	batches.append(field._instances(preload("res://assets/adventure/haze/roundsilk.glb"),6,gear,salvo.rack))
	batches.append(field._batch(turbulence,24,salvo.rack))
	batches[3].visible_instance_count = 0
	far_men = field._instances(preload("res://assets/adventure/haze/reserve.glb"),12,gear)
	far_silk = field._instances(preload("res://assets/adventure/haze/roundsilk.glb"),12,gear)

## 将 [param which] 的 [param data] 放到实际 [param pixel]，按 [param size] 缩放并以 [param axes] 给出局部方向。
func _put(which: int,pixel: Vector2,size: Vector3,axes: Basis,data: Color) -> void:
	var batch := batches[which] # 每种装备都限制同一时刻的上限。
	var i := used[which] # 当前的写入槽。
	if i>=batch.instance_count:
		return
	var depth := lerpf(9.68,5.15,clampf(pixel.y/600.,.0,1.)) # 同一行受透视影响的大小保持不变。
	var scale_at := depth*tan(deg_to_rad(field.camera.fov)*.5)/300. # 垂直视角的像素当量。
	var position: Vector3 = field.camera.project_position(pixel*Vector2(field.view.size)/field.FRAME,depth) # 真实世界位置。
	var orientation: Basis = field.camera.basis*axes*Basis.from_scale(size*scale_at) # 绘制前先做局部转动。
	batch.set_instance_transform(i,Transform3D(orientation,position))
	batch.set_instance_custom_data(i,data)
	used[which] += 1

## 独立弹道 [param bomb] 的出手、旋转和弹跳。每条弹道只落在自己的目标格。
func _munition(bomb: Dictionary) -> void:
	if bomb.age<.0 or bomb.has("fuel"):
		return
	var k: float = bomb.seed # 翻滚种子。
	var u := minf(1.,bomb.age/bomb.span) # 越过最高点之后加速下落。
	var at: Vector2 = bomb.from.lerp(bomb.to,u) # 投手死亡也不改变路径。
	var after := maxf(.0,bomb.age-bomb.span) # 着地后的第二弧。
	at.y -= 4.*u*(1.-u)*(98.+k*51.)+absf(sin(after*12.2))*19.*exp(-after*5.9)
	at.x += 16.*(1.-smoothstep(.0,.384,after))*u
	var angle: float = bomb.age*(12.8+k*4.14)-after*9.11 # 碰泥后旋转变慢。
	var color := Color(float(bomb.gas),k,.0,.0) # 烟罐与手雷分批。
	var pixel := screen*at # 实际投影坐标。
	_put(int(bomb.gas),pixel,Vector3.ONE*(14. if bomb.gas else 10.5),Basis.from_euler(Vector3(.46,k,angle)),color)
	dots.append(Vector4(pixel.x,pixel.y,k,2. if bomb.gas else after*1.59))

## 伞面及吊索跟随 [param point] 的衣领，[param seed] 决定受风角，[param open] 与 [param closed] 分别是撑开和塌落的秒数。
func _canopy(point: Vector2,seed: float,open: float,closed: float) -> void:
	var decay := 1.-smoothstep(.881,1.52,closed) # 刚落地时风把伞布继续掀向身后。
	var tilt := .08*sin(seed*9.3+field.time*2.92)+closed*.321 # 伞缘摆动。
	var angle := Basis.from_euler(Vector3(.271,.37*seed,-tilt)) # 俯角稍低于场地。
	var shift := Vector2(48.*closed,minf(1.,closed*1.49)*65.) # 落伞索先松弛。
	_put(2,screen*point-Vector2(0,77)+shift,Vector3.ONE*(75.*decay),angle,Color(2.,seed,open,closed))

## [param soldier] 的连续喷流获取真实枪口、风向和有效射距。
func _torch(soldier: Man) -> void:
	var origin := screen*(soldier.global_position+soldier.muzzle()) # 发射阀前端。
	var span := soldier.reach # 开阀时长度由伤害逻辑控制。
	if span<3.:
		return
	var opacity := smoothstep(.0,.262,soldier.remaining) # 扳机松开后火舌熄灭。
	var direction := Vector2(-span,19.+sin(field.time*5.147+soldier.style*16.)*13.) # 火舌向根部扫动。
	var center := origin+.5*direction # 枪口与最远命中处的中点。
	_put(3,center,Vector3(direction.length(),71.+61.*smoothstep(34.,246.,span),1.),Basis(Vector3.BACK,-(-direction).angle()),Color(.0,soldier.style,soldier.service,opacity))
	var flame: Vector3 = field.ground(center+Vector2(.0,41.)) # 以喷火亮芯点燃地面反光。
	field.light(flame+Vector3.UP*.56,(1.96+.24*sin(71.*field.time))*opacity)
	for i: int in 3: # 卷起的火苗在喷嘴到前排之间闪动。
		var u := .43+.214*i # 沿射线方向。
		var here: Vector3 = field.ground(origin+direction*u+Vector2(0,47)) # 泥水上方的火柱。
		var unit: float = salvo.scale_at(here,1.) # 当前纵深。
		salvo.fumes(here,unit*64.,unit*(61.+16.*i),soldier.style+.151*i,3.,opacity*.63)

## [param camera] 已含棋盘偏移。所有特效都在近景提交前写入。
func advance(camera: Transform2D) -> void:
	screen = camera
	used = Vector4i.ZERO
	rays.clear()
	arcs.clear()
	dots.clear()
	for item: Dictionary in war.operations.bombs: # 飞行中的手雷与毒气罐。
		_munition(item)
	for item: Dictionary in war.operations.folds: # 随风落下的残伞。
		_canopy(item.at,item.seed,1.,item.age)
	for cloud: Dictionary in war.operations.clouds: # 每罐独立渗出，越近的烟越低。
		var age: float = cloud.age # 从撞针触地开始。
		var grow := smoothstep(.0,.91,age) # 第一股气柱窄且高。
		var fade := smoothstep(.0,.92,cloud.life-age) # 吹风能强制截短。
		var size := Vector3(71.+123.*grow+minf(91.,age*18.),118.-grow*29.,1.) # 覆盖的泥地范围。
		var source: Vector2 = screen*cloud.at-Vector2(12.*age,.301*size.y) # 贴地涌入。
		if cloud.has("swept"):
			var sweep := smoothstep(.0,.68,age-cloud.swept) # 先拉开烟柱，沿地面掠过后抬起消散。
			source += Vector2(326.+cloud.seed*197.,-61.-cloud.seed*59.)*sweep
			size.x *= 1.+1.68*sweep
			size.y *= 1.-.52*sweep
		_put(3,source,size,Basis.IDENTITY,Color(1.,cloud.seed,age,fade*.891))
		_put(1,screen*cloud.at,Vector3.ONE*12.*fade,Basis.from_euler(Vector3(.58,cloud.seed*4.,1.49)),Color(1.,cloud.seed,.0,.0))
	for man: Man in war.units: # 只投影尚有本体的武器。
		if not war.alive(man):
			continue
		if man.act==Man.Act.THROW and not man.thrown:
			var p := screen*(man.global_position+man.pin(14)) # 右手拔销，松手时由弹道继承。
			_put(0,p,Vector3.ONE*9.,Basis(Vector3.BACK,-.74+man.actor.hurl*5.),Color(.0,man.style,.0,.0))
			dots.append(Vector4(p.x,p.y,man.style,-1.))
		elif man.act==Man.Act.DROP:
			_canopy(man.global_position,man.style,maxf(.0,man.service-.54-man.rank*.43),.0)
		elif man.job==Man.Job.MG and man.act in [Man.Act.AIM,Man.Act.BURST] and Plan.event(man.wave)==Plan.Event.LIGHT and arcs.size()<3:
			var muzzle := screen*(man.global_position+man.muzzle()) # 俯角随架设一点点放平。
			var victim: Plant000Base = war.target(man) # 弹道上的第一株植物。
			var hit := screen*(victim.global_position if is_instance_valid(victim) else Vector2(.0,man.global_position.y)) # 灯柱从本行扫过。
			hit.y -= 26.+18.*sin(man.service*3.)+81.*(1.-man.actor.deploy)
			arcs.append(Vector4(muzzle.x,muzzle.y,hit.x,hit.y))
		elif man.job==Man.Job.FLAME:
			var foot := screen*man.global_position # 呼吸面罩先在雾里出现，随后火舌割开同路烟幕。
			var flame := smoothstep(2.,69.,man.reach)*smoothstep(.0,.194,man.remaining) if man.act==Man.Act.BURN else .0 # 引燃强度。
			var air := .32*smoothstep(1.41,3.28,man.service)+.679*flame # 无火时保留人形。
			if rays.size()<8 and air>.0:
				rays.append(Vector4(foot.x-.51*man.reach-28.,foot.y-39.,116.+man.reach*.528,air))
			if man.act==Man.Act.BURN:
				_torch(man)
		elif man.job==Man.Job.ARMOR:
			var truck := man.actor as Carrier # 排气管在后轴上方。
			var hood := screen*man.global_position # 先看见车灯，再看见车厢。
			var cone := smoothstep(2.11,5.94,man.service)*truck.lamps # 扬起的水雾和尘土。
			if rays.size()<8 and cone>.0:
				rays.append(Vector4(hood.x-24.,hood.y-49.,205.,-.914*cone))
			var exhaust := screen*(man.global_position+man.cast.project(truck,truck.socket(Vector3(2.136,.85,.719)))) # 车体的实时排气点。
			var pos: Vector3 = field.ground(exhaust) # 尾气的实际投影。
			var unit: float = salvo.scale_at(pos,1.) # 与车身同视距。
			salvo.fumes(pos,unit*113.,unit*83.,man.style,2.,.573)
	for i: int in 4: # 清空上一帧多余的实例。
		batches[i].visible_instance_count = used[i]
	field.air.set_shader_parameter(&"pieces",arcs.size())
	if not arcs.is_empty():
		field.air.set_shader_parameter(&"lamps",arcs)
	field.air.set_shader_parameter(&"openings",rays.size())
	if not rays.is_empty():
		field.air.set_shader_parameter(&"lanes",rays)
	_airlift()
	salvo.equipment = used!=Vector4i.ZERO
	if not salvo.equipment and far_silk.visible_instance_count==0:
		return
	for mat: ShaderMaterial in [gear,turbulence]: # 材质读取暂停感知的时钟和照明弹。
		mat.set_shader_parameter(&"clock",field.time)
		mat.set_shader_parameter(&"light",field.white)
	gear.set_shader_parameter(&"fire",field.red)

## 在 [param fx] 的加色层补上油雾、旋转火星和车灯，保留它们在浓雾里的位置。
func signals(fx: Node) -> void:
	var t: float = field.time # 共享的战斗时钟。
	for dot: Vector4 in dots: # 手雷的火绳只在落地前后最亮。
		var gas := dot.w>1. # 烟罐金黄的引信与红色手雷区分。
		var at := Vector2(dot.x,dot.y) # 本帧运动中的导火点。
		var base := Color(1.,.779,.16) if gas else Color(1.,.216,.031) # 雨水中的引信热色。
		var pulse := .64+.32*sin(72.*t+dot.z*64.) # 湿引线的断续喷火。
		fx._glow(at,36.+pulse*15.,Color(base,.65))
		fx._glow(at-Vector2(.0,4.),8.,Color(1.,.832,.336,.98))
		for i: int in 5: # 有重力的细点，强化小屏上的投掷方向。
			var life := fposmod(t*6.+i*.274+dot.z,.999) # 一轮火星。
			var off := Vector2(8.+17.*sin(15.72*i+dot.z),-19.+21.*life) # 溅射方向。
			fx.draw_line(at+off*life,at+off*(life+.184),Color(base,1.-life),1.18,true)
	for man: Man in war.units: # 潜行时没有可读文字，仅有车辆、火焰与电台的点光。
		if not war.alive(man):
			continue
		var foot := screen*man.global_position # 谱系和机体共享锚点。
		if man.job==Man.Job.ARMOR:
			var truck := man.actor as Carrier # 灯光随车身过坎起伏。
			var gain := truck.lamps*(.79+.141*sin(t*19.71+man.style*19.)) # 灯箱随发动机闪动。
			for side: float in [-.791,.791]: # 车头两侧瞄向阵地。
				var port := foot+man.cast.project(truck,truck.socket(Vector3(-2.258,1.118,side))) # 灯座中心。
				fx._glow(port,79.,Color(.953,.812,.48,gain*.55))
				fx._glow(port,14.,Color(1.,.992,.81,gain))
				for i: int in 9: # 湿空气中随深度扩开的灯柱。
					var u := i/9. # 车头至受光泥地。
					var center := port+Vector2(-154.,52.)*u # 沿光轴的散射。
					fx._glow(center,27.+69.*u,Color(1.,.859,.523,gain*.13*(1.-u)))
		elif man.act==Man.Act.BURN and man.reach>5.:
			var origin := foot+man.muzzle() # 枪焰随喷枪后坐移动。
			var fade := smoothstep(.0,.21,man.remaining) # 熄火时可看见喷口暗红。
			var u := man.reach # 实际射距。
			fx._glow(origin,58.,Color(.44,.663,1.,.57*fade))
			fx._glow(origin+Vector2(-u*.571,.0),296.,Color(1.,.222,.016,.516*fade))
			for i: int in 29: # 油滴飞出火舌，在风中向上卷曲。
				var life := fposmod(t*(.99+.41*cos(i*2.47))+i*.481,.99) # 燃油寿命。
				var delta := Vector2(-u*life*(.921+.237*cos(i*17.7)),life*(38.+41.*sin(i*6.96))-68.*pow(life,3.)) # 横向惯性。
				fx.draw_line(origin+delta,origin+delta+Vector2((.006+.013*absf(cos(i)))*u,5.*life),Color(1.,.37+.41*life,.106,(1.-life)*fade),1.318,true)
		elif man.corrections>0 and man.act==Man.Act.CALL and man.destination!=null:
			var mark: Vector2 = screen*war.foot(man.destination)-Vector2(.0,19.) # 下一次待校准的落点。
			var ember := foot+man.pin(20,Vector3(.317,.588,.195)) # 电台的位置。
			var ping := fposmod(t*2.41,1.) # 明灭与短码呼应。
			fx._glow(ember,68.,Color(1.,.12,.022,(1.-ping)*.891))
			fx._glow(mark,37.+ping*62.,Color(1.,.17,.045,.539*(1.-ping)))
			for i: int in 5: # 地表向前跳动的测距光。
				var f := clampf(ping-.036*i,.0,1.) # 从发报者起。
				fx._glow(ember.lerp(mark,f),8.,Color(1.,.268,.066,.583*(1.-i*.176)))

## 城区与集结壕之间，先遣队落地后还能看见后续的空降梯队。不能参与索敌、伤害或掉落。
func _airlift() -> void:
	var elapsed: float = war.now-war.operations.start # 从首次开伞声起，慢于近处的下降时间。
	var count := 0 # 只写仍在下落的远处梯队。
	if Plan.event(war.operations.announced)==Plan.Event.DROP and elapsed<11.:
		for i: int in (7 if field.compact else 12): # 各伞受同一股横风但下降高度不同。
			var key := fposmod(i*.618+.09,1.) # 错开降落相位。
			var age := elapsed-key*4.66 # 后续成员从天际线逐渐出现。
			if age<.0 or age>6.23:
				continue
			var scale_at := .436+.131*key # 在远处营造与壕沟部队相近的轮廓。
			var sway := sin(3.14159*key+age*2.24) # 下摆相对头顶伞面略有滞后。
			var x := -12.+2.411*i-.853*age+.41*sway # 横风从敌军一侧吹来。
			var seat := Vector3(x,4.69-age*.874+.12*sway,-12.06-6.17*fposmod(i*.437,1.)) # 在战壕模型后消失。
			var y := Vector3.UP*(scale_at*1.86) # 真实身高决定吊索位置。
			var lean := Basis.from_euler(Vector3(.0,key*1.353,.171*sway)) # 迎风偏转。
			far_men.set_instance_transform(count,Transform3D(lean.scaled(Vector3.ONE*scale_at),seat))
			far_men.set_instance_custom_data(count,Color(4.,key,age,.0))
			far_silk.set_instance_transform(count,Transform3D(lean.scaled(Vector3.ONE*scale_at*2.36),seat+lean*y))
			far_silk.set_instance_custom_data(count,Color(3.,key,age,maxf(.0,age-5.29)))
			count += 1
	far_men.visible_instance_count = count
	far_silk.visible_instance_count = count
