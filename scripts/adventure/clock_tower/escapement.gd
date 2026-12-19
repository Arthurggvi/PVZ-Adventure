## 七台差动桥共用的一张十字滑床与两边的锁闩。所有活动件均在入场时装好，运行中只传位置。
extends RefCounted

## 构件装配台。
const Assembly := preload("res://scripts/adventure/clock_tower/assembly.gd")
## 同步运动与坐标。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 整数环面。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 末拍定位压臂。
const Press := preload("res://scripts/adventure/clock_tower/press.gd")
## 星仪专用正交翻架。
const Quadrant := preload("res://scripts/adventure/clock_tower/quadrant.gd")
## 在分度仪进站时接管万向托架。
var quadrant: Quadrant
## 轨槽上表面的高度。最低层的梁腹与钢轨之间留有滑靴净空。
const SILL := -2.529
## 炉前长架过上桥时，三对 6、5、4 格梁合计三十座，运输层只需十二座。
const COUNTERS := 30
## 井床带动炉底和跨接井口上下让位。
var bed: Node3D
## 两侧实际托起承台的柱塞。
var collars: MultiMesh
## 两端的十二只接收器，露出水晶、热锭或校时心轴。
var pistons: MultiMesh
## 下次行程目标露出时从底面点亮的端面。
var jewels: MultiMesh
## 每根梁沿前后有连续的肋骨。两层共十二段。
var ribs: MultiMesh
## 由纵横两套侧槽升出的整段压条，覆盖内部接缝。
var keepers: MultiMesh
## 指向进给端的包铁止口，长度固定。
var ferrules: MultiMesh
## 下桥的滑靴和伸缩座。
var shoes: MultiMesh
## 位于下桥中心的钢柱。
var jacks: MultiMesh
## 跨过下层的两脚拱梁。
var bolsters: MultiMesh
## 沿桥缝运行的成对拉杆、交叉斜撑与通长边梁。
var trusses: MultiMesh
## 相邻石座之间真正升起的黄铜锁榫。
var keys: MultiMesh
## 前后压齿在整段升程内留在机座外。
var rams: Array[Press] = []
## 合轨后各支承都回到一致的分布，无需再更新矩阵。
var at_rest := false

## 在 [param bench] 装配十字井，所有通道在转向之前都要回到零高度。
func _init(bench: Assembly) -> void:
	var ways: Array[Transform3D] = [] # 七行井床连续支承两根交叉的进给轴。
	for row: int in range(-3,4): # 横向导轨与底座凹槽。
		ways.append(Transform3D(Assembly.UP,Deck.CENTER+Vector3.BACK*row*Deck.STEP.y))
	bed = bench.axis(bench.pivot,Vector3.ZERO)
	bench.batch(bed,"slideway",ways)
	quadrant = Quadrant.new(bench)
	collars = _slots(bench,"stanchion",12)
	pistons = _slots(bench,"receiver",12)
	jewels = _slots(bench,"charge",12)
	ribs = _slots(bench,"stringer",24)
	keepers = _slots(bench,"keeper",24,true)
	ferrules = _slots(bench,"ferrule",24,true)
	for j: int in range(24): # 上下梁的止口与侧槽共用蓝钢和象牙色珐琅。
		var band := Color(1.-float(j%2),.0,.0,1.) # 偶数号对应上层压条。
		keepers.set_instance_custom_data(j,band)
		ferrules.set_instance_custom_data(j,band)
	keys = _slots(bench,"splice",60)
	shoes = _slots(bench,"bogie",Deck.COUNT)
	jacks = _slots(bench,"stanchion",Deck.COUNT)
	bolsters = _slots(bench,"bolster",COUNTERS)
	trusses = _slots(bench,"tie",COUNTERS*8)
	for signum: int in [-1,1]: # 前后端的两台止逆机。
		rams.append(Press.new(bench,signum))

