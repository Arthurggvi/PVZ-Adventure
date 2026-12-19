## 四档卡书金工。切角卡使用窄金线与珠宝仪盘，圆角书封仍保有铸金枝冠。
extends RefCounted
class_name RiftPhysicalFrame

## 同一瓣的腰、上肩和冠顶使用三个色阶，保持十二瓣在前后两块宝石上的切割方向一致。
const FACET_COLORS: Array[Vector3i]=[
	Vector3i(4,3,3),Vector3i(3,6,6),Vector3i(6,5,3),Vector3i(5,3,5),
	Vector3i(4,5,3),Vector3i(5,4,5),Vector3i(3,5,4),Vector3i(4,3,5),
	Vector3i(5,4,3),Vector3i(4,5,4),Vector3i(3,6,3),Vector3i(6,4,6),
]

## [param profile] 实际分档，返回釉/纸、蚀刻金属和抛光肩三类材料。
static func materials(profile:RiftFinishProfile)->Array:
	if profile.tier==0:
		return [RiftPhysicalInk.hardware(profile.enamel,0.,.82,3),RiftPhysicalInk.solid(profile.trim,.04,.83),RiftPhysicalInk.solid(profile.polish,.05,.75)]
	return [
		RiftPhysicalInk.hardware(profile.enamel,.13,profile.rough,1),
		RiftPhysicalInk.hardware(profile.trim,profile.metal,.44),
		RiftPhysicalInk.hardware(profile.polish,profile.metal,.28),
	]

## [param profile] 纸坯工艺；整卡和货架共用切边的层压或滚光材质。
static func edge_material(profile:RiftFinishProfile)->Material:
	return RiftPhysicalInk.hardware(profile.enamel,profile.metal*.68,.52,6 if profile.clipped_corners else 2,profile)

## [param parent] 装框面，[param parts] 对象的部件表，[param profile] 工艺，[param z] 相对面高，[param reverse] 是否为背板附件。
static func install(parent:Node3D,parts:RiftPhysicalParts,profile:RiftFinishProfile,z:float,reverse:bool=false)->void:
	var prefix:String="back_" if reverse else "" # 前后板有独立卡位。
	var frame:=parts.pivot(parent,prefix+"frame",-1,Vector3(0,0,z)) # 框体枢轴与树中其它部件无绑定。
	RiftPhysicalParts.strip(frame)
	var root:Node3D=RiftPhysicalParts.hardware(frame,"BeadedRail") if profile.tier else frame # 棉纸仅有压痕。
	var mats:=materials(profile) # 全部光泽来自自身金属度与法线。
	var shape: int=4 if profile.clipped_corners else profile.tier # 切角卡和同阶圆角封书各有一副模具。
	RiftReliefMesh.mount_shared(root,"frame/%d"%shape,mats,_frame_mold.bind(shape))
	for i:int in 4: # 四角各自绕卡坯法线调整，保持同向面绕序。
		var role:String=prefix+"corner" # 工装可以从前后同时换件。
		if profile.tier==0:
			parts.retire(role,i)
			continue
		var p:=Vector3(1.165 if i in [0,3] else -1.165,1.645 if i<2 else -1.645,z+.004) # 角栓定位中心。
		var corner:=parts.pivot(parent,role,i,p) # 装配臂可直接夹取此枚角套。
		RiftPhysicalParts.strip(corner)
		corner.rotation.z=i*PI*.5
		var hardware:=RiftPhysicalParts.hardware(corner,"CastShoulder") # 护套跨在连续轨道上缘。
		if profile.clipped_corners:
			hardware.position.z=.009
			RiftReliefMesh.mount_shared(hardware,"corner/cut",mats,_clipped_corner)
		else:
			hardware.position.z=.020 if profile.tier==1 else .029
			RiftReliefMesh.mount_shared(hardware,"corner/%d"%profile.tier,mats,_corner.bind(profile.tier))

