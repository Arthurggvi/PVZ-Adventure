## 林下短雨。沿风向投放离散雨滴，从实际触水点向外展开短波。每滴独立运动，不占用战斗的波包。
extends RefCounted

## 三维水面摄影机和辅助视口。
const Optics := preload("res://scripts/adventure/sunlit_stream/optics.gd")
## 已有的叶片、信和战场水线范围。
const Drift := preload("res://scripts/adventure/sunlit_stream/drift.gd")
## 水波与反弹飞沫的登记处。
const Surface := preload("res://scripts/adventure/sunlit_stream/surface_events.gd")
## 与飞虫相同的几何批处理。
const Loom := preload("res://scripts/adventure/sunlit_stream/loom.gd")

## 一颗沿斜风穿过树隙的水滴。触水前的时间取负，撞击后同一实例成为向外传播的波。
class Seed:
	## 起始落点，米。
	var p := Vector2.ZERO
	## 沿风偏移和下降的末段速度，米每秒。
	var speed := Vector3.ZERO
	## 离水高度决定还要飞几秒。
	var flight := .0
	## 触水后经过的秒数。
	var age := .0
	## 扩散至消失的时间，秒。
	var life := .0
	## 从雾雨至枝梢大滴的相对体积。
	var weight := .0
	## 入水时的高光由极少数大滴触发。
	var audible := false

## 机位与风场。
var rig: Optics
## 用当前帧的实际浮物位置做截留。
var garden: Drift
## 对同一水面的贡献。
var surface: Surface
## 细滴触水前的三维运动拖尾。
var streaks: MultiMesh
## 直接写入现有局部法线与亮纹的实例组。
var waves: MultiMesh
## 雨区首次到达时分配上限，此后原地交换回收。
var seeds: Array[Seed] = []
## 正在飞行或传播中的实例个数。
var active := 0
## 不和卡组、鱼群、信件共用随机序列。
var dice := RandomNumberGenerator.new()
## 到下一个随机间隔尚余的单位雨量，积分随天气增减。
var remaining := .0

## 连接本次 [param optics]、[param drift] 和 [param pool]。不创建新的屏幕副本或物理节点。
func install(optics: Optics, drift: Drift, pool: Surface) -> void:
	rig = optics
	garden = drift
	surface = pool
	dice.randomize()

## 首次进入雨区才建立两个有限的绘制批次，空池不提交几何。
func _open() -> void:
	var cap := 34 if rig.compact else 54 # 包含着水后仍在扩散的波及晚到的雨丝。
	var glass := rig.material(preload("res://shaders/adventure/sunlit_stream/drizzle.gdshader")) # 雨丝从真实视角接光。
	glass.render_priority = 3
	streaks = Loom.batch(rig.view,"Throughfall",QuadMesh.new(),glass,cap,true)
	waves = surface.make_rain(cap)
	for i: int in cap: # 存放待复用的落点状态。
		seeds.append(Seed.new())

## [param close_up] 为机位贴水程度，[param late] 为本帧内已经落下的秒数，按独立落点生成一颗雨。
func _send(close_up: float, late: float) -> void:
	if active>=seeds.size():
		return
	var p := rig.footprint(Vector2(dice.randf_range(-30.,1096.),dice.randf_range(57.,633.))) # 近处与远处覆盖同样的取景机会。
	if absf(p.x)>7.1 or absf(p.y)>6.02:
		return
	var drop := seeds[active] # 从复用区取回。
	drop.p = p
	drop.flight = dice.randf_range(.317,.543)*lerpf(1.,.43,close_up)
	drop.weight = dice.randf_range(.29,1.)
	drop.age = -drop.flight+late
	drop.life = .53+.45*drop.weight
	drop.speed = Vector3(-.28-rig.sky.w*.509+dice.randf_range(-.093,.093),-4.42-2.38*drop.weight,.164)
	drop.audible = drop.weight>.886 and dice.randf()<.41
	active += 1

## 将 [param drop] 沿真实落点与各片浮叶、战斗睡莲、泳圈核对。已截留时只留飞沫，返回是否继续传波。
func _strike(drop: Seed) -> bool:
	var on_leaf := garden.catch_rain(drop.p,drop.weight) # 雨滴可留在叶面、穿过叶缝或直接落入水中。
	if on_leaf or drop.weight>.79:
		surface.rebound(drop.p,on_leaf)
	if drop.audible or (on_leaf and drop.weight>.61):
		surface.splashed.emit(drop.p,.247+.29*drop.weight,true)
	return not on_leaf