## 在 [param bench] 的 [param id] 批次里为 [param count] 个同型零件保留槽位。
## [param bands] 为真时附加区分上下桥的材质位。
func _slots(bench: Assembly, id: String, count: int, bands := false) -> MultiMesh:
	var matrices: Array[Transform3D] = [] # 第一次求值时写入全部实际矩阵。
	matrices.resize(count)
	matrices.fill(Transform3D.IDENTITY)
	return bench.batch(bench.pivot,id,matrices,bands).multimesh

## 在 [param a]、[param b] 两点间安装第 [param slot] 根钢梁。[param normal] 横过轨槽。
## [param depth] 是前后厚度，[param width] 是在架面内量取的宽度。相邻桥在同一条缝内各占一半。
func _tie(slot: int, a: Vector3, b: Vector3, normal: Vector3, depth: float, width: float) -> void:
	var shaft := b-a # 梁的实际长度和方向。
	var basis := Basis(normal*depth,shaft.normalized().cross(normal)*width,shaft) # 保留恒定的截面。
	trusses.set_instance_transform(slot,Transform3D(basis,a))

## [param clock] 给出升降和横移的精确进度。上下交换前先将分流架插入承孔，合轨后才收桁架。
func animate(clock: Motion) -> void:
	for ram: Press in rams: # 两个压头共用同一条刹车曲线。
		ram.advance(clock)
	bed.position.y = -clock.well
	quadrant.advance(clock,SILL-clock.well)
	_lock(clock)
	var loaded := clock.grip>.0001 # 侧架出槽后才更新上桥和伸缩缸。
	if at_rest and not loaded and clock.well==.0:
		return
	at_rest = not loaded and clock.well==.0
	var guide := SILL-clock.well # 炉前回送锭料、星仪抬升翻架时，滑床分别退让至本层要求的深度。
	var axis := Vector3.BACK if clock.vertical else Vector3.RIGHT # 行进方向。
	var across := Vector3.RIGHT if clock.vertical else Vector3.BACK # 轨道宽度方向。
	var pitch := Deck.STEP.y if clock.vertical else Deck.STEP.x # 前进一格的节距。
	var shoulder := (Deck.STEP.x if clock.vertical else Deck.STEP.y)*.5-.041 # 两排邻架预留间隔。
	var fork := 0 # 只有回程组需要长门架。
	var tie := 0 # 斜撑和通长边梁合批。
	for i: int in range(Deck.COUNT): # 下层承柱远离上层时，卸荷柱退到滑床下面。
		var point := clock.frames[i].origin # 真正承载种植格的吊耳。
		var up := clock.frames[i].basis.y # 石座法线，升起的星仪翻架会带动轴孔倾斜。
		var socket := point-up*.691 # 承孔跟随石座偏转，缸杆保持铅垂。
		var base := Vector3(socket.x,guide,socket.z) # 下支点。
		var release := clock.release(i) if loaded or (clock.meridian and clock.sliding) else .0 # 卸载由交接的两副叉共同决定。
		var upper := release>.0 # 在承台离地前，由侧架接手中央柱的荷载。
		var gap := Motion.cam(point.y/.44)*release # 排开前先缩回中央承柱，防止两组滑靴交叠。
		var height := socket.y-base.y # 滑缸到承孔底。
		if upper:
			height = lerpf(height,.142,gap)
			base.y -= gap*.412
		shoes.set_instance_transform(i,Transform3D(Assembly.UP,base))
		jacks.set_instance_transform(i,Transform3D(Assembly.UP*Basis.from_scale(Vector3(1.,1.,height)),base))
		if not upper or clock.meridian:
			continue
		var z := across.cross(axis).dot(Vector3.UP) # 旋向相反时翻转宽度轴，保持上表面法线朝上。
		var foot := socket-up*.039 # 叉架顶脚跟随倾角。
		foot.y = lerpf(guide-.146,foot.y,clock.grip) # 横梁沿竖直滑道托向承孔。
		var run := up.cross(across)*z # 在承台平面内恢复平移桥的进给方向。
		var cap := Basis(across*shoulder*2.,run*z*pitch*.54,up) # 横梁承台。
		bolsters.set_instance_transform(fork,Transform3D(cap,foot))
		fork += 1
		var leg := run*pitch*.329 # 两脚在石座前后各占三分之一的节距。
		var base_y := foot.y+.048 # 外架从导轨上连续升起。
		for side: int in [-1,1]: # 前后脚的移动副和交叉抗剪架。
			var edge := foot+across*shoulder*side # 沿相邻板之间的狭缝走。
			var low := Vector3(edge.x,guide-.165,edge.z) # 伸入基础内的滚靴。
			var sole := Vector3(leg.x,.0,leg.z) # 滑轨平直，只有脚架顶端跟桥面倾斜。
			var top := Vector3(edge.x,base_y,edge.z) # 托住下悬的横梁。
			_tie(tie,low-sole,top-leg,across,.081,.244)
			_tie(tie+1,low+sole,top+leg,across,.071,.199)
			_tie(tie+2,low-sole,top+leg,across,.074,.144)
			_tie(tie+3,low+sole,top-leg,across,.069,.11)
			tie += 4
	bolsters.visible_instance_count = fork
	trusses.visible_instance_count = tie
	var count := 12 if loaded else 0 # 回到止点后接收器留在床下。
	collars.visible_instance_count = count
	pistons.visible_instance_count = count
	jewels.visible_instance_count = count
	ribs.visible_instance_count = count*2
	keepers.visible_instance_count = count*2
	ferrules.visible_instance_count = count*2
	if loaded:
		_link(clock,axis,across,pitch,shoulder,guide)

