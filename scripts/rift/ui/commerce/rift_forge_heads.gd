## 可换工头上的局部原点是接触点；Y 轴离开承压面，X 轴横过工件。
extends RefCounted
class_name RiftForgeHeads

## 各工头共用本房材质。
var m:=RiftForgeMetal.new()
## 机头滑车接头。
var root:Node3D
## 有名字的实际活动构件。
var joints:Dictionary={}
## 每一关节的空载变换。
var rests:Dictionary={}
## 车削、厚铸和钢丝工具库。
const Cast=preload("res://scripts/rift/ui/commerce/forge/rift_forge_cast.gd")
## 本机头和滑块的独立铜面，只在建造时分配。
var _glint: Array[ShaderMaterial] = []

## [param parent] 机床世界根，[param kind] 固定工位号，建立工具的承力和传动结构。
func build(parent:Node3D,kind:int)->void:
	root=m.joint(parent,Vector3.ZERO)
	root.name=["SpringStamp","LaminatingMill","TransferGrip","LiftingTongs","FoilPress","ProofPress"][kind]
	# 万向轴与后侧机架共用同一组装面，工具口各自开放。
	Cast.lathe(m,root,"SpindleCoupler",Vector3(0,.49,-.06),PackedVector2Array([Vector2(.0,0),Vector2(.106,0),Vector2(.133,.025),Vector2(.133,.061),Vector2(.085,.080),Vector2(.085,.14),Vector2(.0,.14)]),m.STEEL)
	match kind:
		0: _stamp()
		1: _mill()
		2,3: _gripper(kind==3)
		4: preload("res://scripts/rift/ui/commerce/forge/rift_forge_rotary_heads.gd").foil(self)
		5: preload("res://scripts/rift/ui/commerce/forge/rift_forge_rotary_heads.gd").printer(self)

	for key:String in joints: rests[key]=joints[key].transform # 包含自由钢丝和压滚辊。

## [param carriage] 本机头独占的铸件根。每组材质只分一份，点亮时只改已有的参数。
func prepare_glint(carriage: Node3D) -> void:
	var copies: Dictionary = {} # 同种铜面在一把工具内依旧共享。
	for piece: Node in carriage.find_children("*", "MeshInstance3D", true, false): # 不包括导轨及相邻机头。
		var mesh := piece as MeshInstance3D # 包括铜轴、夹口和实际支架。
		var source := mesh.material_override as ShaderMaterial # 原铸件曲面和砂纹保持一致。
		if source == null: continue
		if not copies.has(source):
			var finish := source.duplicate() as ShaderMaterial # 悬停时不会创建替代网格或使用遮盖面。
			copies[source] = finish
			_glint.append(finish)
		mesh.material_override = copies[source]

## [param level] 0 到 1 的实体暖光。
func show_glint(level: float) -> void:
	for surface: ShaderMaterial in _glint: surface.set_shader_parameter("selection_glint", level) # 仅本组金属响应指针。

## [param amount] 最后一小段退让比例。关节逐个回到原铸造姿态。
func soften_joints(amount: float) -> void:
	for key: String in rests: # 偏心轴、钳尖与滚轮尾段同步落稳。
		var part: Node3D = joints[key] # 工序已采样的实际零件。
		if not part.transform.is_equal_approx(rests[key]): part.transform = part.transform.interpolate_with(rests[key], amount)

## [param id] 唯一关节名，[param parent] 所属部件，[param at] 枢轴位置。返回可改变转角的枢轴。
func pivot(id:String,parent:Node3D,at:Vector3)->Node3D:
	var joint:=m.joint(parent,at) # 每个运动轴只旋转其下游构件。
	joint.name=id
	joints[id]=joint
	return joint

## [param id] 铸造侧颊名，[param parent] 机头，[param at] 轴心，[param points] 轮廓，[param depth] 厚度，[param color] 材料。
func cheek(id:String,parent:Node3D,at:Vector3,points:PackedVector2Array,depth:float,color:Color)->Node3D:
	return Cast.casting(m,parent,id,at,points,depth,color)

