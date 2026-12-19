## 可退出的弹药夹、词条嵌片和弹簧锁。独立包套受嵌件本身档位支配。
extends RefCounted
class_name RiftPhysicalInserts

## [param node] 顶部徽章承座，[param profile] 卡坯档位。棉纸为薄压印，高档为有抛光肩的搪釉铭章。
static func badge(node:Node3D,profile:RiftFinishProfile)->void:
	var raised:bool=profile.tier>0 # 纸印与搪釉共用各自的实体徽章尺寸。
	RiftReliefMesh.mount_shared(node,"badge/%s"%raised,RiftPhysicalFrame.materials(profile),_badge_mold.bind(raised))

## [param mold] 徽章压模，[param raised] 是否为凸起的金属肩。
static func _badge_mold(mold:RiftReliefMesh,raised:bool)->void:
	var border:=PackedVector2Array([Vector2(-.291,-.065),Vector2(-.245,-.114),Vector2(.245,-.114),Vector2(.291,-.065),Vector2(.291,.065),Vector2(.245,.114),Vector2(-.245,.114),Vector2(-.291,.065)]) # 四角削肩与手持轨道呼应。
	mold.plate(border,0.,.025 if raised else .009,.012,1 if raised else 0,2 if raised else 0)
	mold.plate(RiftPhysicalFrame.contour(.515,.168,.026),.020 if raised else .006,.009,.004,0,0)

## [param node] 框下的实际铭牌位置，[param profile] 卡坯档位；哑光基底保证灯下一直读得清名字。
static func nameplate(node:Node3D,profile:RiftFinishProfile)->void:
	var mats:=RiftPhysicalFrame.materials(profile) # 以低反射色漆替代通常会遮掉字形的亮釉。
	mats[0]=RiftPhysicalInk.hardware(profile.enamel.darkened(.55),.035,.84,3)
	var metal:bool=profile.tier>0 # 纸印和实体铭牌共用字面净空。
	RiftReliefMesh.mount_shared(node,"nameplate/%s"%metal,mats,_nameplate_mold.bind(metal))

## [param mold] 铭牌铸模，[param metal] 是否有实体铆钉。
static func _nameplate_mold(mold:RiftReliefMesh,metal:bool)->void:
	var plate:=PackedVector2Array([Vector2(-.975,-.049),Vector2(-.901,-.125),Vector2(.901,-.125),Vector2(.975,-.049),Vector2(.975,.049),Vector2(.901,.125),Vector2(-.901,.125),Vector2(-.975,.049)]) # 铭牌削角避开功能卡扣。
	mold.plate(plate,0.,.028 if metal else .010,.015,0,1 if metal else 0)
	mold.plate(RiftPhysicalFrame.contour(1.79,.173,.035),.024 if metal else .007,.009,.004,0,0)
	if metal:
		for side:float in [-1.,1.]: # 两枚铆钉实际压住铭牌外肩。
			var pin:=Vector2(side*.904,0.) # 与标题字形保持空隙。
			mold.plate(RiftPhysicalFrame.ellipse(pin,.030,.031,16),.022,.012,.005,1,2)
			mold.wire(PackedVector2Array([pin+Vector2(-.012,.008),pin+Vector2(.012,-.008)]),.006,.034,.002,0)

## [param node] 定位座，[param ammo] 是否弹仓，[param host] 宿主材质；退件后露出低于卡簧的哑光槽和导轨。
static func well(node:Node3D,ammo:bool,host:RiftFinishProfile)->void:
	var bed_color:=host.enamel.darkened(.44).lerp(Color("252d29"),.56) # 易读的实体凹槽比外框更暗。
	var rail:=host.polish.darkened(.26) if host.tier else Color("8b805a") # 普通档仅有压色导轨。
	var mats:Array=[RiftPhysicalInk.solid(bed_color,.01,.84),RiftPhysicalInk.hardware(rail,.34 if host.tier else .02,.58),RiftPhysicalInk.solid(Color("141c19"),.01,.91)] # 槽形一致，颜色由宿主决定。
	RiftReliefMesh.mount_shared(node,"well/%s"%ammo,mats,_well_mold.bind(ammo))

