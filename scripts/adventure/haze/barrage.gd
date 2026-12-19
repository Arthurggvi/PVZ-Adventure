## 航弹与炮击。过场的土石会出现在同一片水的倒影里，接战后沿用相机投影，在阵列上方单独合成。
extends Node

## 运动物总数随有效爆点限制，远端不分配已经落地的碎屑。
const CAP := 24
## 全场可见的烟团预算。
const CLOUDS := 152
## 战场相机、材质与栽种坐标投影。
var field: Node
## 地面爆心的实体和烟体共享此父节点，交接时整体切换世界。
var rack := Node3D.new()
## 是否有投掷物、伞面或喷流需要更新前景。
var equipment := false
## 受击时才刷新的战斗前景，避免 2D 植物挡住碎片。
var screen := SubViewport.new()
## 与场景等焦距的前景视点。
var lens := Camera3D.new()
## 透明前景在雾层下合成，近爆同时撕开雾层。
var layer := TextureRect.new()
## 团状湿土、热金属和木刺。
var fragments: MultiMesh
## 已落入表土的几批弹片与断木，转到地面相机，避免遮在植物上方。
var lodged: MultiMesh
## 落点米制坐标、尺寸和发生时刻。每个痕迹在关卡内自然冷却。
var burns := PackedVector4Array()
## 记录是否为油火，以便回放同一批弹片的终点。
var incendiary := PackedByteArray()
## 最近一次已经转交地面相机的爆点数量。
var embedded := 0
## 同一次过场落弹只留一次永久痕迹。
var ruined := false
## 沿相同初始方向上升的泥瀑。
var fountains: MultiMesh
## 稠烟和火焰的体积边界。
var clouds: MultiMesh
## 冲击抛出的血滴沿用片头的水珠网格，镜头和雾气决定可见性。
var droplets: MultiMesh
## 每束液滴的颜色随附近照明和变暗的湿表面变化。
var blood := ShaderMaterial.new()
## 当前未落地的飞溅组数。
var stains := 0
## 本帧运动中的碎石组数。
var pieces := 0
## 尚未完全碎裂的泥柱组数。
var columns := 0
## 当帧有效烟团数。
var plumes := 0
## 从镜头俯冲到战斗视角后开启。
var live := false
## 屏幕单位的冲击中心、尺度与计时。按近远排序前只保留最晚六次起爆。
var pressure := PackedVector4Array()
## 烟墙内部对应的世界坐标冲量。
var gusts := PackedVector4Array()
## 压力波的真实发生时间。
var elapsed := PackedFloat32Array()
## 弹片湿润度和热光。
var ore := ShaderMaterial.new()
## 泥柱的流动与撕裂。
var silt := ShaderMaterial.new()
## 烟体参数、风场和动态照明。
var steam := ShaderMaterial.new()

## 空袭预告为正在运动的信号筒，近地才开始冒烟。
var signals: MultiMesh
## 同时穿越画面的弹体与烟迹预算。
const TRAILS := 64
## 三维弹体，弹头指向落点。
var falling: MultiMesh
## 顺着弹道铺开的烟迹。
var trails: MultiMesh
## 尾烟跟随照明弹和城市火光。
var wake := ShaderMaterial.new()
## 已写入的航迹，包含弹体入土后的残烟。
var routes := 0
## 信号烟、火舌和水汽。
var columns_fx: MultiMesh
## 信号筒外壳与镁火。
var fuse := ShaderMaterial.new()
## 航弹涂层。
var missile := ShaderMaterial.new()
## 上升热流，在泥地上有连续投影。
var plume := ShaderMaterial.new()
## 当前帧三类实例的写入索引。
var seen := Vector3i.ZERO
## 落地和空中仍然可见的弹壳。
var casings := 0
## 同屏有效预警上限，与地表光照预算一致。
const LIMIT := 8

