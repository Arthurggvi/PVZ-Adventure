## 片头近景步兵。保留脸、衣褶、手指的连续蒙皮，落地与被抛起时使用同一组关节。
extends "res://scripts/adventure/haze/rig.gd"

## 以脚踝触地为原点的跑步周期。
const Run := preload("res://scripts/adventure/haze/sprint.gd")
## 包括钢盔、军装、帆布包和步枪的单个网格。
const MAN := preload("res://assets/adventure/haze/sentry.glb")
## 湿布、皮肤与钢盔的反射颜色和切线法线。
const SURFACE := {
	&"flesh":preload("res://assets/adventure/haze/sentry_flesh.jpg"),
	&"wool":preload("res://assets/adventure/haze/sentry_wool.jpg"),
	&"shell":preload("res://assets/adventure/haze/sentry_shell.jpg"),
	&"kit":preload("res://assets/adventure/haze/sentry_kit.jpg"),
	&"flesh_n":preload("res://assets/adventure/haze/sentry_flesh_n.jpg"),
	&"wool_n":preload("res://assets/adventure/haze/sentry_wool_n.jpg"),
	&"shell_n":preload("res://assets/adventure/haze/sentry_shell_n.jpg"),
	&"kit_n":preload("res://assets/adventure/haze/sentry_kit_n.jpg")
}
## 绑定姿势中的髋部原点，以米计。
const PELVIS := Vector3(.0108,.9678,-.0007)
## 头骨旋转中心，盔带与头骨共用。
const SKULL := Vector3(.012,1.681,.0)

## 设置 [param role] 和 [param variant] 对应的步兵，用 [param grain] 混合沾泥与水珠。
## 实景使用扩展包围盒，[param meshes] 在本关的演员间共享。
func equip(role: int,variant: float,grain: Texture2D,meshes: Dictionary) -> void:
	duty = role
	style = variant
	bones.resize(Joint.COUNT)
	rows.resize(Joint.COUNT*3)
	inverse_bind.resize(Joint.COUNT)
	for i: int in Joint.COUNT: # 枪械已经用枪机作为枢轴，保持局部坐标。
		bones[i] = Transform3D.IDENTITY
		inverse_bind[i] = Transform3D.IDENTITY
	for i: int in [Joint.HIP,Joint.CHEST,Joint.BAG]: # 帆布包围绕背部晃动。
		inverse_bind[i] = pivot(-PELVIS,.0)
	for i: int in [Joint.HEAD,Joint.HAT]: # 头盔松脱之前与下颌共用转轴。
		inverse_bind[i] = pivot(-SKULL,.0)
	for i: int in 2: # 静止时四肢外张，按原始蒙皮的肩、肘和腕点重建绑定轴。
		var side := 1. if i==0 else -1. # 较近的左侧沿正 Z 轴。
		var a := Vector3(-.0043,.9539,.0902*side) # 股骨头。
		var b := Vector3(.0188,.5304,.1425*side) # 膝盖。
		var c := Vector3(.0811,.1351,.1798*side) # 踝骨。
		_bind(Joint.THIGH+i*3,a,b,c)
		a = Vector3(.0977,1.496,.1766*side)
		b = Vector3(.1201,1.2647,.3733*side)
		c = Vector3(.0028,1.1168,.5659*side)
		_bind(Joint.ARM+i*3,a,b,c)
		inverse_bind[Joint.HAND+i*3] = Transform3D.IDENTITY
	skin.shader = preload("res://scripts/adventure/haze/sentry.gdshader")
	skin.set_shader_parameter(&"grain",grain)
	skin.set_shader_parameter(&"dye",variant)
	for key: StringName in SURFACE: # 近景和后排共用纹理采样。
		skin.set_shader_parameter(key,SURFACE[key])
	_dress([MAN],meshes)
	(get_child(0) as MeshInstance3D).custom_aabb = AABB(Vector3(-12.,-2.,-12.),Vector3(24.,12.,24.))

## 使用静止时的 [param a]、[param b]、[param c] 三点为 [param index] 起的肢段计算逆矩阵。
func _bind(index: int,a: Vector3,b: Vector3,c: Vector3) -> void:
	inverse_bind[index] = link(a,b,a.distance_to(b)).affine_inverse()
	inverse_bind[index+1] = link(b,c,b.distance_to(c)).affine_inverse()
	inverse_bind[index+2] = pivot(-c,.0)

## 沿循环轨道 [param samples] 用连续帧号 [param frame] 插值，末帧接回起始脚步。
func _key(samples: Array,frame: float) -> Vector4:
	var a := floori(frame) # 相邻键中的前一个，远腿错开半周期。
	var p: Vector4 = samples[posmod(a,samples.size())] # 前一帧脚掌或脊柱姿势。
	return p.lerp(samples[posmod(a+1,samples.size())],frame-a)