## [param clock] 给出刚体的统一行程，[param axis] 为输送方向，[param across] 指向同一根梁的两侧。
## [param pitch] 为格距，[param shoulder] 为到侧轨的距离，[param guide] 为当前钢轨底座高度。
func _link(clock: Motion, axis: Vector3, across: Vector3, pitch: float, shoulder: float, guide: float) -> void:
	var slot := 0 # 每轴有一对高压接口和四根吊耳长梁。
	for lane: int in [-3,-2,-1,1,2,3]: # 两个组的中心距永远由机械相位决定。
		var k := absi(lane) # 回程的格数。
		var upper := clock.girder(lane,not clock.underfeed) # 炉前由长桥放行，其他情况下短桥上升。
		var lower := clock.girder(lane,clock.underfeed) # 先离开的下桥让出余量给铜制接口。
		var n := Deck.SIDE-k if clock.underfeed else k # 上轨连通的座数。
		var cross_pitch := Deck.STEP.x if clock.vertical else Deck.STEP.y # 平行轨之间的距离。
		var midpoint := Deck.CENTER+across*lane*cross_pitch # 轨道中点。
		var run := axis # 机床实际进给方向。
		var sign_z := axis.cross(Vector3.UP).dot(across) # 型钢顶面朝上，腹板垂直。
		for side: int in [-1,1]: # 两头的接收销位于同一轮距的边界处。
			for j: int in range(2): # 身下边梁把所有上架、下架石座分别连成整段。
				var point := upper if j==0 else lower # 型钢与相应承架同步。
				var length := pitch*(n if j==0 else Deck.SIDE-n)-.144 # 端部留出锁销行程。
				var at := point+across*side*(shoulder-(.013 if j==0 else .163))-Vector3.UP*.58 # 主梁端点。
				at.y = lerpf(guide-.182,at.y,clock.grip)
				var frame := Basis(run*length,Vector3.UP,across*sign_z) # 工字梁沿行程布置。
				ribs.set_instance_transform(slot*2+j,Transform3D(frame,at))
				var direction := -signi(lane) if (j==0)!=clock.underfeed else signi(lane) # 短架始终反向行进。
				var tip := run*direction # 朝向进给终点。
				var rail := point+across*side*shoulder+Vector3.UP*lerpf(-.319,.102,clock.grip) # 槽中央各占一侧。
				var span := length-.176 # 切口到分段处留白，止口会再伸出一截。
				var stop := Basis(tip,Vector3.UP.cross(tip),Vector3.UP) # 截面随两次进给方向调整。
				keepers.set_instance_transform(slot*2+j,Transform3D(stop*Basis.from_scale(Vector3(span,1.,1.)),rail))
				var head := rail+tip*(span*.5-.149)-across*side*.062 # 端头只在本段的最后一块板上。
				ferrules.set_instance_transform(slot*2+j,Transform3D(stop,head))
			var hole := midpoint+axis*side*pitch*3. # 两端的接收孔。
			var free := absf((hole-lower).dot(axis))/pitch-float(Deck.SIDE-n)*.5 # 负数表示孔位仍在下桥投影中。
			var thrust := clock.lift[k]*Motion.cam((free+.168)/.576) # 端面完全让开后再接通。
			var foot := hole+Vector3.UP*(guide-.418) # 连接井底铜管。
			var cover := float(n)*.5-absf((hole-upper).dot(axis))/pitch # 上桥覆到柱塞的有效面积。
			var roof := upper.y # 柱塞遇到回程梁的标高。
			var reach := lerpf(-.923,roof-.877,Motion.cam((cover+.142)/.599)) # 柱头没有吊耳可以对接时留在槽内。
			var top := hole+Vector3.UP*lerpf(guide-.251,reach,thrust) # 对接上层箱梁下的母孔。
			var exposure := .342*thrust # 夹爪在进给槽中最多露出一段晶尖。
			collars.set_instance_transform(slot,Transform3D(Assembly.UP*Basis.from_scale(Vector3(1.21,1.21,top.y-foot.y)),foot))
			pistons.set_instance_transform(slot,Transform3D(Assembly.UP,top))
			jewels.set_instance_transform(slot,Transform3D(Basis(Vector3.UP,clock.traverse[k]*PI).scaled(Vector3.ONE*.227),top-Vector3.UP*(.654-exposure*.11)))
			slot += 1

