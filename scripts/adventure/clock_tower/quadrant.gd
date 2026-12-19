## 星仪层的双面分度盘和两组成直角的翻架。只有传动轴入槽后才抬升，离站前折回井壁。
extends RefCounted

## 网格库与公用材质。
const Assembly := preload("res://scripts/adventure/clock_tower/assembly.gd")
## 台面坐标与七孔环。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 与占格和攻击行共用的凸轮。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 测量销在星盘上的间距，单位米，与加工图的刻线一致。
const UNIT := .199
## 盘面向上倾斜，背面的卧轴仍与转轴垂直。
const READ := Basis(Vector3.RIGHT,-.376)
## 两部翻架在中间交接，允许同一根销先后抵住两副叉。
const BANK := Deck.COUNT*2
## 七瓣星图是按承台边界切开的金属镶嵌件。只用一个网格提交四十九份实际坐标。
var rete: MeshInstance3D
## 在镶嵌网格的局部坐标系中，记录每块石座离开第四站日轨落点的位移与进给方向上的倾角。
var seats := PackedVector4Array()
## 太阳焦斑经过星盘时，星瓣和齿轮共用同一份材质参数。
var metal: ShaderMaterial
## 不动的星盘无需每帧重交四十九个偏移量。
var settled := -1
## 井壁拨动的一整排校时仪。
var wheelhouse: Node3D
## 右输出轴和它的支承随外站一起伸出。中央七面程序盘仍与七道竖槽同轴。
var outboard: Node3D
## 七座带轴承的双面分度盘。
var holders: Array[Node3D] = []
## 转盘上读数的部分沿着竖直圆周运动，外框不动。
var wheels: Array[Node3D] = []
## 贴在同一片镂空板背面的横向刻线，安装角扣除纵轴已转过的象限。
var verso: Array[Node3D] = []
## 每面刻七行七列销孔。由每孔是否有弹出的铜销区分活动孔和闲孔。
var pins: Array[MultiMesh] = []
## 最近一次写入两侧的销阵编号。翻转中途绝不切换零件。
var cut := Vector2i(-1,-1)
## 两侧与主轴啮合的扇面配重。
var fans: Array[Node3D] = []
## 藏入井床的两套正交翻架。
var sections: Array[Node3D] = []
## 两边伸到板面压住铜边的夹爪，销就位时闭合。
var clamps: Array[MultiMesh] = []
## 压在石座底部的双叉。
var saddles: Array[MultiMesh] = []
## 外跨的轴套，接在折尺末端。
var joints: Array[MultiMesh] = []
## 从滑靴往上推动叉架的杆件。
var struts: Array[MultiMesh] = []
## 相邻万向节之间的连杆。
var links: Array[MultiMesh] = []
## 两套竖直齿弧的短边，隔着格缝推动第一根竖尺。
var sectors: Array[MultiMesh] = []
## 直接连接立式扇轮与回程短梁的有槽摆臂。
var cranks: Array[MultiMesh] = []
## 两面的六条短梁在中间都留出一列公用的量角轮。
var elbows: Array[MultiMesh] = []
## 当前活塞的中心坐标，按分度轮号与入料孔号保存，用于连接实际相邻的两处转轴。
var clevis := PackedVector3Array()

