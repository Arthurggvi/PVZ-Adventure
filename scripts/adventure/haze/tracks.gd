## 仅战斗时更新半分辨率接触图。地形材质用红色压泥、绿色推水、蓝色遮住天空倒影。
extends SubViewport

## 每个脚点的姿态和实际战斗角色共享。
const Man := preload("res://scripts/adventure/haze/infantry.gd")
## 压痕按世界脚点、落地秒数、带脚侧符号的重量记录。大于 1.5 时为爆炸。
var marks: Array[Vector4] = []
## 绘图在独立的二维画布内，不触发额外三维渲染。
var ink := Node2D.new()
## 航迹不拥有战斗节点，在父场景退出时一起释放。
var orders: Node
## 当前战斗时间，暂停时停止推进。
var now := .0
## 从原生脚点到设计画幅的换算。
var framing := Transform2D.IDENTITY
## 刚结束移动的最后一帧也要清空倒影。
var dirty := true

## 每一滴的出生点、时间和渗开半径，按停留次序覆盖。
var stains: Array[Vector4] = []
## 碾压后左右履带的泥血，限制保留的可见段数。
var ruts: Array[Vector4] = []
## 只保存渗色与浓度，水线、色泽与流动在泥地着色时求值。
var runoff := SubViewport.new()
## 同一片土壤上的暗红与碎滴。
var puddles := Node2D.new()
## 控制凝固前的更新间隔。
var dry_at := -1.
## 上次涂布时的相机，镜头回震时重新投影。
var stain_camera := Transform2D.IDENTITY

## [param war] 提供在场人员，输出只写入本局的 [param clay]。
func setup(war: Node, clay: ShaderMaterial) -> void:
	orders = war
	disable_3d = true
	size = Vector2i(533,300)
	transparent_bg = true
	handle_input_locally = false
	render_target_update_mode = SubViewport.UPDATE_ONCE
	var sum := CanvasItemMaterial.new() # 让同一块泥里可以同时有水波和人影。
	sum.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	ink.scale = Vector2(.5,.5)
	ink.material = sum
	ink.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ink.draw.connect(_stamp)
	add_child(ink)
	clay.set_shader_parameter(&"contact",get_texture())
	runoff.size = Vector2i(800,450)
	runoff.disable_3d = true
	runoff.transparent_bg = true
	runoff.handle_input_locally = false
	runoff.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(runoff)
	puddles.scale = Vector2(runoff.size)/Vector2(1066.,600.)
	puddles.material = sum
	runoff.add_child(puddles)
	puddles.draw.connect(_soak)
	clay.set_shader_parameter(&"runoff",runoff.get_texture())

## 记录 [param point] 的落脚， [param force] 的正负区分两只脚。炮弹只产生大水圈。
func press(point: Vector2,force: float) -> void:
	marks.append(Vector4(point.x,point.y,now,force))
	if marks.size()>58:
		marks.pop_front()

## [param time] 与降雨同钟， [param camera] 在种植区摇动时对齐涟漪。
func advance(time: float,camera: Transform2D) -> void:
	now = time
	framing = camera
	if (not stains.is_empty() or not ruts.is_empty()) and (dry_at>=time or not stain_camera.is_equal_approx(camera)):
		stain_camera = camera
		runoff.render_target_update_mode = SubViewport.UPDATE_ONCE
		puddles.queue_redraw()
	while not marks.is_empty() and now-marks[0].z>11.:
		marks.pop_front()
	var moving: bool = not marks.is_empty() or not orders.units.is_empty() # 交战间歇不提交空画布。
	if moving or dirty:
		render_target_update_mode = SubViewport.UPDATE_ONCE
		ink.queue_redraw()
	dirty = moving