## [param clock] 接近换轨刻度时，沿梁顶升出三十对锁榫。接口处留一道断缝，只有真正相邻的石座才连成一片。
func _lock(clock: Motion) -> void:
	var vertical := clock.vertical # 在两根轴都藏入井床后才换向。
	var grab := clock.grip # 锁榫由同一根叉架托起。
	if grab<.002:
		keys.visible_instance_count = 0
		return
	var along := Vector3.BACK if vertical else Vector3.RIGHT # 锁的长度与运动方向一致。
	var across := Vector3.RIGHT if vertical else Vector3.BACK # 承力面两侧留出平衡臂。
	var pitch := Deck.STEP.y if vertical else Deck.STEP.x # 本轮沿轨相邻两座的节距。
	var offset := (Deck.STEP.x if vertical else Deck.STEP.y)*.293 # 锁扣位置。
	var frame := Basis(along,Vector3.UP.cross(along),Vector3.UP) # 金丝窄面朝上。
	var slot := 0 # 每条七格轨有五道内部接缝。
	for lane: int in [-3,-2,-1,1,2,3]: # 中轴完全不用解锁。
		for small: bool in [false,true]: # 长梁和短梁上的接合面分别定位。
			var n := absi(lane) if small else Deck.SIDE-absi(lane) # 当前整体座数。
			var center := clock.girder(lane,small) # 到换轴前一瞬才放手。
			for link: int in range(1,n): # 相邻箱梁间落入两个真实锁扣。
				var midpoint := center+(along*pitch*(link-n*.5)+Vector3.UP*lerpf(-.236,.027,grab)) # 销面抬出边沿。
				for side: int in [-1,1]: # 两侧卡在同一轨道。
					keys.set_instance_transform(slot,Transform3D(frame,midpoint+across*offset*side))
					slot += 1
	keys.visible_instance_count = slot
