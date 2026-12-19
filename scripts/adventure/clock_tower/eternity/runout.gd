## 织布机脱扣。失去外侧抓力、胸甲撞到梁上、绕梁翻出、带着切线速度坠落。
extends RefCounted

## 两根护栏与平台取同一套坐标。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 腹甲压实梁顶，近场发出真实的钢条撞击声。
const CONTACT := .447
## 最后一个爪尖脱离金属，之后没有运动约束。
const BREAKAWAY := .911
## 下层的回声晚于模型落出画面的时刻。
const ECHO := 2.37
## 井外的下行加速度，按机台场景长度取值。
const GRAVITY := 16.76
## 铜屑共享一个批次。
const FRAGMENTS := 24
## 织布机和远离战场的预绘批次共用不可变的无光照金属粒，发热颜色由各自的实例给出。
const SPARK := preload("res://resources/adventure/visuals/clock_tower_rail_spark.tres")
## 远侧负，近侧正。
var side: float
## 断裂时机身在楼层坐标里的中心。
var origin: Vector3
## 成为支点的梁顶位置。
var joint: Vector3
## 未到达平台前被结算清除时不会隔空跳到栏杆上。
var perched: bool
## 失压前的骨架坐标，用于保留抓紧位置。
var initial: Transform3D
## 第四对足的切向小轮脱落后保留独立位姿。
var wheel: MeshInstance3D
## 从实际脱开点开始的惯性运动。
var axle: Transform3D
## 同一组实例画完撞击和滑动造成的火星。
var chips: MultiMesh
## 金属碎屑的承载节点，始终跟随原机体一起释放。
var flecks: MultiMeshInstance3D

## [param frame] 是全部八足的固定系，[param chest] 是胸甲局部坐标。[param flank]、[param landed] 决定能否借梁。
func _init(frame: Transform3D,chest: Vector3,flank: float,landed: bool) -> void:
	initial = frame
	side = flank
	origin = frame*chest
	perched = landed
	joint = Vector3(origin.x-.211,Deck.FACE,Deck.CENTER.z+flank*3.5*Deck.STEP.y)
	if not perched:
		joint = origin

## [param age] 自断裂累计的秒数，[param offset] 是胸甲在机体坐标内的真实质心。
func topple(age: float,offset: Vector3) -> Transform3D:
	var sag := clampf((age-.043)/(CONTACT-.043),.0,1.) # 失压后各足先卸力。
	var roll := clampf((age-CONTACT)/(BREAKAWAY-CONTACT),.0,1.) # 身体在边梁上压出四分之一圈。
	var free := maxf(.0,age-BREAKAWAY) # 余下是自由落体。
	var angle := 1.069*roll+.502*roll*roll # 绕支点匀加速，到切线竖直的一刻松脱。
	var omega := (1.069+2.*.502)/(BREAKAWAY-CONTACT) # 脱开一刻的角速度。
	var radius := 1.199 # 胸腹外壳到纵轴的真实支承尺寸。
	var impact := joint+Vector3.UP*radius # 砸向梁边的第一点。
	var outgoing := Vector3(-.497,.0,side*1.069*radius/(BREAKAWAY-CONTACT)) # 与绕梁第一帧的切线一致。
	var center := origin.lerp(impact,sag*sag*(3.-2.*sag))+outgoing*(CONTACT-.043)*sag*sag*(sag-1.) # 位置和速度连续。
	center.y = lerpf(origin.y,impact.y,sag*sag)
	if age>CONTACT:
		var shock := .092*sin(roll*35.)*exp(-roll*6.73) # 金属与梁的短暂压缩和弹回。
		center = joint+Vector3(-.497*(age-CONTACT),cos(angle)*(radius-shock),side*sin(angle)*radius)
		center += Vector3(.0,-omega*radius*free-.5*GRAVITY*free*free,side*.317*free)
	angle += omega*.556*(1.-exp(-free/.556))
	var forward := .166*sag*sag+.061*roll+.118*free # 齿箱偏重，前端稍先没入外侧。
	var turning := side*(.183*sag*sag+angle) # 余留的旋转来自脱扣前的角速度。
	if not perched:
		center = origin+Vector3(-1.481*age,-.5*GRAVITY*age*age,side*age*.763)
		turning = side*age*.914
	var frame := Basis(Vector3.RIGHT,turning)*Basis(Vector3.BACK,forward)*initial.basis # 初始姿态保留在本地。
	return Transform3D(frame,center-frame*offset)

