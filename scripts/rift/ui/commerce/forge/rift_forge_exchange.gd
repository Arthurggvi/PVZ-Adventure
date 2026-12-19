## 跨档热压的五金交换匣。用终态零件的真实网格安装前后封、扣座和嵌片包头，消耗旧件去废口。
extends RefCounted
class_name RiftForgeExchange

## 所属热压机的已冻结上下文。
var seq:RiftForgeSequence:
	get: return _owner.get_ref() if _owner!=null else null
	set(value): _owner=weakref(value) if value!=null else null
## 使用弱引用避免换装匣与所属序列互相延长生命周期。
var _owner:WeakRef
## 镂空载板。
var shuttle:Node3D
## 四只独立推臂及其肘节。
var fingers:Array[Node3D]=[]
## 新配件、相对于工件的安装变换、其力臂所属角。
var fittings:Array[Dictionary]=[]
## 旧配件及去废道的同形副本。
var scraps:Array[Dictionary]=[]
## 书用上下框；嵌片只用局部载板。
var book:=false
## 真正安装的位置索引；逐帧从已就位的实物读取槽中心。
var socket_index:=-1
## 镂空框半长宽及定位间隙。
var half:=Vector2.ZERO

## [param sequence] 热压动作，[param model] 真实新档样模，[param role] 封板或嵌片，[param index] 零件号。
func build(sequence:RiftForgeSequence,model:RiftPhysicalObject,role:String,index:int)->void:
	seq=sequence
	book=role=="cover"
	var main:=seq.main # 原纸芯及封板留在床上。
	var m:=seq.rig.m # 房间工装材质。
	socket_index=index
	var local_center:=main.anchor("surface" if book else "affix",maxi(index,0)) # 已坐实的闭合封板或嵌片原点。
	half=(Vector2(1.27,1.75)*main.scale.x) if book else Vector2(.244,.148)
	shuttle=m.joint(seq.temp,Vector3.ZERO)
	shuttle.name="OpenHardwareCassette"
	for sy:int in [-1,1]: # 框心镂空，镜头能看见所载新增的实物。
		m.rod(shuttle,Vector3(-half.x,sy*half.y,0),Vector3(half.x,sy*half.y,0),.023 if book else .012,m.BRASS)
	for sx:int in [-1,1]: # 左右滑杆，中间不盖住图版。
		m.rod(shuttle,Vector3(sx*half.x,-half.y,0),Vector3(sx*half.x,half.y,0),.027 if book else .014,m.STEEL)
	for i:int in 4: # 四角送料座、肘节和滑块，书用上下两个压脚夹住前后封。
		var finger:=m.joint(shuttle,Vector3.ZERO) # 送料指相对定位板径向伸出。
		finger.name="FeedArm%d"%i
		var side:=Vector2(-1 if i%2==0 else 1,-1 if i<2 else 1) # 角落的径向位置。
		var scale_factor:=1.0 if book else .47 # 书封和嵌件使用不同工装规格。
		finger.position=Vector3(side.x*half.x,side.y*half.y,0)
		finger.scale=Vector3.ONE*scale_factor
		m.bolt(finger,Vector3.ZERO,.045)
		m.rod(finger,Vector3.ZERO,Vector3(-side.x*.115,-side.y*.09,-.053),.031,m.COPPER)
		m.block(finger,Vector3(-side.x*.115,-side.y*.09,-.069),Vector3(.10,.068,.059),m.BRASS)
		if book: m.rod(finger,Vector3(0,0,-.34),Vector3(-side.x*.12,-side.y*.09,-.35),.027,m.STEEL)
		fingers.append(finger)
	var inv:=model.global_transform.affine_inverse() # 将隐藏样模的真实装配变换带回主工件局部坐标。
	for part:Node3D in model.get_finish_hardware(role,index): # 一个硬件根包括匹配的槽口、包头、凸章或真实脊扣零件。
		var pose:=inv*part.global_transform # 保留原枢轴方向，书前后封都有各自落点。
		var clone:=seq.stock.copy_part(part,seq.temp) # 真实新档网格随匣入场。
		var xy:=Vector2(pose.origin.x-local_center.x,pose.origin.y-local_center.y) # 决定从哪个方向送入。
		if xy.length_squared()<.00001: xy=Vector2.RIGHT
		fittings.append({"part":clone,"pose":pose,"direction":xy.normalized()})
	for part:Node3D in main.get_finish_hardware(role,index): # 真正有旧五金时才有废料。
		var scrap:=seq.stock.copy_part(part,seq.temp) # 在旧座和废道之间物理交接。
		scrap.hide()
		scraps.append({"source":part,"part":scrap,"pose":main.global_transform.affine_inverse()*part.global_transform})

## [param t] 真实秒数。先把旧件退到废道，然后送载板、推装新件、抽走载板。
func sample(t:float)->void:
	var main:=seq.main # 工件表面是所有落点的唯一参照。
	var axes:=main.global_basis.orthonormalized() # 前后封及嵌件都在同一局部坐标内。
	var center:=main.to_global(main.anchor("surface" if book else "affix",maxi(socket_index,0))) # 载板不沿用最初开封时的位置。
	var arrive:=smoothstep(0.,.22,t) # 送料匣横向推进。
	var press:=smoothstep(.22,.355,t) # 四角推臂入槽。
	var leave:=smoothstep(.355,.48,t) # 空匣脱离已经安装的零件。
	var offset:=(seq.rig.site.anchor("input")-center)*(1.-arrive)+axes.z*(.19-.17*press) # 五金随定位匣清楚入镜。
	shuttle.global_transform=Transform3D(axes,center+offset+axes.x*leave*(1.52 if book else .65)+axes.z*.11*leave)
	shuttle.visible=t<.48
	for i:int in fingers.size(): # 各肘节在推入时朝安装中心摆动。
		fingers[i].rotation.y=(1. if i%2==0 else -1.)*(.55-.64*press+.5*leave)
	for entry:Dictionary in fittings: # 每项沿自己的安装坐标和方向移动，后封不装在前封表面。
		var piece:Node3D=entry.part # 从成品样模带来的专用五金。
		var pose:Transform3D=main.global_transform*entry.pose # 完整的目标装配变换。
		var dir:Vector2=entry.direction # 外圈推臂向内推入。
		pose.origin+=offset-axes.z*.02*press+(axes.x*dir.x+axes.y*dir.y)*(.14 if book else .074)*(1.-press)
		piece.global_transform=pose
		piece.visible=true
	for entry:Dictionary in scraps: # 真正被替换件与新件分别进入不同通道。
		var piece:Node3D=entry.part # 废件保留原物外形。
		var u:=smoothstep(.027,.238,t) # 离开旧槽后加速滑落。
		if t>=.027: entry.source.hide()
		var pose:Transform3D=main.global_transform*entry.pose # 起点仍是原工件上的实际座。
		pose.origin=pose.origin.lerp(seq.stock.mouth,u)+(axes.z*.13)*sin(PI*u)
		piece.global_transform=pose
		piece.visible=t>=.027 and t<.238

## 终件接管临时工装中的同形五金。此后不再访问已被替换的旧节点。
func finish()->void:
	for entry:Dictionary in fittings: entry.part.hide() # 真正的成品五金在同帧接管。
	for entry:Dictionary in scraps: # 可能是同一稳定枢轴上局部重铸。
		if is_instance_valid(entry.source): entry.source.show()
	shuttle.hide()