## [param parent] 转轴，[param title] 辊面名，[param width] 实长，[param radius] 工作半径，[param shade] 辊面材质。转轴指向 X。
func roller(parent:Node3D,title:String,width:float,radius:float,shade:Color)->void:
	var half:=width*.5 # 肩部轴颈伸至独立侧座。
	var profile:=PackedVector2Array([Vector2(0,-half-.070),Vector2(radius*.38,-half-.070),Vector2(radius*.40,-half-.025),Vector2(radius*.81,-half-.024),Vector2(radius,-half),Vector2(radius,half),Vector2(radius*.81,half+.024),Vector2(radius*.39,half+.024),Vector2(radius*.39,half+.070),Vector2(0,half+.070)]) # 受力外圆和两端退刀槽。
	Cast.lathe(m,parent,title,Vector3.ZERO,profile,shade).rotation.z=PI*.5
	for side:int in [-1,1]: # 两侧转速见证刻度与抛光端圈。
		m.rod(parent,Vector3(side*(half-.029),0,0),Vector3(side*(half-.006),0,0),radius*1.009,m.GOLD)
		m.rod(parent,Vector3(side*(half-.12),radius*.92,.004),Vector3(side*(half-.02),radius*.92,radius*.27),.008,m.IRON,8)

## 蓄能弹簧、轴套、肩部和偏心回扣把手围绕真实的五角模面。
func _stamp()->void:
	var wall:=PackedVector2Array([Vector2(-.29,.02),Vector2(-.32,.13),Vector2(-.30,.43),Vector2(-.23,.52),Vector2(.12,.54),Vector2(.18,.49),Vector2(.15,.41),Vector2(-.14,.40),Vector2(-.17,.31),Vector2(-.17,.08),Vector2(-.20,.02)]) # 后颊留出露簧窗口。
	cheek("CastCFrame",root,Vector3(0,0,-.125),wall,.108,m.IRON)
	var ram:=pivot("Ram",root,Vector3.ZERO) # 冲杆相对夹床短程运动。
	Cast.lathe(m,ram,"RamSpindle",Vector3.ZERO,PackedVector2Array([Vector2(0,.016),Vector2(.061,.016),Vector2(.065,.050),Vector2(.112,.068),Vector2(.122,.10),Vector2(.104,.125),Vector2(.066,.14),Vector2(.066,.45),Vector2(0,.45)]),m.BRASS)
	Cast.star(m,ram,Vector3(0,.012,0),.080,m.GOLD).rotation.x=PI*.5
	joints.Spring=Cast.spring(m,root)
	Cast.lathe(m,root,"UpperGuide",Vector3(0,.40,0),PackedVector2Array([Vector2(0,0),Vector2(.136,0),Vector2(.146,.035),Vector2(.113,.078),Vector2(0,.078)]),m.COPPER)
	var lever:=pivot("Lever",root,Vector3(-.068,.461,.084)) # 手柄越中心后释放弹簧。
	m.rod(lever,Vector3.ZERO,Vector3(-.40,.14,0),.039,m.BRASS)
	var grip:=Cast.lathe(m,lever,"TurnedGrip",Vector3(-.40,.14,0),PackedVector2Array([Vector2(.045,0),Vector2(.063,.018),Vector2(.078,.05),Vector2(.070,.195),Vector2(.08,.23),Vector2(.057,.253),Vector2(0,.26)]),m.WOOD) # 腰收车木手柄。
	grip.rotation.z=1.23
	m.bolt(lever,Vector3(0,0,.04),.069)
	for s:int in [-1,1]: m.rod(root,Vector3(s*.132,.055,-.090),Vector3(s*.132,.27,-.090),.020,m.STEEL) # 两枚定位销不承担冲击面。

