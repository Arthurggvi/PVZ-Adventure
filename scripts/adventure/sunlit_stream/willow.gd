## 林隙里两绺垂柳。以同一几何端点承住露珠，离枝后的轨迹交给战场的三维飞溅池。
extends RefCounted

## 柳条、叶面和水珠的网格工厂。
const Loom := preload("res://scripts/adventure/sunlit_stream/loom.gd")
## 溪流的投影组。
const Optics := preload("res://scripts/adventure/sunlit_stream/optics.gd")
## 共享的三维落水池。
const Surface := preload("res://scripts/adventure/sunlit_stream/surface_events.gd")
## 河面监视机位。
var rig: Optics
## 叶尖离水的实际高度由世界坐标决定。
var pool: Surface
## 窄长叶的网格，只随本场构造一次。
var stems: MultiMesh
## 两颗透明露珠，随柳条轻轻摆动。
var pearls: MultiMesh
## 悬垂枝在模型内部的最下端。
var tip := Vector3.ZERO
## 两条柳梢各自的凝结进度。
var progress := Vector2.ZERO
## 晴天每根枝梢只滴一次，刚经过雨幕时还可以继续凝露。
var fallen := Vector2i.ZERO
## 刚离开雨帘时枝叶仍有水膜，在树下继续淌水，约数秒退干。
var soaked := 0.
## 网格固定形态的随机数。
var dice := RandomNumberGenerator.new()

## 绑定 [param optics] 与 [param water]，利用已有树冠的 [param shader] 材质接受相同的阳光和湿润反射。
func install(optics: Optics, water: Surface, shader: ShaderMaterial) -> void:
	rig = optics
	pool = water
	dice.seed = 23096
	stems = Loom.batch(rig.view,"Willow",_twig(),shader,2,true)
	var drop := Loom.new() # 水珠的伸长量由提交时的变换提供。
	drop.oval(Transform3D.IDENTITY,Vector3.ONE,Color.WHITE,.0,7,10)
	var wet := rig.material(preload("res://shaders/adventure/sunlit_stream/dew.gdshader")) # 只在林荫下入镜。
	wet.set_shader_parameter(&"grove",rig.reflection.get_texture())
	pearls = Loom.batch(rig.view,"WillowDew",drop.mesh(),wet,2)
	stems.visible_instance_count = 0
	pearls.visible_instance_count = 0

## 一长两短三绺。每节的叶柄与枝条直接相连，返回轻薄的三维网格。
func _twig() -> ArrayMesh:
	var model := Loom.new() # 根部和枝叶共用材质。
	var bark := Color("856a34") # 一年生金褐色的枝条。
	for branch: int in 3: # 两侧小枝不在同一景深面。
		var root := Vector3.ZERO # 上一个关节。
		var side: float = [0.,-1.,1.][branch] # 两侧逐渐散开。
		var count := 10 if branch==0 else (7 if branch==1 else 5) # 末梢长度有别。
		for j: int in count: # 随重力弯曲的嫩枝。
			var t := (j+1.)/count # 相对枝长。
			var end := Vector3(.301*sin(t*2.62+branch*.21)+side*t*(.44+.16*sin(t*3.36)),-.166*(j+1.),.162*t*side-.059*sin(t*5.14)) # 分叉后的高度。
			model.stem(root,end,.012-.008*t,.011-.008*t,bark,0.,4)
			root = end
			var direction := 1. if (j+branch)%2==0 else -1. # 交替生长。
			var head := j==count-1 and branch==0 # 接住一颗露珠的最末梢。
			var length := .47 if head else dice.randf_range(.364,.646)*(1.16-.332*t) # 向末端逐渐变短。
			var roll := -.07 if head else direction*dice.randf_range(.45,1.17) # 从竖直方向舒展。
			var pose := Basis(Vector3.BACK,-PI*.5+roll)*Basis(Vector3.UP,dice.randf_range(-.31,.157))*Basis(Vector3.RIGHT,dice.randf_range(.85,1.91)) # 叶面转向斜上方。
			var color := Color("457c36").lerp(Color("b1cc4e"),.38*t+dice.randf()*.54) # 柳梢浅色。
			color.a = dice.randf()
			model.blade(Transform3D(pose,end),length,length*dice.randf_range(.136,.214),.041,.022,color,1.,true,9)
			if head:
				tip = end+pose.x*length
	return model.mesh()