## 由行进距离驱动脚踝，胸廓和枪托各自滞后，手腕固定在木托上。
func pose() -> void:
	var frame := fposmod(phase/TAU,1.)*Run.FOOT.size() # 跑步周期中的分数帧。
	var body := _key(Run.CORE,frame) # 重心与实测肩带摆动。
	var swing := sin(phase-.231) # 单步的左右差动。
	var pitch := cos(phase*2.-.24) # 蹬地后的垂直波动。
	var sound := time-(style-.16)*1.59 # 后排先看到前面的人躲避，迟半步才抬头。
	var startle := smoothstep(1.56,1.93,sound)*(1.-smoothstep(2.21,2.78,sound)) # 紧贴发动机声的缩肩。
	var glance := smoothstep(1.09,1.41,sound)*(1.-smoothstep(1.62,1.96,sound)) # 听到低空来机的抬眼。
	var gasp := smoothstep(2.167,2.34,time)*(1.-smoothstep(2.561,3.12,time)) # 听见身后中弹，吸气和视线领先转身。
	var blink := smoothstep(2.151,2.213,time)*(1.-smoothstep(2.223,2.296,time)) # 闻枪声缩眼。
	skin.set_shader_parameter(&"reaction",Vector4(.0038+.0024*swing+.0117*gasp,gasp,blink,glance))
	var pelvis := Vector3(.012*swing,body.x-.016,body.w*.44) # 负重后略低于空手步态。
	var look := smoothstep(2.19,2.455,time)*(1.-smoothstep(2.547,2.924,time)) # 枪声后先转头，再带动肩膀。
	var turn := smoothstep(2.229,2.509,time)*(1.-smoothstep(2.611,2.996,time)) # 胯和腿仍在往前跑。
	var chest := pivot(pelvis,body.y+.161+.151*startle+.17*style-.157*turn,.183+body.z*.715+.807*turn,body.w*2.31-.079*turn) # 右肩压入枪托。
	var hip := pivot(pelvis,.103,-.53*body.z,-.78*body.w) # 腰带与肩膀反向转动。
	var neck := chest*(SKULL-PELVIS+Vector3(-.041,-.019,.006)) # 伸颈观察前方。
	var head := pivot(neck,.156+.024*pitch+.312*startle-.495*glance-.226*look,.054+.47*glance+.044*swing+1.157*look+.904*turn,-.032*swing-.076*look) # 低头躲过机腹。
	bones[Joint.HIP] = hip
	bones[Joint.CHEST] = chest
	bones[Joint.HEAD] = head
	bones[Joint.HAT] = head*pivot(Vector3(.0,.005*maxf(.0,-pitch),.0),.035+.018*swing)
	bones[Joint.BAG] = chest*pivot(Vector3(.016,.006+.019*sin(phase*2.-1.),-.022*swing),-.078+.035*pitch,.042*swing)
	var grip := pelvis+Basis(Vector3.UP,turn*.67)*Vector3(-.281+.039*swing,.292+.031*pitch-.09*startle-.048*turn,.151-.049*swing) # 近手虎口位置。
	var rifle := pivot(grip,.187+.121*swing+.108*startle,-.19-.165*body.z+.661*turn,.132*swing) # 枪口横向偏向远侧。
	bones[Joint.GUN] = rifle
	bones[Joint.ACTION] = rifle
	for i: int in 2: # 双腿按触地点解膝盖，双手按枪托反解肘弯。
		var side := 1. if i==0 else -1. # 近侧左腿先落地。
		var move := _key(Run.FOOT,frame+float(i)*Run.FOOT.size()*.5) # 完整步态。
		var thigh := hip*Vector3(-.015,-.014,.091*side) # 髋球关节。
		var ankle := Vector3(move.x*(distance/2.14),move.y,side*move.z) # 脚底与实际地速匹配。
		chain(Joint.THIGH+i*3,thigh,ankle,.414,Vector3(-1.,.0,side*.163))
		bones[Joint.SHOE+i*3] = pivot(ankle,move.w,.087*side)
		var shoulder := chest*Vector3(.049,.513,.178*side) # 肩头向前送，保留军服褶皱。
		var palm := rifle*(Vector3(.102,.034,.048) if i==0 else Vector3(-.275,.015,-.047)) # 腕点。
		chain(Joint.ARM+i*3,shoulder,palm,.291,Vector3(.649,-.946,side*.446))
		# 两只手套在握枪姿势中建模，中弹时以腕关节为轴，随前臂和枪分别下落。
		bones[Joint.HAND+i*3] = Transform3D(rifle.basis,palm)

## 战壕前的阵亡者。头侧转贴住水面，前臂卡在枪带里，钢盔翻落在一旁。
func submerge() -> void:
	skin.set_shader_parameter(&"fallen",true)
	var torso := Transform3D(Basis(Vector3.UP,Vector3.RIGHT,Vector3.FORWARD),Vector3.ZERO) # 俯卧朝右。
	bones[Joint.HIP] = torso*pivot(Vector3.ZERO,.0,-.13,.089)
	bones[Joint.CHEST] = torso
	bones[Joint.HEAD] = torso*pivot(Vector3(.011,.687,.0),.218,-1.161,.071)
	bones[Joint.HAT] = pivot(Vector3(1.361,.023,.111),-.91,-.79,1.81)
	bones[Joint.BAG] = torso*pivot(Vector3(-.079,.0,.0),-.157,-.417,.036)
	bones[Joint.GUN] = pivot(Vector3(1.492,.003,.147),-.023,.19,1.41)
	bones[Joint.ACTION] = bones[Joint.GUN]
	for i: int in 2: # 近手伸入积水，另一只手压在身下。
		var side := 1. if i==0 else -1. # 身体俯卧后左臂朝远侧。
		var thigh := torso*Vector3(-.031,-.014,.091*side) # 腿根。
		var ankle := Vector3(-.76,.011,.22*side) # 靴尖向外张开。
		chain(Joint.THIGH+i*3,thigh,ankle,.414,Vector3(.0,-.61,.71*side))
		bones[Joint.SHOE+i*3] = torso*pivot(Vector3(.0,-.76,.21*side),.66,1.05*side)
		var wrist := Vector3(.682,-.045,-.149) if i==0 else Vector3(.983,.014,.398) # 腕部半浸。
		chain(Joint.ARM+i*3,torso*Vector3(.071,.525,side*.192),wrist,.291,Vector3(-.12,-.416,-side))
		bones[Joint.HAND+i*3] = pivot(wrist,1.32,.254,1.26)
	upload()