## 在 [param bench] 将所有动件预装到升降机上，沿负 Z 侧避开中央闩靴。
func _init(bench: Assembly) -> void:
	metal = bench.surface
	seats.resize(Deck.COUNT)
	rete = bench.put(bench.pivot,"rete",Deck.CENTER,1.,Assembly.UP)
	rete.extra_cull_margin = 8.
	rete.visible = false
	clevis.resize(Deck.COUNT)
	wheelhouse = bench.axis(bench.pivot,Deck.CENTER+Vector3.FORWARD*7.655)
	wheelhouse.visible = false
	for lane: int in range(-3,4): # 各轮轴心间距与每条分度轨相同。
		var post := bench.axis(wheelhouse,Vector3.RIGHT*(Deck.STEP.x*lane)) # 伸出后叉座保持不动。
		holders.append(post)
		bench.put(post,"limb",Vector3.ZERO,1.,READ)
		var clockface := bench.axis(post,Vector3.ZERO) # 纵向分度完毕后，水平耳轴把反面翻到正前方。
		wheels.append(clockface)
		var front := bench.axis(clockface,Vector3.BACK*.099) # 轴心位于盘厚的一半，转动时两侧等距。
		bench.put(front,"star_register",Vector3.ZERO)
		pins.append(_rack(bench,front,"tumbler",Deck.COUNT,true))
		var back := bench.axis(clockface,Vector3.FORWARD*.099) # 每只贯通孔的背侧装有另一组弹簧销。
		verso.append(back)
		bench.put(back,"star_register",Vector3.ZERO)
		pins.append(_rack(bench,back,"tumbler",Deck.COUNT,true))
	for signum: int in [-1,1]: # 安装在左右输出轴上的扇形齿板。
		var center := Vector3(signum*9.823,-.093,-.749) # 两根轴在同一条水平线上。
		var bearing := bench.axis(wheelhouse,Vector3.ZERO) # 正常时两架共轴，井壁断开时只有右座外移。
		if signum>0:
			outboard = bearing
		fans.append(bench.put(bearing,"octant",center,1.356))
		bench.put(bearing,"acorn",center+Vector3.BACK*.393,2.296,READ)
		bench.link(bearing,"rod",center+Vector3.FORWARD*.669,center+Vector3.FORWARD*.669+Vector3.DOWN*6.894,.354)
	bench.link(wheelhouse,"gold_rod",Vector3(-10.27,.0,-.456),Vector3(10.27,.0,-.456),.206)
	for axis: int in range(2): # 分别沿纵、横方向走尺，交接时两副同时承重。
		var rack := bench.axis(bench.pivot,Vector3.ZERO) # 合拢时一并停止绘制。
		sections.append(rack)
		rack.visible = false
		saddles.append(_rack(bench,rack,"stirrup",Deck.COUNT))
		clamps.append(_rack(bench,rack,"navette",BANK))
		joints.append(_rack(bench,rack,"acorn",BANK))
		struts.append(_rack(bench,rack,"parallel_rod",BANK))
		links.append(_rack(bench,rack,"alidade",72))
		sectors.append(_rack(bench,rack,"octant",Deck.SIDE))
		cranks.append(_rack(bench,rack,"alidade",Deck.SIDE))
		elbows.append(_rack(bench,rack,"acorn",Deck.SIDE))

## [param bench] 在 [param parent] 下为 [param id] 保留 [param size] 个实例。[param addresses] 为真时开放逐销色码。
func _rack(bench: Assembly, parent: Node3D, id: String, size: int, addresses := false) -> MultiMesh:
	var placement: Array[Transform3D] = [] # 首次入站时才确定具体行程。
	placement.resize(size)
	placement.fill(Transform3D.IDENTITY)
	return bench.batch(parent,id,placement,addresses).multimesh