## [param index] 号足的爪尖先扣紧当初的 [param anchor]，再向 [param seat] 内收。
## [param inverse] 是当前躯体逆变换，[param age] 控制内外两列的滑脱顺序。
func release(index: int,anchor: Vector3,seat: Vector3,inverse: Transform3D,age: float) -> Vector3:
	var limb := index%4 # 前、中前、中后、后足。
	var flank := -1. if index<4 else 1. # 两边方向。
	var outer := flank==side # 悬在井外的一列先泄力。
	var off := (.068+.038*limb) if outer else (.381+.091*limb) # 内侧爪尖留下可见的拖曳。
	var time := maxf(.0,age-off) # 脱扣之后的秒数。
	var gripping := inverse*(initial*anchor) if perched else anchor # 仍然固定的旧抓点。
	var close := smoothstep(.0,.396 if outer else .342,time) # 爪尖的回弹不同步。
	var inward := Vector3((limb-1.461)*.853,-1.293-.449*cos(age*4.+limb),flank*.416) # 向着胸板下方卷曲。
	var trail := .83*sin(time*8.14)*exp(-2.513*time) # 刚脱开的爪尖多甩过一小段。
	return gripping.lerp(seat+inward,close)+Vector3(.0,trail,flank*trail*.796)

## [param host] 仍然拥有原本的 [param gear]。脱出时用世界变换锁定，不复制第二只齿轮。
func scrape(host: Node3D,gear: MeshInstance3D) -> void:
	wheel = gear
	axle = gear.global_transform
	wheel.top_level = true
	wheel.global_transform = axle
	flecks = MultiMeshInstance3D.new()
	host.add_child(flecks)
	flecks.top_level = true
	flecks.global_transform = Transform3D.IDENTITY
	flecks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chips = make_chips(joint)
	flecks.multimesh = chips

## 生成以 [param anchor] 为撞击中心的独立火星批次。初始不显示，预绘用同一套色彩通道和无光照材质。
static func make_chips(anchor: Vector3) -> MultiMesh:
	var batch := MultiMesh.new() # 织布机各自维护实例变换和颜色，预演不会改变真实撞击状态。
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.instance_count = FRAGMENTS
	batch.visible_instance_count = 0
	batch.custom_aabb = AABB(anchor-Vector3.ONE*10.,Vector3.ONE*20.)
	batch.mesh = SPARK
	return batch

## [param age] 超过撞梁时刻才更新独立件，碎屑从真实支点沿切线抛出。
func fragments(age: float) -> void:
	if wheel==null:
		return
	var t := age-CONTACT # 齿轮的自由飞行时间。
	var position := axle.origin+Vector3(-4.841*t,2.796*t-.5*GRAVITY*t*t,side*4.752*t) # 断裂时甩向外边。
	wheel.global_transform = Transform3D(Basis(Vector3(.516,.14,side).normalized(),t*14.018)*axle.basis,position)
	if t>1.083 or not perched:
		chips.visible_instance_count = 0
		return
	var count := 0 # 填充仍有余温的屑粒。
	for i: int in range(FRAGMENTS): # 前半为初次接触，其余随最后一把爪钩脱扣。
		var v := t-(.057 if i<16 else .472)*fposmod(i*.6123,1.) # 在刮擦的一段时间内喷出。
		var seed := fposmod(i*.731063,1.) # 金属长短不同。
		var decay := v/(.146+.416*seed) # 冷却系数。
		if v<.0 or decay>=1.:
			continue
		var speed := Vector3(-6.38+10.71*seed,4.271+2.917*cos(i*.967),side*(2.117+3.441*sin(i*1.73))) # 初始速度。
		var tip := joint+Vector3(.0,.116,.0)+speed*v-Vector3.UP*(GRAVITY*v*v*.5) # 受重力拖出短线。
		var tangent := speed-Vector3.UP*GRAVITY*v # 碎屑迎风的方向。
		var size := Vector3(.028,.028,.034*tangent.length())*(1.-.764*decay) # 短暂的运动曝光。
		var frame := Basis.looking_at(tangent.normalized())*Basis.from_scale(size) # 长轴沿飞行方向。
		chips.set_instance_transform(count,Transform3D(frame,tip))
		chips.set_instance_color(count,Color(1.,.979,.667).lerp(Color(.652,.122,.019),decay))
		count += 1
	chips.visible_instance_count = count