## [param mold] 共用的外框铸模，[param shape] 圆角工艺为 0 到 3，切角工艺为 4。
static func _frame_mold(mold:RiftReliefMesh,shape:int)->void:
	match shape:
		0:
			_track(mold,.042,[Vector2(0,0),Vector2(.32,.008),Vector2(.6,.004),Vector2(1,0)],[0,1,2])
		1:
			_track(mold,.084,[Vector2(0,0),Vector2(.22,.026),Vector2(.48,.030),Vector2(.58,.010),Vector2(.83,.010),Vector2(1,0)],[1,2,1,0,1])
		2:
			_track(mold,.109,[Vector2(0,0),Vector2(.18,.037),Vector2(.32,.037),Vector2(.45,.013),Vector2(.67,.014),Vector2(.80,.029),Vector2(.91,.024),Vector2(1,0)],[1,2,1,0,1,2,1])
		3:
			_track(mold,.115,[Vector2(0,0),Vector2(.16,.034),Vector2(.28,.042),Vector2(.43,.016),Vector2(.58,.013),Vector2(.69,.029),Vector2(.84,.035),Vector2(1,0)],[1,2,1,0,1,1,2])
		4:
			_track(mold,.045,[Vector2(0,0),Vector2(.20,.012),Vector2(.45,.006),Vector2(.78,.006),Vector2(.88,.011),Vector2(1,0)],[1,2,0,1,2],true)

## [param mold] 共享框模，[param width] 轨宽，[param section] 归一化横位与肩高，[param slots] 分段材质，[param clipped] 是否压在八边切角内。
static func _track(mold:RiftReliefMesh,width:float,section:Array[Vector2],slots:Array[int],clipped:bool=false)->void:
	var outer:=RiftPhysicalMesh.clipped_ring(2.342,3.302,.208) if clipped else contour(2.365,3.325,.124) # 轨道避开纸芯的倒角带。
	var inner:=RiftPhysicalMesh.clipped_ring(2.342-2.*width,3.302-2.*width,.208-width*(2.-sqrt(2.))) if clipped else contour(2.365-2.*width,3.325-2.*width,maxf(.03,.124-width)) # 切角两条斜肩也保持等距。
	for step:int in slots.size(): # 每个材料面与前后肩共用同一边界。
		var a:Vector2=section[step] # 外侧分段。
		var b:Vector2=section[step+1] # 内侧分段。
		for i:int in outer.size(): # 沿真实边框闭合一圈。
			var j:int=(i+1)%outer.size() # 下一断面。
			var p:=RiftReliefMesh.xyz(outer[i].lerp(inner[i],a.x),a.y) # 外肩起点。
			var q:=RiftReliefMesh.xyz(outer[j].lerp(inner[j],a.x),a.y) # 外肩终点。
			var r:=RiftReliefMesh.xyz(outer[j].lerp(inner[j],b.x),b.y) # 内肩终点。
			var t:=RiftReliefMesh.xyz(outer[i].lerp(inner[i],b.x),b.y) # 内肩起点。
			mold.tri(slots[step],p,q,r)
			mold.tri(slots[step],p,r,t)

## [param mold] 切角护套。窄角靴跨在斜切面上，两端收尖。
static func _clipped_corner(mold:RiftReliefMesh)->void:
	mold.plate(PackedVector2Array([Vector2(-.317,-.010),Vector2(-.160,-.005),Vector2(-.005,-.160),Vector2(-.010,-.317),Vector2(-.049,-.240),Vector2(-.057,-.182),Vector2(-.182,-.057),Vector2(-.240,-.049)]),-.004,.030,.007,0,1)
	mold.wire(PackedVector2Array([Vector2(-.266,-.024),Vector2(-.168,-.023),Vector2(-.023,-.168),Vector2(-.024,-.266)]),.015,.026,.007,2)
	mold.plate(ellipse(Vector2(-.102,-.102),.019,.019,12),.026,.012,.004,1,2)