## 挂入 [param scene] 的世界和 [param overlay] 的雾后。只生成一次三维噪声。
func setup(scene: Node,overlay: CanvasLayer) -> void:
	field = scene
	screen.size = Vector2i(896,504) if field.compact else Vector2i(1440,810)
	screen.transparent_bg = true
	screen.own_world_3d = true
	screen.handle_input_locally = false
	screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(screen)
	screen.add_child(lens)
	lens.near = .081
	layer.texture = screen.get_texture()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	layer.hide()
	overlay.add_child(layer)
	overlay.move_child(layer,0)
	field.view.add_child(rack)
	ore.shader = preload("res://scripts/adventure/haze/ejecta.gdshader")
	silt.shader = preload("res://scripts/adventure/haze/jet.gdshader")
	steam.shader = preload("res://scripts/adventure/haze/billow.gdshader")
	steam.set_shader_parameter(&"thin",field.compact)
	var size := 40 if field.compact else 64 # 采样体素，不依赖屏幕大小。
	var source := FastNoiseLite.new() # 三维密度场以热湍流的尺度取样。
	source.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	source.seed = 4521
	source.frequency = 3.81/size
	source.fractal_octaves = 4
	var density := ImageTexture3D.new() # 小体积循环纹理，射线穿过时查询。
	density.create(Image.FORMAT_L8,size,size,size,false,source.get_seamless_image_3d(size,size,size))
	steam.set_shader_parameter(&"vapour",density)
	silt.set_shader_parameter(&"vapour",density)
	for mat: ShaderMaterial in [ore,silt,steam]: # 共享与雨幕一致的细节。
		mat.set_shader_parameter(&"grain",field.air.get_shader_parameter(&"grain"))
	fragments = field._instances(preload("res://assets/adventure/haze/spall.glb"),CAP,ore,rack)
	lodged = field._instances(preload("res://assets/adventure/haze/spall.glb"),2 if field.compact else 5,ore)
	lodged.visible_instance_count = 0
	fountains = field._instances(preload("res://assets/adventure/haze/jets.glb"),CAP,silt,rack)
	clouds = field._batch(steam,CLOUDS,rack)
	blood.shader = preload("res://scripts/adventure/haze/splash.gdshader")
	blood.set_shader_parameter(&"drops",true)
	blood.set_shader_parameter(&"grain",field.air.get_shader_parameter(&"grain"))
	droplets = field._instances(preload("res://assets/adventure/haze/beads.glb"),7 if field.compact else 14,blood,rack)
	fuse.shader = preload("res://scripts/adventure/haze/signals.gdshader")
	missile.shader = fuse.shader
	missile.set_shader_parameter(&"heavy",true)
	plume.shader = preload("res://scripts/adventure/haze/column.gdshader")
	plume.set_shader_parameter(&"vapour",density)
	plume.set_shader_parameter(&"thin",field.compact)
	for mat: ShaderMaterial in [fuse,missile]: # 与弹坑和机翼共用锈蚀纹理。
		mat.set_shader_parameter(&"grain",field.air.get_shader_parameter(&"grain"))
	signals = field._instances(preload("res://assets/adventure/haze/fuse.glb"),LIMIT,fuse,rack)
	falling = field._instances(preload("res://assets/adventure/haze/ordnance.glb"),TRAILS,missile,rack)
	wake.shader = preload("res://scripts/adventure/haze/wake.gdshader")
	wake.set_shader_parameter(&"grain",field.air.get_shader_parameter(&"grain"))
	trails = field._batch(wake,TRAILS,rack)
	columns_fx = field._batch(plume,36,rack)


## 在 [param battle] 阶段复用固定画幅。跳过演出也清空未播完的高空烟团。
func begin(battle: bool) -> void:
	equipment = false
	pieces = 0
	stains = 0
	routes = 0
	seen = Vector3i.ZERO
	columns = 0
	plumes = 0
	pressure.clear()
	gusts.clear()
	elapsed.clear()
	if live!=battle:
		live = battle
		rack.reparent(screen if live else field.view,false)
		field.close_flight.reparent(rack if live else field.view,false)
		steam.set_shader_parameter(&"live",live)
	if live:
		lens.transform = field.camera.transform
		lens.fov = field.camera.fov
		layer.size = field.picture.size

## 喷起与 [param location] 实际落点相连的土柱。[param motion] 依次保存秒数、种子、燃烧弹标志和主爆点标志。
func surge(location: Transform3D,motion: Color) -> void:
	if motion.r<.0 or motion.r>(.66 if motion.b>.5 else .91) or columns>=CAP:
		return
	fountains.set_instance_transform(columns,location)
	fountains.set_instance_custom_data(columns,motion)
	columns += 1