## [param clock] 给出进料齿位，[param longitudinal] 给出轴向。将实际的 (原孔，目标孔) 制成七条星迹。
func _perforate(clock: Motion, longitudinal: bool) -> void:
	var side := int(not longitudinal) # 0 是正面，1 是背面。
	var pattern := 7*(3+clock.incoming)+side*(3+clock.outgoing()) # 拨杆换相只影响横轮的新齿位。
	if cut[side]==pattern:
		return
	cut[side] = pattern
	for lane: int in range(-3,4): # 每座盘解决一片七乘七的孔位。
		var mask := pins[(lane+3)*2+side] # 一只程序盘背面有相反的读数方向。
		var spin := clock.winding(lane,longitudinal) # 两侧的短臂互为平衡。
		var advance := clock.teeth(lane,longitudinal) # 对应一根实物齿条的实际进给量。
		for u: int in range(-3,4): # 入料端的原始距离。
			for v: int in range(-3,4): # 刻在纵尺上的候选高度。
				var id := (u+3)*7+v+3 # 用孔位本身作索引，换面时仍复用原来的销。
				var engaged := Deck.residue(u+advance)==v # 每一行恰好升起一枚销。
				var at := Vector3(u*UNIT,spin*v*UNIT,.097 if engaged else .034) # 闲置孔藏入暗色的导板内。
				var source := Vector2i(lane,u) if longitudinal else Vector2i(u,Deck.residue(lane-u+clock.incoming)) # 从中转行倒查原来的承座。
				var route := float(Deck.index(source))/48. # 与鼠标指向的托盘共用地址。
				var link := engaged and u<3 and v<3 # 亮线只连同一截齿条上相邻的两枚销，端部断开。
				var tilt := Basis(Vector3.BACK,.0 if spin>.0 else -PI*.5) # 铰链随哪一端先抬起而反转。
				var size := 1. if engaged else .613 # 缩回的销在盘面只露出小孔和黄铜边。
				mask.set_instance_transform(id,Transform3D(tilt*Basis.from_scale(Vector3(size,size,1.)),at))
				mask.set_instance_custom_data(id,Color(float(engaged),float(absi(v-u)>3),route,float(link)))

## [param clock] 驱动两个角行程和翻面的公共耳轴。左右扇板拨动同一根轴，翻面期间盘面锁在止点。
func _drive(clock: Motion) -> void:
	var t := clock.beat # 本站经过的秒拍。
	var show := Motion.cam((t-5.876)/1.936)*(1.-Motion.cam((t-13.624)/1.309)) # 程序轮随齿条升出槽口。
	wheelhouse.visible = show>.0001
	if not wheelhouse.visible:
		return
	wheelhouse.position.y = lerpf(-6.624,.733 if clock.unbound else 1.739,show) # 失去外站后只升到内侧离合挡。
	_perforate(clock,true)
	_perforate(clock,false)
	var tilt := READ*Basis(Vector3.RIGHT,PI*clock.handover) # 外叉绕物理水平轴旋转整整半圈。
	for lane: int in range(-3,4): # 与分度销共角度，绝无独立计时。
		var front := -clock.winding(lane,true)*Motion.sweep(lane,t-8.) # 第一圈从正面看。
		var rear := -clock.winding(lane,false)*Motion.sweep(lane,t-11.) # 第二圈从反面看，轴速取反。
		var offset := .197*absf(lane)*(1.-show) # 相邻支座啮合的微小行程差。
		holders[lane+3].position.y = -offset
		verso[lane+3].basis = Basis(Vector3.RIGHT,PI)*Basis(Vector3.BACK,-clock.winding(lane,true)*PI*.5)
		wheels[lane+3].basis = tilt*Basis(Vector3.BACK,front-rear)
	for i: int in range(2): # 左扇抵住第一挡，横轴接手后从另一面回程。
		var signum := -1. if i==0 else 1. # 两架的自由端朝外。
		var sweep := Motion.sweep(3,t-8.)-Motion.sweep(3,t-11.) # 扇板上下端分别交出一次扭矩。
		var angle := PI*.25+signum*(sweep-PI*.5) # 扇面在同侧立柱前走过九十度。
		fans[i].basis = READ*Basis(Vector3.BACK,angle).scaled(Vector3.ONE*1.356)