## [param m] 圆角护套，[param tier] 金工档位。斜肩构成金属冠部，厚度与空隙分别成模。
static func _corner(m:RiftReliefMesh,tier:int)->void:
	if tier==1:
		m.plate(PackedVector2Array([Vector2(-.32,0),Vector2(-.054,.012),Vector2(.012,-.054),Vector2(0,-.32),Vector2(-.079,-.219),Vector2(-.089,-.089),Vector2(-.219,-.079)]),0,.034,.011,1,2)
		m.wire(PackedVector2Array([Vector2(-.245,-.031),Vector2(-.075,-.035),Vector2(-.035,-.075),Vector2(-.031,-.245)]),.022,.035,.007,0)
	elif tier==2:
		m.plate(PackedVector2Array([Vector2(-.372,-.004),Vector2(-.086,.014),Vector2(.014,-.086),Vector2(-.004,-.372),Vector2(-.115,-.260),Vector2(-.20,-.20),Vector2(-.260,-.115)]),0,.049,.018,0,1)
		var hub:=Vector2(-.115,-.115) # 四瓣花结环抱固定销，露出底层紫釉。
		for a:float in [0.0,PI*.5,PI,PI*1.5]: # 交叉花瓣的光脊。
			m.leaf(hub,hub+Vector2.from_angle(a+PI*.25)*.146,.037,.048,.020,1)
		m.plate(ellipse(hub,.041,.041,12),.052,.018,.007,2,2)
	else:
		m.plate(PackedVector2Array([Vector2(-.469,-.015),Vector2(-.105,-.023),Vector2(-.023,-.105),Vector2(-.015,-.469),Vector2(-.071,-.370),Vector2(-.095,-.237),Vector2(-.113,-.166),Vector2(-.166,-.113),Vector2(-.237,-.095),Vector2(-.370,-.071)]),.005,.029,.009,0,0)
		m.plate(PackedVector2Array([Vector2(-.44,-.010),Vector2(-.18,.013),Vector2(-.06,.016),Vector2(.016,-.06),Vector2(.013,-.18),Vector2(-.01,-.44),Vector2(-.067,-.33),Vector2(-.071,-.145),Vector2(-.145,-.071),Vector2(-.33,-.067)]),0,.052,.014,1,2)
		m.wire(PackedVector2Array([Vector2(-.40,-.040),Vector2(-.292,-.117),Vector2(-.175,-.128),Vector2(-.095,-.228),Vector2(-.040,-.40)]),.028,.015,.025,1)
		for s:float in [-1.0,1.0]: # 两道不接触纸面的叶肋，让投影穿过包角孔。
			var mid:=Vector2(-.102,-.102) # 锻接中心。
			m.leaf(mid,mid+Vector2(-.106+s*.057,-.106-s*.057),.035,.052,.023,2)
		m.plate(ellipse(Vector2(-.060,-.060),.039,.039,12),.052,.028,.009,0,2)

## [param parent] 叶印枢轴，[param profile] 实际档位，[param size] 徽章统一比例，[param metalwork] 是否可从工件拆离。
static func emblem(parent:Node3D,profile:RiftFinishProfile,size:float,metalwork:bool=true)->void:
	var root:Node3D=RiftPhysicalParts.hardware(parent,"BotanicalDie") if metalwork and profile.tier else parent # 棉纸为直接压痕。
	var mesh:=RiftReliefMesh.mount_shared(root,"emblem/%d"%profile.tier,materials(profile),_emblem_mold.bind(profile.tier)) # 正背叶章共用模具，比例各自设置。
	mesh.scale=Vector3(size,size,size)