## 将 [param p] 处的落弹留在真实地表，半径 [param size]，由 [param fire] 决定是否为油火，[param born] 是引爆时刻。
func imprint(p: Vector3,size: float,fire: bool,born: float) -> void:
	if burns.size()>=8:
		burns.remove_at(0)
		incendiary.remove_at(0)
	burns.append(Vector4(p.x,p.z,size,born))
	incendiary.append(int(fire))
	field.clay.set_shader_parameter(&"scars",burns.size())
	field.clay.set_shader_parameter(&"scorch",burns)
	embedded = -1

## 用相同的种子和落地点保留半埋的残骸。近爆的活动实例退场后才在主相机里绘制。
func _remains() -> void:
	var settled := 0 # 留下的爆点严格按时间排序。
	for spot: Vector4 in burns: # 仍在运动的由爆炸层绘制。
		if field.time-spot.w>=4.2:
			settled += 1
	if settled==embedded:
		return
	embedded = settled
	var count := mini(settled,lodged.instance_count) # 固定预算，较旧的只在泥地上留痕。
	for i: int in count: # 使用爆炸时的世界坐标，而非镜头回摆之后的像素坐标。
		var slot := settled-i-1 # 最近一次沉降的落点优先。
		var spot := burns[slot] # 爆心和口径。
		var seed := fposmod(spot.x*.542+spot.y*2.267,16.8) # 与抛射的泥块共用形状编号。
		var axis := Basis.IDENTITY.scaled(Vector3.ONE*spot.z) # 还原落点的实例矩阵。
		lodged.set_instance_transform(i,Transform3D(axis,Vector3(spot.x,.014,spot.y)))
		lodged.set_instance_custom_data(i,Color(4.21,seed,float(incendiary[slot]),1.))
	lodged.visible_instance_count = count

## 在 [param p] 放置半径 [param r] 的烟体。[param age] 为局部秒数，[param seed] 设置涡流相位，[param kind] 选择燃烧状态，[param alpha] 控制淡出。
func cloud(p: Vector3,r: float,age: float,seed: float,kind: float,alpha: float) -> void:
	if plumes>=CLOUDS or age<0. or alpha<=.004 or r<.009:
		return
	clouds.set_instance_transform(plumes,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*r),p))
	clouds.set_instance_custom_data(plumes,Color(age,seed,kind,alpha))
	plumes += 1

## 将画面半径 [param px] 投到脚点 [param point] 的垂直切面，返回米数。
func scale_at(point: Vector3,px: float) -> float:
	var distance: float = (field.camera.global_transform.affine_inverse()*point).z # 视轴深度。
	return -distance*px*tan(deg_to_rad(field.camera.fov)*.5)/300.