## 弧形轴承颊露出上下辊缝，后置剥片刀与小封边轮各自有真实轴心。
func _mill()->void:
	var cheek_points:=PackedVector2Array([Vector2(-.16,-.13),Vector2(-.21,.04),Vector2(-.17,.30),Vector2(-.10,.41),Vector2(.07,.43),Vector2(.17,.34),Vector2(.19,.13),Vector2(.15,-.08),Vector2(.07,-.13)]) # 轴承铸座。
	for s:int in [-1,1]: # 左右两侧的铸铁轴承壳。
		var side:=cheek("BearingCheek",root,Vector3(s*.48,.04,0),cheek_points,.090,m.IRON) # 颊板位于 YZ 平面。
		side.rotation.y=PI*.5
		m.rod(root,Vector3(s*.48,.15,0),Vector3(s*.55,.15,0),.129,m.BRASS)
	for j:int in 2: # 两辊的公切位置恰在局部原点。
		var axis:=pivot("Roll%d"%j,root,Vector3(0,(1.0 if j==0 else -1.0)*.126,0)) # 辊面之间保留卡纸的厚度。
		roller(axis,"FlutedRoll",.86,.118,m.COPPER if j==0 else m.STEEL)
		for k:int in 7: # 细斜筋给进料速度提供清晰视觉参照。
			var a:=TAU*k/7.0 # 从旋转坐标取得可见辊面。
			m.rod(axis,Vector3(-.37,cos(a)*.117,sin(a)*.117),Vector3(.37,cos(a+.10)*.117,sin(a+.10)*.117),.009,m.BRASS,8)
	m.rod(root,Vector3(-.43,.26,-.14),Vector3(.43,.26,-.14),.058,m.BRASS)
	m.rod(root,Vector3(0,.28,-.15),Vector3(0,.53,-.06),.08,m.IRON)
	var seal:=pivot("Sealer",root,Vector3(0,-.07,.26)) # 独立窄轮沿主卡星带侧滚。
	roller(seal,"EdgeWheel",.13,.063,m.GOLD)

## [param lifting] 抽取头使用低倾角铣尖和长力臂；移印夹以并列薄爪夹住两角。
func _gripper(lifting:bool)->void:
	var bridge:=PackedVector2Array([Vector2(-.225,.30),Vector2(-.20,.46),Vector2(-.105,.51),Vector2(.12,.51),Vector2(.22,.44),Vector2(.22,.31),Vector2(.13,.28),Vector2(.08,.37),Vector2(-.08,.37),Vector2(-.14,.27)]) # 铸弓把两组传力孔连到滑车。
	cheek("ForgedBridge",root,Vector3(0,0,-.045),bridge,.12,m.IRON)
	for s:int in [-1,1]: # 虎钳一侧固定，另一侧略迟夹紧。
		var arm:=pivot("Jaw%d"%(0 if s<0 else 1),root,Vector3(s*.15,.318,s*.015)) # 铆销是唯一转轴。
		var edge:=PackedVector2Array([Vector2(-.036,.14),Vector2(.038,.12),Vector2(.051,-.05),Vector2(.032,-.19),Vector2(-.062,-.30),Vector2(-.116,-.317),Vector2(-.114,-.285),Vector2(-.028,-.16),Vector2(-.041,-.02)]) # 末端薄楔可以伸入镶片边缘。
		if s<0:
			for j:int in edge.size(): edge[j].x=-edge[j].x # 镜像铸造对置钳尖。
		var tine:=cheek("Wedge" if lifting else "TransferFinger",arm,Vector3.ZERO,edge,.064 if lifting else .040,m.STEEL if lifting else m.BRASS) # 两个接触爪。
		if lifting: tine.rotation.x=.24
		m.rod(arm,Vector3(0,.066,0),Vector3(s*.045,.228,-.015),.037,m.WOOD if lifting else m.COPPER)
		m.bolt(arm,Vector3(0,0,.060),.064)
		m.rod(arm,Vector3(-s*.113,-.299,.014),Vector3(-s*.11,-.303,.079 if lifting else .039),.016,m.GOLD,10)