## [param mold] 低于夹轨的真实凹槽，[param ammo] 弹仓与词条座分别使用不同长宽。
static func _well_mold(mold:RiftReliefMesh,ammo:bool)->void:
	var w:float=.153 if ammo else .184 # 半幅插槽，不挤邻槽。
	var h:float=.113 if ammo else .101 # 弹套和词条有不同外形。
	mold.plate(RiftPhysicalFrame.contour(w*2,h*2,.030),-.012,.020,.011,0,1)
	mold.plate(RiftPhysicalFrame.contour(w*1.67,h*1.43,.021),.006,.003,.001,2,2)
	for side:float in [-1.,1.]: # 两条压轨与卡扣之间留有抽出零件的开口。
		var y:float=h*side*.91 # 抓取边的金属坡面。
		mold.wire(PackedVector2Array([Vector2(-w+.038,y),Vector2(-w+.019,y*.67),Vector2(w-.019,y*.67),Vector2(w-.038,y)]),.017,.009,.014,1)
		var notch:float=w*.47*side # 空槽时能看见底部的定位压痕。
		mold.wire(PackedVector2Array([Vector2(notch,-h*.31),Vector2(notch,h*.31)]),.010,.010,.002,0)

## [param node] 真正的锁脚，[param side] 左右铰接侧；本地中心就是固定端，不绕嵌片中心旋转。
static func latch(node:Node3D,side:int)->void:
	var mats:Array=[RiftPhysicalInk.solid(Color("584b38"),.58,.43),RiftPhysicalInk.solid(Color("94866b"),.57,.44)] # 铆脚与弹簧片均为有体积的金属件。
	RiftReliefMesh.mount_shared(node,"latch/%d"%side,mats,_latch_mold.bind(side))

## [param m] 铆脚及弹簧片，[param side] 左右锁脚各有镜像的同向面绕序。
static func _latch_mold(m:RiftReliefMesh,side:int)->void:
	var sign_x:float=1.0 if side==0 else -1.0 # 夹头端朝腔内。
	m.plate(RiftPhysicalFrame.ellipse(Vector2.ZERO,.019,.029,12),-.009,.026,.006,0,1)
	m.wire(PackedVector2Array([Vector2.ZERO,Vector2(.018*sign_x,.018),Vector2(.038*sign_x,.018)]),.027,.012,.008,1)

## [param node] 可取出的真实嵌片，[param facts] 该词条的品质、类别与独立印版。
static func affix(node:Node3D,facts:Dictionary)->void:
	var profile:=RiftFinishProfile.resolve(facts) # 宿主框不参与嵌片制材。
	var mats:=RiftPhysicalFrame.materials(profile) # 自身刻槽、包角与珐琅。
	RiftReliefMesh.mount_shared(node,"affix/base",mats,_affix_base)
	var print:=RiftPhysicalMesh.shared(&"affix_print",_quad.bind(Vector2(.307,.149))) # 可被新工艺逐段覆盖的压印面。
	RiftPhysicalMesh.mount(node,print,Vector3(0,0,.031),[RiftPhysicalInk.print_mat("affix",facts)]).name="EnamelInlay"
	var hw:=RiftPhysicalParts.hardware(node,"Ferrules") if profile.tier else node # 换装臂可从夹具送来实体包头。
	RiftReliefMesh.mount_shared(hw,"affix/rail/%d"%profile.tier,mats,_affix_rail.bind(profile.tier))

## [param base] 压制后落入床托的嵌片底盘。
static func _affix_base(base:RiftReliefMesh)->void:
	base.plate(RiftPhysicalFrame.contour(.318,.160,.026),-.006,.034,.010,0,1)

## [param rail] 承托珐琅面的边套，[param tier] 独立嵌件的工艺档位。
static func _affix_rail(rail:RiftReliefMesh,tier:int)->void:
	rail.wire(RiftPhysicalFrame.contour(.312,.158,.022),.011,.032,.004,1,true)
	if tier>0:
		for side:float in [-1.,1.]: # 双侧铸件留出中间的真实转印纹样。
			rail.plate(PackedVector2Array([Vector2(side*.155,-.063),Vector2(side*.111,-.076),Vector2(side*.134,.014),Vector2(side*.106,.073),Vector2(side*.155,.062)]),.027,.021,.004,1,2)
			if tier>=2: rail.leaf(Vector2(side*.15,-.029),Vector2(side*.082,.060),.013,.049,.009,2)
			if tier==3: rail.wire(RiftPhysicalFrame.ellipse(Vector2(side*.11,0),.027,.036,12),.008,.047,.008,2,true)