## [param p] 是三维爆心，[param age] 为引信起爆后的秒数，[param size] 表示世界中的基准直径。[param fuel] 减少土柱并延长热核，[param hero] 保留贴近镜头的大碎块。
func erupt(p: Vector3,age: float,size: float,fuel: bool=false,hero: bool=false) -> void:
	if age<0. or age>4.23:
		return
	if hero and not live and not ruined and p.z> -12. and p.y<.1:
		ruined = true
		imprint(p,size,fuel,field.time-age)
		field.deform(p,Vector2(1.48,1.817))
	var seed := fposmod(p.x*.542+p.z*2.267,16.8) # 固定在地面的撕裂种子。
	var location := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size),p) # 爆心及抛射范围。
	var motion := Color(age,seed,float(fuel),float(hero)) # 同一股冲力的三个分支。
	surge(location,motion)
	if age<(4.2 if hero else 2.94) and pieces<CAP:
		fragments.set_instance_transform(pieces,location)
		fragments.set_instance_custom_data(pieces,motion)
		pieces += 1
	if age<2.94:
		var pt: Vector2 = field.project(p) # 归一化后与屏幕雾坐标一致。
		if pt.x> -430. and pt.x<1496.:
			var radius := size/scale_at(p,600.) # 以视口高度为一的冲击范围。
			pressure.append(Vector4(pt.x/600.,pt.y/600.,radius,age))
			gusts.append(Vector4(p.x,p.y,p.z,size))
			elapsed.append(age)
			if pressure.size()>6:
				pressure.remove_at(0)
				gusts.remove_at(0)
				elapsed.remove_at(0)
	# 先向外冲，烟团随后在原处翻滚变暗。燃烧弹的反应更扁，火舌更分散。
	# 高压段把黑土和燃气推到最大尺度，约四帧后泄压。余下的上升只来自热浮力。
	var rush := 1.-exp(-age*29.4) # 超压先于泥柱。
	var fold := 1.-exp(-age*5.36) # 卷吸冷空气。
	var age_root := sqrt(age) # 热烟上浮逐渐减速。
	var fade := 1.-smoothstep(.79 if live else 1.84,2.56 if live else 4.2,age) # 还给玩家视野。
	var wind := Vector3(-.19*age,.0,.037*age) # 横风和地雾同向。
	var lift := .72 if fuel else 1. # 油火更贴地。
	var rise := .21*rush+.173*fold+.264*age_root # 冒出地面的烟头高度。
	var width := .103+.279*rush+.181*fold+.137*age_root # 主烟柱半径。
	var large: bool = hero and not field.compact # 近处增加分裂的烟头。
	var count := (6 if large else 4) if hero else 3 # 只对主爆点展开高密度分支。
	var life := 1.-smoothstep(1.39 if not live else .81,2.59 if not live else 1.39,age) # 内部火光很快冷却。
	if hero and age<1.56:
		for i: int in (4 if large else 2): # 贴地掀开几条带有断口的尘墙，越过深坑。
			var angle := seed+i*1.81 # 随起爆位置变化。
			var kick := 1.-exp(-age*(18.6+.31*i)) # 尘墙先冲出再停住。
			var drift := Vector3(cos(angle),.023,sin(angle))*(kick*(.52+.133*i)+.44*age) # 沿地卷开。
			drift.y += .061*fold+.04*age_root
			cloud(p+(drift+wind)*size,size*(.11+.197*kick+.233*age),age,seed+i*.768,4.,.94*(1.-smoothstep(.22,1.51,age)))
	cloud(p+size*(wind+Vector3.UP*rise*lift),size*width,age,seed,2.,.994*fade)
	for i: int in count: # 高低不同的几股热流破壳而出，后翻的上端凝成黑烟。
		var dt := age-.011*i-.027*absf(sin(seed+i*9.1)) # 出口在数帧内逐个撕开。
		if dt<.0:
			continue
		var angle := seed*2.05+i*2.4 # 每个烟头初始方位。
		var wide := .5+.5*sin(3.52*angle) # 矮烟团向外冲得更远。
		var vent := 1.-exp(-dt*(16.37+wide*14.5)) # 从急喷到骤停。
		var turn := 1.-exp(-dt*(3.31+wide)) # 沿外壳滚开。
		var drift := Vector3(cos(angle),.0,sin(angle)) # 弹坑朝向。
		var span := (.17+.45*wide)*vent+.114*turn+.075*sqrt(dt) # 横向飞离的距离。
		var off := drift*span*(1.25 if fuel else 1.)+wind*(.61+.77*wide) # 黑烟到顶后分流。
		off.y = ((.476-.36*wide)*vent+(.318-.16*wide)*turn+(.237+.067*wide)*sqrt(dt))*lift
		var scale_fx := .079+.224*vent+.137*turn+.117*sqrt(dt) # 局部膨胀。
		var heat := (fuel or i%3!=2) and (i!=0 or hero) # 保留冷烟的暗面。
		cloud(p+off*size,size*scale_fx,dt,seed+i*.268,(7. if fuel else 6.) if heat else 2.,.986*fade)
	if life>.0:
		var boil := .251*rush+.16*fold+.112*age_root # 火柱从温度最高的裂口喷出。
		var core := p+size*(wind*.67+Vector3(.071*sin(seed)*fold,boil*lift,.146*rush)) # 椭圆的内焰。
		cloud(core,size*(.214+.363*rush+.096*fold),age,seed+.46,9. if hero else (7. if fuel else 6.),life)
		if large:
			var burst := 1.-exp(-age*19.) # 二次闪燃，火焰亮面穿过背光的湿土。
			var lobe := Vector3(.217*sin(seed+.33),.264,.194)*burst # 遮挡最亮的一侧。
			cloud(core+lobe*size,size*(.165+.316*burst),age,seed+3.65,9.,life*.94)
			cloud(core+Vector3(-lobe.x,-.236,.319)*size*burst,size*(.058+.264*burst+.064*age_root),age,seed+7.63,2.,life*.91)

