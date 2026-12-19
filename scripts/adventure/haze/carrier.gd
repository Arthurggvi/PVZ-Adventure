## 一辆半履带车占一个共享投影格。车体悬挂、射手骨架和车灯都使用同一变换。
extends "res://scripts/adventure/haze/rig.gd"

## 两名机枪手与押车步兵使用本关步兵的骨架。
const Rider := preload("res://scripts/adventure/haze/rig.gd")
## 装甲钢板、行走机构、工具和载具附件共用一张网。
const HULL := preload("res://assets/adventure/haze/halftrack.glb")
## 以腰线为滚转轴，失去履带支撑后翻向镜头。
var deck := Node3D.new()
## 炮座前、中、后位置。座位和枪口在同一空间。
var riders: Array[Rider] = []
## 两挺机枪交替后坐。
var bolts := Vector2.ZERO
## 计入履带卷入的伤亡，积血逐渐被泥水带走。
var stain := .0
## 左右灯的亮度同时受翻车和警笛控制。
var lamps := 1.
## 被摧毁后的秒数，负值表示仍在行驶。
var roll := -1.
## 车轮越过残骸或弹坑的冲程。
var jolt := .0

## [param role] 为车组编号，[param variant] 给出悬挂初相，[param grain] 和 [param meshes] 沿用本关材质和网格缓存。
func equip(role: int,variant: float,grain: Texture2D,meshes: Dictionary) -> void:
	duty = role
	style = variant
	bones.resize(Joint.COUNT)
	bones.fill(Transform3D.IDENTITY)
	skin.shader = preload("res://scripts/adventure/haze/armor.gdshader")
	skin.set_shader_parameter(&"grain",grain)
	skin.set_shader_parameter(&"plate",preload("res://assets/adventure/haze/metal_plate_02_diff_1k.jpg"))
	_dress([HULL],meshes)
	var shell := get_child(0) as MeshInstance3D # 以车底为工作原点。
	add_child(deck)
	shell.reparent(deck,false)
	for i: int in 3: # 前后两挺机枪，中间是向前观望的步兵。
		var man := Rider.new() # 同一图格中相互遮挡，腿部在车厢内部。
		deck.add_child(man)
		man.equip(5 if i==2 else 2,fposmod(style+i*.457,1.),grain,meshes)
		man.position = [Vector3(-.203,.86,.03),Vector3(1.65,.989,.325),Vector3(.665,.644,-.281)][i]
		man.scale = Vector3.ONE*(.914 if i<2 else .87)
		man.rotation.y = [.031,.238,-.09][i]
		riders.append(man)

## [param seat] 号枪手的实际枪口，另一挺枪保持原有后坐。
func port(seat: int) -> Vector3:
	var rider := riders[seat] # 车身倾角和乘员朝向都影响枪焰。
	return deck.transform*rider.transform*rider.bones[Joint.GUN]*Vector3(-1.22,.135,.0)

## [param local] 是固定于车身的挂点，用于车灯、排烟和碾压。
func socket(local: Vector3) -> Vector3:
	return deck.transform*local

## [param step] 内前进 [param meters] 米，履带在停车和冻结时停止。
func advance(step: float,meters: float) -> void:
	travelled += meters
	stride = lerpf(stride,clampf(absf(meters)*24.,0.,1.),minf(1.,step*9.))
	bolts = (bolts-Vector2.ONE*step*7.8).max(Vector2.ZERO)
	jolt = maxf(.0,jolt-step*2.64)
	stain = maxf(.0,stain-step*.063)

## 过坑时车头先抬起，后轴再压回泥里。铃响后乘员伏回车内。
func pose() -> void:
	var track := travelled*7.33+style*8.73 # 车辆运动驱动车身振动，停车后只剩怠速。
	var jump := sin(PI*jolt) # 越障时单独的冲程。
	var bounce := (.024*sin(track)+.017*sin(track*2.17))*stride+.004*sin(time*43.)+.097*jump # 悬架起伏。
	var nose := (.021*cos(track*.536)+.014*sin(track*1.98))*stride+.09*sin(TAU*jolt)-.016*bolts.x # 前后轴差。
	var turn := -.029+.013*sin(track*.67)*stride # 左右悬架差。
	var yaw := .218+.019*cos(track*.3) # 露出车头与内侧轮。
	if roll>=.0:
		var u := clampf(roll/.87,.0,1.) # 翻转由瞬时冲击开始，落地后侧滑。
		var settle := maxf(.0,roll-.87) # 翻滚后摆动逐渐停止。
		turn += 2.99*(1.-pow(1.-u,1.43))+.271*sin(13.*settle)*exp(-settle*5.8)
		bounce += .48*sin(u*PI)+.12*absf(sin(settle*16.))*exp(-settle*4.7)-.19*u
		yaw += .24*u
		nose += .13*sin(PI*u*1.69)
	var axis := Basis.from_euler(Vector3(turn,yaw,nose)) # 绕车身中部转动，避免车头与悬挂分离。
	deck.transform = Transform3D(axis,Vector3(0,.907+bounce,0)-axis*Vector3(0,.907,0))
	lamps = clampf(1.-.86*cower-1.47*maxf(0.,roll),.0,1.)
	for i: int in riders.size(): # 点射和抬臂跟随机枪各自的射击时序。
		var man := riders[i] # 车内第三人扶枪观察。
		man.time = time+man.style
		man.phase = track*.247+i
		man.stride = .04
		man.aim = (1.-cower)*(1. if i<2 else .41)
		man.cower = cower
		man.call_order = .36*(1.-cower) if i==2 else .0
		man.kick = bolts[i] if i<2 else .0
		man.hurt = hurt
		man.pose()
		man.upload()

## [param _center] 接受单兵投影接口。车体已以车底为原点，毋须再按髋部平移。
func upload(_center:=Vector3.ZERO) -> void:
	offset = Vector3.ZERO
	skin.set_shader_parameter(&"wet",time)
	skin.set_shader_parameter(&"travel",fposmod(travelled,7.169*64.))
	skin.set_shader_parameter(&"lights",lamps)
	skin.set_shader_parameter(&"stain",stain)
	skin.set_shader_parameter(&"hurt",hurt)
	skin.set_shader_parameter(&"recoil",bolts.x+bolts.y)