## [param step] 为真实帧时长，[param time] 为风场时间。[param framing] 是近摄程度，[param live] 只在游玩时允许滴水，[param rain] 控制聚滴间隔。
func advance(step: float, time: float, framing: float, live: bool, rain: float) -> void:
	soaked = maxf(rain,soaked-step*.078)
	var canopy := rig.arch # 当前拱门沿水流的位置和透射率。
	var span := canopy.w*(1.-smoothstep(canopy.y-.41,canopy.y+2.31,absf(canopy.x))) # 从画外自然垂下再抬起。
	var count := 0 # 实际可见的枝条。
	var beads := 0 # 实际蓄水的叶尖。
	if span<.024 or rig.camera.position.y<.47:
		stems.visible_instance_count = 0
		pearls.visible_instance_count = 0
		progress = Vector2.ZERO
		fallen = Vector2i.ZERO
		return
	var cam := rig.camera # 同一台主相机确定物距和焦段。
	var arm := cam.position.distance_to(rig.target) # 实际相机距离。
	for i: int in 2: # 第一枝在近景，另一枝稍靠后，二者并不正面遮住主花。
		var phase := time*.743+canopy.z+i*3.71 # 飘曳的相位。
		var depth := arm*(.764+.051*i) # 垂枝和水面之间留出实际落差。
		var pixel := 2.*depth*tan(deg_to_rad(cam.fov)*.5)/Optics.FRAME.y # 相机投影下的每像素米数。
		var factor := (131.-16.*i)*(1.+.28*framing) # 近景叶片随靠近而变大。
		var x := 121.+i*714.+canopy.x*(147.+11.*i)+sin(phase*.49)*19. # 两绺柳条依次掠过。
		var y := -2.64*factor+(224.+97.*framing+27.*i)*span+10.*sin(phase) # 根部始终在画外。
		if x< -148. or x>1196. or y+2.34*factor< -12.:
			continue
		var root := cam.project_position(Vector2(x,y)/Optics.FRAME*Vector2(rig.view.size),depth) # 垂条在相机前的支点。
		var turn := sin(phase)*.078+sin(phase*1.94)*.026-.13*rig.sky.w # 风会将柳梢和水珠一起压向侧面。
		var basis := cam.basis*Basis(Vector3.BACK,turn)*Basis(Vector3.UP,.42*sin(phase*.6)+.36*i) # 枝叶朝向。
		var pose := Transform3D(basis.scaled(Vector3.ONE*pixel*factor),root) # 按实际物距换算。
		stems.set_instance_transform(count,pose)
		stems.set_instance_custom_data(count,Color(i+.3,.136,.0,.0))
		count += 1
		if fallen[i]!=0 and soaked>.133:
			fallen[i] = 0
			progress[i] = .0
		if fallen[i]!=0 or span<.239:
			continue
		var end := pose*tip # 末端那片柳叶在空间中的位置。
		var hit := rig.project(Vector2(end.x,end.z)) # 垂直落到水面的预估坐标。
		progress[i] = minf(1.,progress[i]+step*(.276+.047*i+.133*rig.sky.w+soaked*.436))
		var swelling := smoothstep(.0,.986,progress[i]) # 在承托面上慢慢攒成一滴。
		var radius := pixel*lerpf(.62,3.91,swelling) # 凝露半径。
		var stretch := 1.+.69*smoothstep(.77,1.,progress[i]) # 临落水前自然拉长。
		var center := end-Vector3.UP*radius*stretch*.65 # 交接前仍有一部分贴叶。
		if live and progress[i]>=1. and center.y>.063 and Rect2(40.,118.,972.,418.).has_point(hit):
			pool.detach(center,radius,-.178*arm/12.)
			fallen[i] = 1
			continue
		var scale := Vector3(1./sqrt(stretch),stretch,1./sqrt(stretch))*radius # 拉伸保持体积。
		pearls.set_instance_transform(beads,Transform3D(Basis.from_scale(scale),center))
		beads += 1
	stems.visible_instance_count = count
	pearls.visible_instance_count = beads