## [param point] 为接地处，按 [param width]、[param height] 米展开。[param seed] 错开翻滚，[param type] 选择烟质，[param amount] 为密度。
func fumes(point: Vector3,width: float,height: float,seed: float,type: float,amount: float) -> void:
	if amount<.01 or seen.z>=columns_fx.instance_count:
		return
	var scale_fx := Vector3(width,height,1.) # 透视相机下的真实大小。
	columns_fx.set_instance_transform(seen.z,Transform3D(Basis.IDENTITY.scaled(scale_fx),point))
	columns_fx.set_instance_custom_data(seen.z,Color(.0,seed,type,amount))
	seen.z += 1

## 沿 [param vector] 的反方向飞向 [param goal]，剩余 [param left] 秒。用 [param size] 区分远弹和近弹，[param seed] 分配尾涡，[param heat] 控制曳火亮度。
func incoming(goal: Vector3,left: float,vector: Vector3,size: float,seed: float,heat: float) -> void:
	if left>1.34 or left<-.96 or routes>=TRAILS or size<.001:
		return
	var t := maxf(.0,left) # 弹头在地表停止，烟还留在空中。
	var lag := maxf(.0,-left) # 炸开后横风快速扯断低处的尾迹。
	var path := vector.normalized() # 正轴从弹头朝向尾翼。
	var p := goal+vector*t*(1.-.117*t)+path*size*.446 # 弹心。
	var shift := Vector3(-.63,.214,.0)*lag*size # 燃尽后的烟被横风吹离原来的弹道。
	var head := p+shift+path*(size*.36) # 尾焰出发点。
	var toward: Vector3 = field.camera.position-head # 保持截面朝向镜头。
	var width := path.cross(toward).normalized() # 真实视线垂直于弹道的方向。
	if width.length_squared()<.01:
		return
	var tint := Color(left,seed,1.,heat) # 轨迹与弹头共享着色参数。
	var span := (.58+.294*fposmod(seed*7.39,1.))*(1.-.19*t) # 以飞行时间确定尾烟长度。
	var tail := vector*span # 与行进速度相同的前向导数。
	var thickness := size*(2.89+lag*3.17) # 旧烟扩展成松散的灰丝。
	var ribbon := Basis(width*thickness,tail,width.cross(path)) # 四边形只承载火焰和气体。
	trails.set_instance_transform(routes,Transform3D(ribbon,head+tail*.5))
	trails.set_instance_custom_data(routes,Color(left,seed,span,heat))
	routes += 1
	if left<.0 or seen.y>=TRAILS:
		return
	var axis := Basis(Quaternion(Vector3.UP,path))*Basis(Vector3.UP,seed*17.+t*6.78) # 尾翼随弹体自旋。
	falling.set_instance_transform(seen.y,Transform3D(axis.scaled(Vector3.ONE*size),p))
	falling.set_instance_custom_data(seen.y,tint)
	seen.y += 1

## 信号弹先投到 [param goal]。触地前 [param age] 为负数；[param left] 秒后航弹到达。[param fire] 区分燃烧弹的橙焰，[param foot] 是避开植物根茎的信号筒接地点。
## 返回火头的实际屏幕位置，供雾气与水面的反光使用。
func signal_at(goal: Vector3,age: float,left: float,fire: bool,foot: Vector3) -> Vector2:
	var seed := fposmod(goal.x*.789+goal.z*.327,1.) # 同格不同的落点朝向。
	var unit := scale_at(goal,1.) # 沿目标深度的一像素对应米数。
	var drift := maxf(.0,-age) # 擦地前下坠，擦地后滚到目标边缘。
	var skid := .193*exp(-maxf(.0,age)*9.) # 弹跳逐渐衰减。
	var slide := Vector3(26.*drift+skid,491.*drift,drift*53.) # 信号筒偏斜飞入。
	var p := foot+slide*unit # 世界坐标。
	var pressure_fx := 1.-smoothstep(.0,2.64,left) # 末段随接近的引信变亮。
	var data := Color(age,seed,float(fire),pressure_fx) # 控制喷口抖动和飞沫速度。
	if seen.x<LIMIT:
		signals.set_instance_transform(seen.x,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*unit*24.),p))
		signals.set_instance_custom_data(seen.x,data)
		seen.x += 1
	var opacity := smoothstep(.0,.63,age) # 初次落地仅有烟芯，烟尘逐步积起。
	fumes(foot,unit*107.,unit*(96.+35.*pressure_fx),seed,float(fire),opacity*.891)
	approach(goal,left,fire)
	return field.project(p)