## 根据 [param step] 真实秒数与 [param rain] 的局部雨势投放。收场停雨后，让画面中已有的短波自然消散。
func advance(step: float, rain: float) -> void:
	if rain<.016 and active==0:
		return
	if streaks==null:
		_open()
	var arm := rig.camera.position.distance_to(rig.target) # 根据透视维持微距下雨滴的落点间隔。
	var close_up := 1.-smoothstep(3.1,17.8,arm) # 贴水时只看一角，雨滴数量更稀少。
	var flux := rain*(22. if rig.compact else 34.)*lerpf(1.,.516,close_up) # 每秒掠过画面的平均落点数量。
	var streak_count := 0 # 画面里还在下降的水滴。
	var ring_count := 0 # 尚未消失的波。
	if rain>=.016:
		remaining -= step*flux
		for n: int in 7: # 帧间隔异常时也不补发整段天气。
			if remaining>.0:
				break
			_send(close_up,clampf(-remaining/maxf(flux,.001),.0,step)-step)
			remaining += maxf(.089,-log(maxf(.0001,dice.randf())))
		remaining = maxf(.0,remaining)
	for i: int in range(active-1,-1,-1): # 从池末端交换回收，交换进来的那滴本帧已处理。
		var drop := seeds[i] # 包含落点、时间和权重。
		var contact := drop.age<.0 and drop.age+step>=.0 # 不依赖恰好采到零秒。
		drop.age += step
		if drop.age>=drop.life or (contact and not _strike(drop)):
			active -= 1
			seeds[i] = seeds[active]
			seeds[active] = drop
		elif drop.age<.0:
			_descend(drop,streak_count,arm,close_up)
			streak_count += 1
		else:
			_expand(drop,ring_count)
			ring_count += 1
	streaks.visible_instance_count = streak_count
	waves.visible_instance_count = ring_count

## 在批次 [param slot] 绘制 [param drop]。按 [param arm] 的机位距离和 [param close_up] 的贴水程度调整曝光长度。
func _descend(drop: Seed, slot: int, arm: float, close_up: float) -> void:
	var exposure := lerpf(.037,.019,close_up) # 近处视运动更大，适当缩短拖尾。
	var center := Vector3(drop.p.x,.017,drop.p.y)+drop.speed*(drop.age-.5*exposure) # 下端恰为实时位置。
	var pixel := maxf(.005,.00144*arm) # 一至两像素宽，不靠放大亮度抗闪。
	var pose := Basis(Vector3.RIGHT*pixel,-drop.speed*exposure,Vector3.BACK*pixel) # 竖轴与斜风同向。
	var fade := smoothstep(.0,.073,drop.flight+drop.age) # 由画外进入焦面。
	streaks.set_instance_transform(slot,Transform3D(pose,center))
	streaks.set_instance_custom_data(slot,Color(drop.weight,fade,.0,.0))

## [param drop] 从接触位置传播到 [param slot] 的局部场。短波在前沿后衰减，扰动与划水、镜面反射共用。
func _expand(drop: Seed, slot: int) -> void:
	var t := drop.age/drop.life # 本轮扩散进度。
	var front := .018+drop.age*(.37+.187*drop.weight)*(1.24-.24*t) # 前锋向外跑，后程逐渐放平。
	var pitch := (.132 if rig.compact else .112)+.052*drop.weight # 受扰动视口最小可分辨波长约束。
	var limit := front+pitch*.48 # 只提交这一小圈实际影响范围。
	var intensity := (.13+.19*drop.weight)*(1.-t)/(1.+t*1.74) # 由中心向外消耗的能量。
	var p := drop.p+Vector2(.076*drop.age,.0) # 接触水面后随水一起走。
	waves.set_instance_transform_2d(slot,Transform2D(.0,2.*limit*rig.impact_scale,.0,(p+Surface.ORIGIN)*rig.impact_scale))
	waves.set_instance_custom_data(slot,Color(front/limit,pitch/limit,intensity,.34))
