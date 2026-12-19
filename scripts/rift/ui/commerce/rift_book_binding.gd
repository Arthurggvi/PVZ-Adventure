## 工坊书装的独立物料：包圆书脊、缝线、书口、前后书扣与可读的实有品质刻线。
extends RefCounted
class_name RiftBookBinding

## [param spine] 脊梁固定端，[param profile] 书装工艺；包脊和扣座可以独立被换装臂夹取。
static func spine_finish(spine:Node3D,profile:RiftFinishProfile)->void:
	RiftPhysicalParts.strip(spine)
	var skin:=RiftPhysicalInk.hardware(profile.enamel.lightened(.08),.04,.82,3) # 未抛光的包脊皮料。
	var padded:=RiftPhysicalMesh.mount(spine,RiftPhysicalMesh.shared(&"book_spine",_spine_core),Vector3.ZERO,[skin]) # 从纸芯向脊背轻轻鼓起。
	padded.scale=Vector3(.132,1,.264)
	var bands:Node3D=RiftPhysicalParts.hardware(spine,"SpineFittings") if profile.tier else spine # 普通亚麻缝线不安装铸件。
	var broad:bool=profile.tier>=2 # 高档书楞有更宽的压槽。
	RiftReliefMesh.mount_shared(bands,"book/bands/%s"%broad,RiftPhysicalFrame.materials(profile),_bands_mold.bind(broad))

## 与脊带匹配的包圆书芯，皮料单独随书档覆盖。
static func _spine_core()->CylinderMesh:
	var radius:=CylinderMesh.new() # 扁椭圆的真实包脊，不是直角书盒。
	radius.radial_segments=28
	radius.rings=1
	radius.top_radius=1.
	radius.bottom_radius=1.
	radius.height=3.32
	return radius

## [param m] 装订脊带的铸模，[param broad] 是否压宽槽。
static func _bands_mold(m:RiftReliefMesh,broad:bool)->void:
	for y:float in [-1.33,-1.21,1.21,1.33]: # 上下装订缝随档位形成横向银箍与金箍。
		var count:int=28 # 脊背截面与皮料圆弧吻合。
		var half:float=.025 if broad else .011 # 深槽在史诗档加宽。
		for i:int in count: # 绕椭圆脊面生成凸筋，朝侧面翻书也清楚。
			var a:float=i*TAU/count # 当前角度。
			var b:float=(i+1)*TAU/count # 下一角度。
			var va:=Vector3(cos(a)*.135,y-half,sin(a)*.267) # 横带下缘。
			var vb:=Vector3(cos(b)*.135,y-half,sin(b)*.267) # 下一下缘。
			var ca:=Vector3(cos(a)*.144,y,sin(a)*.277) # 压肩外脊。
			var cb:=Vector3(cos(b)*.144,y,sin(b)*.277) # 相邻外脊。
			m.tri(1,va,ca,cb)
			m.tri(1,va,cb,vb)
			m.tri(2,ca,va+Vector3.UP*half*2,vb+Vector3.UP*half*2)
			m.tri(2,ca,vb+Vector3.UP*half*2,cb)

## [param gutter] 两页连入书脊的订口。丝线跨接纸帖，从打开的封板上看得见交错走针。
static func signatures(gutter:Node3D)->void:
	var mats:Array=[RiftPhysicalInk.solid(Color("826944"),0,.92),RiftPhysicalInk.solid(Color("55412b"),0,.92),RiftPhysicalInk.solid(Color("d6b67d"),0,.86)] # 衬布、胶槽及穿过纸帖的丝线。
	RiftReliefMesh.mount_shared(gutter,"book/seam",mats,_signature_mold)

## [param seam] 整副订线的压模，随所属书页抬起。
static func _signature_mold(seam:RiftReliefMesh)->void:
	seam.plate(RiftPhysicalFrame.contour(.113,3.10,.035),-.020,.019,.006,0,1)
	for y:float in [-1.31,-.889,-.461,0.,.461,.889,1.31]: # 七个书帖穿线点和针脚走向。
		var thread:=PackedVector2Array([Vector2(-.045,y+.033),Vector2(-.021,y+.015),Vector2(.025,y-.013),Vector2(.048,y-.029)]) # 每一针跨过沟底连到另侧。
		seam.wire(thread,.013,.003,.013,2)
		seam.plate(RiftPhysicalFrame.ellipse(Vector2(-.045,y+.028),.013,.016,12),-.006,.010,.004,1,0)
		seam.plate(RiftPhysicalFrame.ellipse(Vector2(.045,y-.024),.013,.016,12),-.006,.010,.004,1,0)