## 实战中弹体与残烟共用 [param goal] 弹着点和 [param left] 倒计时，[param fire] 提高燃烧弹尾焰亮度。
func approach(goal: Vector3,left: float,fire: bool) -> void:
	var unit := scale_at(goal,1.) # 使对局中每行的来弹速度都可读。
	var seed := fposmod(goal.x*.789+goal.z*.327,1.) # 与信号筒风向一致。
	incoming(goal,left,unit*Vector3(844.+seed*116.,1236.,-324.),unit*51.,seed,1.26 if fire else 1.07)

## 把 [param wound] 的射线投到 [param foot] 的纵深处。按 [param age] 秒、[param power] 强度和 [param bias] 横向冲量抛落。
func spatter(foot: Vector2,wound: Vector2,age: float,power: float,bias: float) -> void:
	if stains>=droplets.instance_count or age<.0 or age>.73:
		return
	var cam: Vector3 = field.camera.position # 相机中心。
	var ray: Vector3 = field.ground(wound)-cam # 画面里穿过伤处的射线。
	var at: Vector3 = cam+ray*((field.ground(foot).z-cam.z)/minf(-.04,ray.z)) # 与受伤者所处平面的交点。
	var axis := Basis.IDENTITY.scaled(Vector3.ONE*scale_at(at,54.)) # 相同一滴血在远近行都占相同画面比例。
	droplets.set_instance_transform(stains,Transform3D(axis,at))
	droplets.set_instance_custom_data(stains,Color(age,wound.x*.211+wound.y*.37,-2.-power,bias))
	stains += 1

## 完成本帧提交，无前景烟尘时关闭额外渲染。
func seal() -> void:
	_remains()
	fragments.visible_instance_count = pieces
	fountains.visible_instance_count = columns
	clouds.visible_instance_count = plumes
	signals.visible_instance_count = seen.x
	falling.visible_instance_count = seen.y
	trails.visible_instance_count = routes
	columns_fx.visible_instance_count = seen.z
	droplets.visible_instance_count = stains
	layer.visible = live and (equipment or field.fleet.visible_instance_count>0 or field.hero.visible or (pieces+columns+plumes+seen.x+seen.y+seen.z+casings+stains+routes)>0)
	if stains>0:
		blood.set_shader_parameter(&"raid",field.red)
		blood.set_shader_parameter(&"flare",field.clay.get_shader_parameter(&"flare"))
		blood.set_shader_parameter(&"flash_a",field.strike)
		blood.set_shader_parameter(&"flash_b",field.secondary)
	if layer.visible:
		screen.render_target_update_mode = SubViewport.UPDATE_ONCE
	for mat: ShaderMaterial in [ore,silt,steam]: # 让落下的碎片也能被下一发照亮。
		mat.set_shader_parameter(&"raid",field.red)
		mat.set_shader_parameter(&"flare",field.clay.get_shader_parameter(&"flare"))
	for mat: ShaderMaterial in [plume,fuse,missile,wake]: # 开伞后的变色影响小型挂件。
		mat.set_shader_parameter(&"flare",field.clay.get_shader_parameter(&"flare"))
	plume.set_shader_parameter(&"clock",field.time)
	wake.set_shader_parameter(&"raid",field.red)
	steam.set_shader_parameter(&"flash_a",field.strike)
	steam.set_shader_parameter(&"flash_b",field.secondary)
	steam.set_shader_parameter(&"clock",field.time)
	field.air.set_shader_parameter(&"impacts",pressure.size())
	field.smoke.set_shader_parameter(&"impacts",pressure.size())
	if not pressure.is_empty():
		field.air.set_shader_parameter(&"pressure",pressure)
		field.smoke.set_shader_parameter(&"gusts",gusts)
		field.smoke.set_shader_parameter(&"seconds",elapsed)