## [param m] 植物章铸模，[param tier] 叶片与底托的工艺档位。
static func _emblem_mold(m:RiftReliefMesh,tier:int)->void:
	if tier==0:
		m.leaf(Vector2(-.043,-.09),Vector2(.045,.099),.052,0,.010,1)
	elif tier==1:
		m.wire(ellipse(Vector2.ZERO,.111,.111,28),.013,0,.009,1,true)
		m.leaf(Vector2(0,-.076),Vector2(-.068,.035),.030,.009,.023,2)
		m.leaf(Vector2(-.001,-.07),Vector2(.058,.076),.038,.009,.021,1)
	elif tier==2:
		for i:int in 4: # 四瓣叶结，几何本身在灰度仍可识别。
			m.leaf(Vector2.ZERO,Vector2.from_angle(i*PI*.5+PI*.25)*.15,.052,.006,.031,1)
		m.plate(ellipse(Vector2.ZERO,.034,.034,12),.013,.018,.005,0,2)
	else:
		m.wire(ellipse(Vector2.ZERO,.126,.122,36),.015,.002,.013,1,true)
		for i:int in 5: # 冠章五叶向上舒展，底部有独立束环。
			var a:float=(i-2)*.56 # 叶鞘以半扇形排列。
			m.leaf(Vector2(0,-.092),Vector2(sin(a)*.166,cos(a)*.18-.026),.026,.016,.027,2 if i%2==0 else 1)
		m.wire(PackedVector2Array([Vector2(-.069,-.085),Vector2(0,-.121),Vector2(.069,-.085)]),.028,.018,.012,1)

## [param parent] 注册的主章装配点，[param profile] 卡的珐琅与金属，[param reverse] 背面承载完整星盘，正面只安装小冠。
static func jewel_emblem(parent:Node3D,profile:RiftFinishProfile,reverse:bool)->void:
	var root:=RiftPhysicalParts.hardware(parent,"BotanicalDie") # 锻造时托座与宝石整体脱模。
	var mats:=materials(profile) # 前后使用同批金属和珐琅，主石另有四种切面色。
	for tint:Color in [Color("b6d8ea"),Color("7da4ca"),Color("aaa1ce"),Color("dfebe9")]: # 冷月光、蓝影、浅紫与珠白。
		mats.append(RiftPhysicalInk.hardware(tint,.16,.24,5))
	RiftReliefMesh.mount_shared(root,"jewel/back" if reverse else "jewel/front",mats,_jewel_mold.bind(reverse))

## [param mold] 宝石托座与切面的铸模，[param reverse] 背面使用整只星盘，正面使用小冠。
static func _jewel_mold(mold:RiftReliefMesh,reverse:bool)->void:
	if reverse:
		_dial(mold)
		_set_stone(mold,Vector2(.292,.500),.037,.119)
	else:
		mold.plate(PackedVector2Array([Vector2(-.219,0),Vector2(-.133,-.064),Vector2(0,-.104),Vector2(.133,-.064),Vector2(.219,0),Vector2(.115,.063),Vector2(0,.107),Vector2(-.115,.063)]),0,.017,.008,0,1)
		for side:float in [-1.,1.]: # 托腮两边各有一根上挑的金叶，避开星星与品类标识。
			mold.leaf(Vector2(side*.034,-.055),Vector2(side*.177,.025),.018,.018,.013,2)
		_set_stone(mold,Vector2(.048,.080),.022,.037)

## [param mold] 卡背星盘铸模。外圈六十刻、四扇开口弧和悬空指针之间透出原漆。
static func _dial(mold:RiftReliefMesh)->void:
	mold.wire(ellipse(Vector2.ZERO,.753,.753,96),.021,.001,.012,1,true)
	mold.wire(ellipse(Vector2.ZERO,.635,.635,96),.018,.003,.011,2,true)
	for tick:int in 60: # 长短分明的时分刻线安在外圈内沿。
		var dir:=Vector2.from_angle(tick*TAU/60.) # 从仪盘中心指向分度。
		var hour:bool=tick%5==0 # 每五格为较宽且较长的主刻度。
		mold.wire(PackedVector2Array([dir*(.665 if hour else .708),dir*.737]),.016 if hour else .009,.002,.006,2 if hour else 1)
	for quarter:int in 4: # 四枚分离的珐琅弧托出内圈，开口处露出底漆。
		var axis:float=quarter*PI*.5 # 四个方位共用同一齿口定位。
		var span:=PackedVector2Array() # 每扇弧内的浓蓝釉带。
		for step:int in 25: # 只占 62 度，余下净空留给方位针。
			span.append(Vector2.from_angle(axis+deg_to_rad(14.+62.*step/24.))*.557)
		mold.wire(span,.046,.002,.009,0)
		mold.wire(span,.011,.011,.006,1)
		var dir:=Vector2.from_angle(axis) # 针根焊在金环内沿。
		mold.leaf(dir*.429,dir*.618,.031,.006,.024,2)
		mold.plate(ellipse(dir*.583,.019,.019,14),.028,.013,.004,0,1)
	# 这圈贴面的细边透过主石两侧，衔接外部表盘与中央夹座。
	mold.wire(ellipse(Vector2.ZERO,.389,.389,72),.014,.003,.008,1,true)