## [param clock] 的第四站把图案拼成圆盘，第五站卸下它。孔位与石座共用同一份世界坐标，月轨会把整图送到右侧一格。
func _chart(clock: Motion) -> void:
	# 第一扇在横轮接管时抬起，下一站纵轮退出时退回铜槽里。
	var opening := Motion.cam((clock.beat-10.561)/1.472) if clock.stop==3 else 1.-Motion.cam((clock.beat-8.55)/1.62) # 推动镶条露出釉面的行程。
	rete.visible = opening>.005
	var align := Motion.cam((clock.beat-13.373)/.691) if clock.stop==3 else 1.-Motion.cam((clock.beat-7.854)/.903) # 合拢才让光线沿刻度通过。
	metal.set_shader_parameter("registration",Vector2(opening,align))
	if not rete.visible:
		settled = -1
		return
	var notch := -1 if clock.sliding else clock.notch() # 镶条只在日食停留段静止。
	if notch>=0 and notch==settled:
		return
	settled = notch
	for i: int in range(Deck.COUNT): # 网格以第四次进给的日轨终点为基准，背向原点的外缘能越过两端接缝。
		var offset := clock.frames[i].origin-Deck.rest(Deck.at(i,4)) # 嵌件以每块石座中心为原点回转。
		var up := clock.frames[i].basis.y # 用实际法线求坡度，交接和落座时必为零。
		var angle := atan2(-up.z if clock.vertical else -up.x,up.y) # 沿 Z 轴或 X 轴的有符号仰角。
		seats[i] = Vector4(offset.x,-offset.z,offset.y,angle)
	metal.set_shader_parameter("seats",seats)

## 从 [param clock] 读取每块旧托盘的实时位置及下方的 [param bed] 滑床标高。另一套桥动起来时销阵已完全退出。
func advance(clock: Motion, bed: float) -> void:
	if not clock.meridian:
		rete.visible = false
		wheelhouse.visible = false
		sections[0].visible = false
		sections[1].visible = false
		return
	if clock.disrupted:
		rete.hide()
		metal.set_shader_parameter("registration",Vector2.ZERO)
	else:
		_chart(clock)
	_drive(clock)
	var t := clock.beat # 横向接臂先入槽，再给纵向接臂卸力。
	var a := Motion.cam((t-7.128)/.817)*(1.-Motion.cam((t-11.024)/.462)) # 纵向架交接量。
	var b := Motion.cam((t-10.513)/.463)*(1.-Motion.cam((t-14.062)/.717)) # 横向架交接量。
	_raise(clock,bed,0,a)
	_raise(clock,bed,1,b)