## 脚底分开留下前掌和跟部。环形水纹在泥地上被真实水位截去。
func _stamp() -> void:
	for mark: Vector4 in marks: # 只在迈出一步或弹着时加入记录。
		var age := maxf(.0,now-mark.z) # 入水后波面扩散并衰减。
		var point := framing*Vector2(mark.x,mark.y) # 触点跟随相机。
		var force := absf(mark.w) # 冲锋压痕深，炮击的冲击更远。
		if force<1.5:
			var tint := Color(1.,.0,.0,(1.-smoothstep(3.,11.,age))*force) # 沟里慢慢回水。
			ink.draw_set_transform(point,mark.w*.134,Vector2(1.,.84))
			ink.draw_line(Vector2(-7.,.0),Vector2(.6,.0),tint,6.9,true)
			ink.draw_line(Vector2(3.1,.0),Vector2(7.,.0),tint,6.24,true)
		if age<1.04:
			ink.draw_set_transform(point,.0,Vector2(1.,.389))
			var r := (3.1+35.*sqrt(age))*force # 外圈逐渐减速。
			ink.draw_arc(Vector2.ZERO,r,0.,TAU,20,Color(.0,1.,.0,1.-age*.957),2.81,true)
			if age>.17:
				ink.draw_arc(Vector2.ZERO,r*.67,0.,TAU,19,Color(.0,1.,.0,.54*(1.-age*.957)),2.18,true)
	for man: Man in orders.units: # 倒像反向贴着靴子，交给水面扰动和裁切。
		if not orders.alive(man) or not is_instance_valid(man.actor) or man.act==Man.Act.DROP:
			continue
		ink.draw_set_transform(framing*man.global_position,.0,Vector2(man.scale.x,-.76))
		man.cast.paint(man.actor,ink,Color(.0,.0,3.8,1.))
	ink.draw_set_transform(Vector2.ZERO)

## [param at] 为落点，[param amount] 用于区分斑点和积血。只在渗开时或镜头移动后更新。
func stain(at: Vector2,amount: float) -> void:
	stains.append(Vector4(at.x,at.y,now,amount))
	if stains.size()>34:
		stains.pop_front()
	dry_at = now+2.18

## 红通道沿泥沟漫开，绿通道标出刚落下的湿边，蓝通道保留离散飞溅。
func _soak() -> void:
	for rut: Vector4 in ruts: # 血与车辙同时印进泥地，在积水下扩散。
		var at := stain_camera*Vector2(rut.x,rut.y) # 两条履带前后错开。
		var power := rut.w*(.63+.36*sin(rut.x*.174)) # 凝结的血块断续挂在履齿上。
		var fresh := 1.-smoothstep(.2,2.17,now-rut.z) # 新鲜的湿反光。
		for side: float in [-1.,1.]: # 前后两侧履带宽度略有不同。
			var origin := at+Vector2(8.*side,side*8.3) # 透视下两条平行压痕。
			puddles.draw_line(origin+Vector2(-7.,1.),origin+Vector2(6.,.0),Color(.32*power,.08*fresh,.03,.96),6.4,true)
			puddles.draw_line(origin+Vector2(5.,-4.),origin+Vector2(1.,5.),Color(.432*power,.11*fresh,.28,.99),2.31,true)
	for item: Vector4 in stains: # 不同大小的泥点和沾污区，从中心向旁边的车辙扩散。
		var age := maxf(.0,now-item.z) # 接触水面后的秒数。
		var wet := 1.-smoothstep(.38,2.13,age) # 在后续受击时重新点亮小块湿边。
		var at := Vector2(item.x,item.y) # 使用游戏逻辑坐标以跟随相机。
		var seed := at.x*.061+at.y*.71 # 确保同一处流向不会逐帧跳动。
		var radius := item.w*(.43+.57*smoothstep(.0,1.68,age)) # 重伤面积增长较快。
		puddles.draw_set_transform(stain_camera*at,.24*sin(seed),Vector2(radius,.567*radius))
		for j: int in 9: # 若干大小不同的血块，土壤渗色后看不到单个圆。
			var angle := j*2.4+seed # 沿圆周错开分布。
			var arm := Vector2.from_angle(angle)*(j*2.39) # 往外的沟纹越来越细。
			var tint := Color(.326,.14*wet,.0,.97) # 相邻的点会相互覆盖。
			puddles.draw_circle(arm,13.-j*.82,tint)
		for j: int in 16: # 细小飞溅落在主痕外。
			var spot := Vector2.from_angle(j*6.913+seed*3.1)*(23.+j*1.43) # 外溅范围。
			var width := 1.36+.82*cos(j*3.931+seed) # 凝块的厚薄。
			puddles.draw_line(spot,spot*1.146,Color(.343,wet*.33,.821),width,true)
	puddles.draw_set_transform(Vector2.ZERO)

## [param point] 处的后轮留下 [param strength] 强度的拖尾，随继续行进衰减。
func track(point: Vector2,strength: float) -> void:
	ruts.append(Vector4(point.x,point.y,now,strength))
	if ruts.size()>132:
		ruts.pop_front()
	dry_at = now+2.18