## [param parent] 前封类别图章的中心，[param profile] 书装工艺。环形托座留出中央书名类别的印墨空间。
static func cover_mark(parent:Node3D,profile:RiftFinishProfile)->void:
	var root:Node3D=RiftPhysicalParts.hardware(parent,"StampFerrule") if profile.tier else parent # 升档时可以从真实盖板上对应换件。
	var metal:bool=profile.tier>0 # 只有金工版带外圈护口与四枚销钉。
	RiftReliefMesh.mount_shared(root,"book/mark/%s"%metal,RiftPhysicalFrame.materials(profile),_mark_mold.bind(metal))

## [param ferrule] 封皮徽记围边，[param metal] 是否安装实体包口。
static func _mark_mold(ferrule:RiftReliefMesh,metal:bool)->void:
	ferrule.wire(RiftPhysicalFrame.ellipse(Vector2.ZERO,.411,.411,56),.029,0,.013,1,true)
	if metal:
		ferrule.wire(RiftPhysicalFrame.ellipse(Vector2.ZERO,.449,.449,56),.014,.001,.009,2,true)
		for i:int in 4: # 销纹钉在斜肩上，内部图章不被机械结构遮住。
			var pin:=Vector2.from_angle(PI*.25+i*PI*.5)*.449 # 与外圈四个对角的实际位置对应。
			ferrule.plate(RiftPhysicalFrame.ellipse(pin,.022,.022,12),.002,.017,.005,1,2)

## [param parent] 与书帖同动的书口附件，[param profile] 实际书档；底色始终保留暖纸感。
static func fore_edge(parent:Node3D,profile:RiftFinishProfile)->void:
	RiftPhysicalParts.strip(parent)
	var mats:Array=[RiftPhysicalInk.solid(Color("aa936b"),0,.88),RiftPhysicalInk.solid(Color("e5cea2"),0,.85),RiftPhysicalInk.solid(profile.trim,profile.metal*.69,.45)] # 纸面、纤维与局部书口彩绘。
	var grade:int=profile.tier if profile.tier>=2 else 0 # 前两档书口纸线相同，后两档各有不同的裁口彩绘。
	RiftReliefMesh.mount_shared(parent,"book/fore_edge/%d"%grade,mats,_edge_mold.bind(grade))

## [param shape] 三侧的书帖线合模，[param grade] 决定哪些纸线槽填入箔色。
static func _edge_mold(shape:RiftReliefMesh,grade:int)->void:
	for i:int in 27: # 三侧书口露出不同纸层。
		var z:float=-.137+i*.01054 # 两页之间微小的厚度变化。
		var shine:int=2 if grade>=2 and (i in [3,4,22,23] or (grade==3 and i%9==0)) else (0 if i%3==0 else 1) # 窄彩绘或局部鎏金。
		var a:=Vector3(1.129,-1.54,z) # 书口下端。
		var b:=Vector3(1.129,1.54,z) # 上端。
		shape.tri(shine,a,b,b+Vector3.BACK*.0034)
		shape.tri(shine,a,b+Vector3.BACK*.0034,a+Vector3.BACK*.0034)
		for side:float in [-1.,1.]: # 上下切口纸线伸至订线，边角留收口。
			var x:=Vector3(-1.052,1.602*side,z) # 靠近装订端。
			var y:=Vector3(1.057,1.602*side,z) # 靠近读者端。
			if side>0:
				shape.tri(shine,x,x+Vector3.BACK*.003,y+Vector3.BACK*.003)
				shape.tri(shine,x,y+Vector3.BACK*.003,y)
			else:
				shape.tri(shine,x,y,y+Vector3.BACK*.003)
				shape.tri(shine,x,y+Vector3.BACK*.003,x+Vector3.BACK*.003)

## [param pivot] 右侧书扣闩轴，[param profile] 书的独立稀有度。扣带跨在前板上，转动时先抬离封皮。
static func clasp(pivot:Node3D,profile:RiftFinishProfile)->void:
	RiftPhysicalParts.strip(pivot)
	var metalwork:Node3D=RiftPhysicalParts.hardware(pivot,"HookAndTang") if profile.tier else pivot # 高档换件需要有独立目标。
	RiftReliefMesh.mount_shared(metalwork,"book/clasp/%d"%profile.tier,RiftPhysicalFrame.materials(profile),_clasp_mold.bind(profile.tier))
	RiftPhysicalMesh.block(metalwork,Vector3(.014,0,-.094),Vector3(.035,.117,.210),RiftPhysicalInk.solid(profile.trim,profile.metal,.47))