## [param node] 插片本体，[param facts] 来自真实弹药的图、身份与独立档位。
static func ammo(node:Node3D,facts:Dictionary)->void:
	var profile:=RiftFinishProfile.resolve(facts) # 弹夹工艺从弹药记录取。
	var shape:int=mini(2,profile.tier) # 两档最高级用同样的抱持面，呈色各自决定。
	RiftReliefMesh.mount_shared(node,"ammo/case/%d"%shape,RiftPhysicalFrame.materials(profile),_ammo_mold.bind(shape))
	var icon:Texture2D=facts.get("art") # 即使原画丢失仍有真实弹夹形状。
	if icon:
		var plate:=RiftPhysicalMesh.shared(&"ammo_print",_quad.bind(Vector2(.14,.117))) # 弹药目录原画居中压印在独立边套上。
		var ink:=StandardMaterial3D.new() # 此份材质承载专属图像，不能污染同色金属。
		ink.albedo_texture=icon
		ink.roughness=.74
		ink.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		ink.alpha_scissor_threshold=.24
		RiftPhysicalMesh.mount(node,plate,Vector3(0,.007,.057),[ink])
	var hallmark:=Node3D.new() # 每颗弹套都带自己的植物工艺小章。
	hallmark.position=Vector3(.075,-.051,.064)
	node.add_child(hallmark)
	RiftPhysicalFrame.emblem(hallmark,profile,.22,false)

## [param case] 弹匣外壳，[param shape] 最高为 2，代表增加两侧夹翼。
static func _ammo_mold(case:RiftReliefMesh,shape:int)->void:
	var shoulders:=PackedVector2Array([Vector2(-.118,-.084),Vector2(.118,-.084),Vector2(.137,-.051),Vector2(.128,.043),Vector2(.087,.089),Vector2(-.087,.089),Vector2(-.128,.043),Vector2(-.137,-.051)]) # 斜肩让它与长方词条区分。
	case.plate(shoulders,-.005,.055,.012,0,1)
	case.wire(shoulders,.012,.047,.012,1,true)
	if shape>=1: case.wire(PackedVector2Array([Vector2(-.12,-.052),Vector2(.12,-.052)]),.016,.054,.007,2)
	if shape>=2:
		for s:float in [-1.,1.]: # 侧翼在高档形成抱持面。
			case.leaf(Vector2(s*.116,-.042),Vector2(s*.089,.062),.021,.052,.018,2)

## [param size] 独立嵌片的可印刷尺寸，印色和锻造扫面由挂载实例决定。
static func _quad(size:Vector2)->QuadMesh:
	var plate:=QuadMesh.new() # 只有尺寸数据，允许在任意展示工位共用。
	plate.size=size
	return plate

## [param node] 独立冲印位；星尖、凹座与中央鼓起是同一枚冲印，不属于卡的稀有度。
static func star(node:Node3D)->void:
	var mats:Array=[RiftPhysicalInk.solid(Color("635137"),.20,.70),RiftPhysicalInk.hardware(Color("d3a259"),.49,.42),RiftPhysicalInk.hardware(Color("f0cd87"),.56,.32)] # 压凹底座、暗金坡面和亮金坡面。
	RiftReliefMesh.mount_shared(node,"star",mats,_star_mold)

## [param m] 所有星级共用的单枚冲印模。
static func _star_mold(m:RiftReliefMesh)->void:
	var points:=PackedVector2Array() # 交替形成五个实际尖角。
	for i:int in 10: # 雕模按逆时针展开，首角朝顶边。
		points.append(Vector2.from_angle(PI*.5+i*TAU/10.)*(.077 if i%2==0 else .038))
	m.plate(points,0,.008,.003,0,0)
	for i:int in 10: # 实体星面具有随光位变化的五条交替坡面。
		m.tri(1 if i%2==0 else 2,Vector3(0,0,.029),RiftReliefMesh.xyz(points[i]*.81,.008),RiftReliefMesh.xyz(points[(i+1)%10]*.81,.008))