## [param axis] 为零时沿前后，另一组沿左右。按 [param grip] 从 [param bed] 将侧叉推向 [param clock] 的承座。
func _raise(clock: Motion, bed: float, axis: int, grip: float) -> void:
	sections[axis].visible = grip>.0001
	if not sections[axis].visible:
		return
	var longitudinal := axis==0 # 前后与左右两条进给轴。
	var run := Vector3.BACK if longitudinal else Vector3.RIGHT # 横尺指向实际的正行程方向。
	var face := run.cross(Vector3.UP) # 侧面的销头朝向，纵桥朝左，横桥朝前。
	var width := Deck.STEP.x if longitudinal else Deck.STEP.y # 可用截面宽度。
	var margin := width*.5-.048 # 两侧各有自己的单列滑道。
	var span := Basis(face*width,Vector3.UP,face.cross(Vector3.UP)) # 鞍座的净宽与承台匹配。
	var cheek := Basis(run,Vector3.UP,face) # 轮缘上的量角尺。
	for i: int in range(Deck.COUNT): # 每个铰点保持自己的原始编号。
		var q := clock.source[i] # 进站时尚未旋转的托盘位置。
		var slot := Deck.index(Vector2i(q.y,q.x) if longitudinal else clock.first(q)) # 同一轴上的七枚销连续放置。
		var tilt := Basis(face,clock.folds[(q.x if longitudinal else clock.first(q).y)+3]) if longitudinal==clock.vertical else Basis.IDENTITY # 叉与板绕同一组销转动。
		var lip := tilt.y*(.428 if longitudinal else .537) # 两个方向的转轴分开半个叉厚。
		var hub := clock.frames[i].origin-lip # 卡口落在倾斜托盘的实际侧壁上。
		hub.y = lerpf(bed-.067,hub.y,grip)
		clevis[slot] = hub
		saddles[axis].set_instance_transform(i,Transform3D(tilt*span,hub-tilt.y*.331))
		for j: int in range(2): # 立柱在缝中滑动，不穿过回程后另一路的承台。
			var side := 1. if j==0 else -1. # 一对外露的承力轴。
			var knuckle := hub+face*margin*side # 顶端铰心。
			var base := Vector3(knuckle.x,bed-.241,knuckle.z) # 同步导靴随水平进给。
			var rod := Basis(run,knuckle-base,face) # 保留杆件宽度。
			var sleeve := Basis(run*side,Vector3.UP,face*side*.391) # 轴头没入铜耳，不侵占相邻座。
			joints[axis].set_instance_transform(2*i+j,Transform3D(tilt*sleeve,knuckle-face*.049*side))
			struts[axis].set_instance_transform(2*i+j,Transform3D(rod,base))
			var open := Motion.cam((grip-.779)/.221) # 下行前先张开，上行后再扣合。
			var wrist := Basis(run*side,Vector3.UP,face*side)*Basis(Vector3.RIGHT,-.638*(1.-open)) # 爪背顺尺口偏转。
			clamps[axis].set_instance_transform(2*i+j,Transform3D(tilt*wrist,knuckle+lip))
	var link := 0 # 每条非零轴有五对直连杆，中间零轴有六对。
	for lane: int in range(-3,4): # 相邻销位跨过端点时由相反方向的扇面接走。
		var steps := clock.teeth(lane,longitudinal) # 当前分度轮的实际进给。
		var pivot := Deck.CENTER+face*((-lane if longitudinal else lane)*width+margin) # 每对叉之间的竖直量角尺。
		pivot.y = lerpf(bed-2.227,-2.386,grip)
		# 短架的孔距关于轴心对称。取穿过质心的铰轴，偶数孔时使用两枚相邻销的中心。
		var mid := (lane+3)*7+3 # 零行程用中央销，仍允许调高。
		var count := absi(steps) # 短架上有几枚相间的铰销。
		var first := mid+4-count if steps>0 else (mid-3 if steps<0 else mid) # 第一枚返程销。
		var last := first+maxi(0,count-1) # 最后一枚返程销。
		var pin := (clevis[first]+clevis[last])*.5+face*margin # 伸缩臂的外端与回程梁同轴。
		var radius := pin-pivot # 轮心到短梁质心的实际传力方向。
		var angle := atan2(radius.y,radius.dot(run)) # 有槽扇面在此方向上读取销的位置。
		var profile := Basis.from_scale(Vector3(.887,.887,.214)) # 扇形齿始终在下层，只有窄摆臂伸到上桥。
		var fan := cheek*Basis(Vector3.BACK,angle-PI*.25)*profile # 以真实轴距为半径的扇形分度尺。
		sectors[axis].set_instance_transform(lane+3,Transform3D(fan,pivot))
		var crank := Basis(radius,face.cross(radius.normalized())*1.29,face*.426) # 伸缩槽里有一根明亮的传动条。
		cranks[axis].set_instance_transform(lane+3,Transform3D(crank,pivot+face*.021))
		elbows[axis].set_instance_transform(lane+3,Transform3D(cheek*Basis.from_scale(Vector3(1.266,1.266,.474)),pin))
		for row: int in range(6): # 转过半程的两段梁分开，各自保留连续的铰接点。
			if Deck.residue(row-3+steps)==3:
				continue
			var id := (lane+3)*7+row # 下一枚销恰好在相邻槽。
			var a := clevis[id] # 前一座已实际抵达的高度。
			var delta := clevis[id+1]-a # 在不等高的两枚销之间张开连杆。
			var bar := Basis(delta,face.cross(delta.normalized()),face*.487) # 两端保持圆形，杆身长度由销距给出。
			for j: int in [-1,1]: # 每段梁两边都有搭扣。
				links[axis].set_instance_transform(link,Transform3D(bar,a+face*j*margin))
				link += 1