## [param extent] 横纵半径，返回马眼形宝石两端渐尖的十二边腰棱。
static func _marquise(extent:Vector2)->PackedVector2Array:
	var girdle:=PackedVector2Array([Vector2(1,0),Vector2(.89,.36),Vector2(.57,.72),Vector2(0,1),Vector2(-.57,.72),Vector2(-.89,.36),Vector2(-1,0),Vector2(-.89,-.36),Vector2(-.57,-.72),Vector2(0,-1),Vector2(.57,-.72),Vector2(.89,-.36)]) # 对称取样保留尖端的折射棱。
	for i:int in girdle.size(): # 同一切法同时适用于大主石和正面小冠。
		girdle[i]*=extent
	return girdle

## [param mold] 合铸的宝座，[param extent] 宝石横纵半径，[param foot] 腰棱高度，[param relief] 从腰棱到玫瑰顶脊的距离。
static func _set_stone(mold:RiftReliefMesh,extent:Vector2,foot:float,relief:float)->void:
	var rim:float=extent.x*.092 # 大石包口较宽，小冠保留同一比例。
	var girdle:=_marquise(extent) # 最宽的腰棱向下嵌入金属座。
	var seat:=_marquise(extent+Vector2(rim,rim*1.30)) # 深蓝内衬由一圈斜肩压紧。
	mold.plate(seat,.001,foot-.001,rim*.40,0,1)
	mold.wire(seat,rim*.62,foot-.003,rim*.34,2,true)
	var shoulder:=PackedVector3Array() # 每道上肩错开半瓣，使冠顶呈玫瑰切工的三角面。
	for i:int in girdle.size(): # 上肩在腰棱两相邻点的中线以内。
		var bisector:Vector2=(girdle[i]+girdle[(i+1)%girdle.size()])*.30 # 各内环点共享同一半径比例。
		shoulder.append(RiftReliefMesh.xyz(bisector,foot+relief*.68))
	var crown:=Vector3(0,extent.y*.055,foot+relief) # 冠顶略偏上，转动时两侧亮面宽度不同。
	for i:int in girdle.size(): # 十二组相交棱线分别接受实景光。
		var j:int=(i+1)%girdle.size() # 环内相邻肩点与腰点。
		var a:=RiftReliefMesh.xyz(girdle[i],foot) # 腰线上本瓣左脚。
		var b:=RiftReliefMesh.xyz(girdle[j],foot) # 本瓣右脚，也是下瓣左脚。
		var colors:Vector3i=FACET_COLORS[i] # 三个面按从腰到顶的顺序取色。
		mold.tri(colors.x,a,b,shoulder[i])
		mold.tri(colors.y,b,shoulder[j],shoulder[i])
		mold.tri(colors.z,shoulder[i],shoulder[j],crown)

## [param w] 框宽，[param h] 框高，[param radius] 转角半径，返回连续圆角轨迹。
static func contour(w:float,h:float,radius:float)->PackedVector2Array:
	return RiftPhysicalMesh._ring(w,h,radius)

## [param center] 圆心，[param rx] 横半径，[param ry] 纵半径，[param steps] 周向取样。
static func ellipse(center:Vector2,rx:float,ry:float,steps:int)->PackedVector2Array:
	var pts:=PackedVector2Array() # 单圈不重复首末点。
	for i:int in steps: # 每枚销钉与印章边缘共享取样约定。
		var a:float=TAU*i/steps # 模内极角。
		pts.append(center+Vector2(cos(a)*rx,sin(a)*ry))
	return pts