## [param m] 闩舌与端鼓压模，[param tier] 从皮带到有铸花的金工闩。
static func _clasp_mold(m:RiftReliefMesh,tier:int)->void:
	var s:float=1.+tier*.13 # 有层次的锁舌随档位增厚。
	m.plate(PackedVector2Array([Vector2(.018,-.070),Vector2(-.173*s,-.068),Vector2(-.222*s,-.032),Vector2(-.222*s,.032),Vector2(-.173*s,.068),Vector2(.018,.070)]),-.012,.039,.008,0,1)
	m.plate(RiftPhysicalFrame.ellipse(Vector2(-.164*s,0),.025,.025,14),.025,.015,.005,1,2)
	if tier:
		m.wire(PackedVector2Array([Vector2(-.193*s,-.043),Vector2(-.131*s,-.043),Vector2(-.084,-.018),Vector2(.002,-.018)]),.014,.028,.009,1)
	if tier>=2: m.leaf(Vector2(-.03,0),Vector2(-.163*s,.047),.019,.030,.011,2)
	if tier==3:
		m.wire(RiftPhysicalFrame.ellipse(Vector2(-.199*s,0),.056,.088,24),.023,.029,.016,2,true)

## [param base] 后封锚座，[param keeper] 前封钩眼，[param profile] 当前装订档位。后脚绕过纸口，在真实锁轴处收头。
static func keeper_set(base:Node3D,keeper:Node3D,profile:RiftFinishProfile)->void:
	RiftPhysicalParts.strip(base)
	RiftPhysicalParts.strip(keeper)
	var back:Node3D=RiftPhysicalParts.hardware(base,"BackHaspSeat") if profile.tier else base # 后封附件不会跟前封一起转动。
	var eye:Node3D=RiftPhysicalParts.hardware(keeper,"KeeperEye") if profile.tier else keeper # 受扣端随前板转动。
	var mats:=RiftPhysicalFrame.materials(profile) # 传说用明金销，普通是盲压皮带与暗铜钉。
	RiftPhysicalMesh.block(back,Vector3(.048,0,-.005),Vector3(.035,.108,.522),mats[1 if profile.tier else 0])
	RiftPhysicalMesh.block(back,Vector3(-.073,0,-.256),Vector3(.264,.126,.031),mats[0])
	var pin:=CylinderMesh.new() # 能看见闩舌绕着固定销转动。
	pin.top_radius=.038
	pin.bottom_radius=.038
	pin.height=.179
	pin.radial_segments=14
	RiftPhysicalMesh.mount(back,pin,Vector3(.014,0,.287),[mats[1]])
	RiftReliefMesh.mount_shared(eye,"book/keeper",mats,_keeper_mold)

## [param hub] 固定在真实板面并随前封转动的钩眼铸模。
static func _keeper_mold(hub:RiftReliefMesh)->void:
	hub.plate(RiftPhysicalFrame.ellipse(Vector2.ZERO,.063,.088,20),0,.025,.010,0,1)
	hub.wire(RiftPhysicalFrame.ellipse(Vector2.ZERO,.036,.048,16),.013,.022,.014,1,true)

## [param pivot] 书脊前面固定槽，[param facts] 品质与总级数；浅刻未达到的格、深压已达的格。
static func quality(pivot:Node3D,facts:Dictionary)->void:
	RiftPhysicalParts.strip(pivot)
	var count:int=int(facts.get("quality_count",0)) # 目录允许的真实总级数。
	var level:int=int(facts.get("quality",-1)) # 零基品质，一级含一条深刻线。
	if count<=0: return
	var mats:Array=[RiftPhysicalInk.solid(Color("615948"),.07,.69),RiftPhysicalInk.solid(Color("d6bc82"),.48,.43)] # 浅刻与深刻分别着色。
	RiftReliefMesh.mount_shared(pivot,"book/ticks/%d/%d"%[count,level],mats,_quality_mold.bind(count,level))

## [param mold] 品质刻痕，[param count] 总级数，[param level] 已达到的零基品质。
static func _quality_mold(mold:RiftReliefMesh,count:int,level:int)->void:
	for i:int in count: # 等长的书脊刻痕可对照进度。
		var y:float=(i-(count-1)*.5)*.087 # 以脊梁中段为中心。
		mold.wire(PackedVector2Array([Vector2(-.043,y-.015),Vector2(.043,y+.015)]),.019,.001,.007,1 if i<=level else 0)
