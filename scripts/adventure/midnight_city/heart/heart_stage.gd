## 现场聚光灯组。前景只画空气和水花，甲板灯图在脚下，演员着色与投影另读一份精简光表。
extends Node2D

## 光谱与原生技能编号完全一致。
const Score:=preload("heart_score.gd")
## 甲板投影，警告区不使用对齐屏幕的方框。
const Deck:=preload("../city_deck_geometry.gd")
## 主动作色，白灯独立使用。
const COLORS := Score.COLORS
## 奇偶行相反的四色舞台灯。
const BURN:=[Color("ff3d21"),Color("ffae20"),Color("ff275e"),Color("26e3ff")]
## 正常最高密度取决于本轮的主灯和上轮余光，超出表格的灯依然独立绘制和结算。
const MAX_LIGHTS:=24
## 四阶伴舞的已结算爆炸，只借水面与反光，不属于五种主动技。
const SUPPORT:=5
## 每个正在发光或尚有余辉的灯号对应一对独立材质。
var _fixtures:Dictionary[int,Dictionary]={}
## 余辉退净后才归还画面，防止一盏灯熄灭时把另一盏的斑点拉走。
var _free:Array[Dictionary]=[]
## 当前帧取用的灯数。
var _used:=0
## 每次击中水面的独立飞溅，按同时存在的数量复用。
var _waves:Array[Polygon2D]=[]
## 命中位置和经过秒数，随场内时间推进。
var _bursts:Array[Dictionary]=[]
## 操作倒数、灯头与飞溅的少量几何细节。
var _hardware:=preload("heart_titles.gd").new()
## 整组灯共用时钟，单位秒。
var _seconds:=0.
## 图形配置随热切换同步。
var reduced:=false
## 演员共享材质。只有这一关的纯绘制部件接收表格。
var _skin:ShaderMaterial
## 复用原来的入射光适配器，退出时还原投影。
var _adapter:RefCounted
## 三维车身、坡道及另一台卡车的接光面。
var _metal:Array[ShaderMaterial]=[]
## 三个雨水着色面复用相同的米制灯位。
var _water:Array[ShaderMaterial]=[]
## 午夜警戒雨势的平滑变化。
var storm:=0.
## 随车展开的弧形机架，归属于三维车队而非画面坐标。
var arch:=preload("press_arch.gd").new()
## 由实际出光驱动的转台、接触器及断电声。
var shutters:=preload("lamp_audio.gd").new()
## 演员离开车顶的高度（世界米）；只有半血镜头使用。
var height:=0.
## 照明架展开度，退场收起。
var rig_level:=0.
## 光束的灯头、落点、光谱、半径与能量。
var _table:=Image.create(MAX_LIGHTS,5,false,Image.FORMAT_RGBAF)
## 在单场战斗中只创建一份上传目标。
var _texture:ImageTexture
## 甲板阴影控制器借用的光斑列表。
var contacts:Array[Vector4]=[]
## 音乐的低、中、高与瞬态。
var music:=Vector4.ZERO
## 前两拍的强弱差，给照明留下暗部。
var _kick:=0.
## 当前是否允许灯头探入画面。
var _live:=false
## 起灯时刻的手部指向。
var origin:=Vector2.ZERO
## 动作开始的秒数，以驱动追光与风压。
var attack:=-20.
## 这次动作的色键。
var action:=-1


## 接收 [param city] 当前战场的材质；它们由环境持有，离场只解绑灯光数据。
func setup(city:Node) -> void:
	add_child(shutters)
	add_child(_hardware)
	_hardware.z_index=4
	_hardware.visibility_layer=2
	_texture=ImageTexture.create_from_image(_table)
	if is_instance_valid(city):
		_adapter=city.get("_actor_light")
		_skin=_adapter.link_spots(contacts)
		_skin.set_shader_parameter(&"theatre_lights",_texture)
		var world:Node=city.get("_world") # 使用当前车流和主摄影机的几何通道。
		arch.install(world.get("_main_scene"))
		var bridge:=world.get("_boarding_bridge") as MeshInstance3D # 与两车同一位置的金属连接板。
		for mat:ShaderMaterial in [world.get("_truck_material"),world.get("_raider_material"),bridge.material_override]: # 灯光写入当前的车辆实例。
			mat.set_shader_parameter(&"theatre_lights",_texture)
			_metal.append(mat)
		for node:MultiMeshInstance3D in city.get("_run").get("_fall").get("_stages"): # 风雨、碰撞飞沫和水环。
			var mat:=node.material_override as ShaderMaterial # 属于当前场景的实例，离场后解除绑定。
			mat.set_shader_parameter(&"theatre_lights",_texture)
			_water.append(mat)
			_metal.append(mat)


## 每个 [param kind] 对应一套灯具动作。手部位置由真实骨架在绘制前更新。
func conduct(kind:int) -> void:
	attack=_seconds
	action=kind


## [param kind] 在 [param point] 落地。一个短暂瞬态对应一个灯位，不复制伤害或计时。
func impact(kind:int,point:Vector2) -> void:
	_bursts.append({"point":point,"kind":kind,"time":0.})


## 附着一个光面到所属画布。[param depth] 是绝对绘制顺序，[param shader] 分别负责雾体与着陆面。
func _surface(depth:int,shader:Shader) -> Polygon2D:
	var plane:=Polygon2D.new() # 外接区域严格跟随当帧灯光。
	var mat:=ShaderMaterial.new() # 当帧复用，不逐帧创建材质。
	mat.shader=shader
	plane.material=mat
	plane.visibility_layer=2
	plane.z_as_relative=false
	plane.z_index=depth
	add_child(plane)
	return plane


## 为 [param serial] 保留对应的两面灯，最多按同时亮灯和收灯的峰值分配。
func _slot(serial:int) -> Dictionary:
	if not _fixtures.has(serial):
		if _free.is_empty():
			_free.append({"cone":_surface(-21,preload("limelight.gdshader")),"pool":_surface(-24,preload("footlights.gdshader"))})
		_fixtures[serial]=_free.pop_back()
	return _fixtures[serial]


## 关闸后光柱先灭，水膜余光延后数帧退出。完全不再参与采光、阴影、警告与判定。
func _afterglow() -> void:
	for serial:int in _fixtures.keys(): # 复用上一帧的几何，收灯时不重新分配三维灯头。
		var lamp:=_fixtures[serial] # 上一次真实投射的镜片和反射材质。
		var age:float=_seconds-lamp.time # 离最后一帧出光的间隔，单位秒。
		if age<=0.:
			continue
		if age>=.186 or reduced:
			lamp.cone.hide()
			lamp.pool.hide()
			_free.append(lamp)
			_fixtures.erase(serial)
			continue
		var fade:Vector4=lamp.light # 灯门冲击已结束，水波的时间继续。
		fade.z=_seconds
		fade.w=.0
		fade.y=lamp.light.y*(1.-smoothstep(.0,.094,age))
		lamp.cone.material.set_shader_parameter(&"light",fade)
		fade.y=lamp.light.y*(1.-smoothstep(.0,.186,age))
		lamp.pool.material.set_shader_parameter(&"light",fade)


## 清理上一拍的机械光头。[param dt] 为舞台秒，[param levels]、[param kick] 只影响亮度，
## [param playable] 区分可交互状态，真实技能由谱面驱动。
func begin_frame(dt:float,levels:Vector4,kick:float,playable:bool) -> void:
	_seconds+=dt
	_used=0
	contacts.clear()
	music=levels
	_kick=kick
	_live=playable
	shutters.begin_frame(dt)
	arch.advance(rig_level,_seconds,dt)
	_hardware.begin(_seconds,reduced,kick)
	for i:int in range(_bursts.size()-1,-1,-1): # 倒序回收已经熄灭的余焰。
		_bursts[i].time+=dt
		if _bursts[i].time>1.14:
			_bursts.remove_at(i)


## 从 [param head] 向 [param point] 投射。甲板半径 [param radius] 使用实际逻辑像素，
## [param intensity]、[param hue] 控制能量和颜色；[param ratio] 为剩余时间比例，
## [param hit]、[param danger] 分别是瞬态和爆破警告。[param kind] 为负时是普通白灯，
## [param sequence] 锁定一盏灯的独立光闸和雾相位，[param phase] 是灯内已过秒数。
func beam(head:Vector2,point:Vector2,radius:float,intensity:float,hue:Color,ratio:=0.,hit:=0.,danger:=0.,kind:=-1,sequence:=0,phase:=0.) -> void:
	if intensity<.012:
		return
	var lamp:=_slot(sequence) # 每个逻辑光源一套资源。
	var air:Polygon2D=lamp.cone # 雾内区域。
	var floor_light:Polygon2D=lamp.pool # 只在地表。
	var elevated:=height if kind<0 and not _live else .0 # 凌空主角仍保留真实的天空投射方向。
	var focus:=Deck.unproject(point,Deck.HEIGHT+elevated) # 目标在车上或角色当下所在的高度。
	var lamp_pos:=Deck.unproject(head,14.8) # 镜头外的补光。
	if kind>=0 or sequence!=0:
		var index:=arch.reserve(sequence,head.x) # 每个技能各用自己的电机槽位。
		if index>=0:
			lamp_pos=arch.aim(index,focus,hue,intensity)
			head=Deck.project(lamp_pos)
		else:
			head.y=-116.
			lamp_pos=Deck.unproject(head,14.8)
	shutters.project(sequence,kind,intensity,head.x,point.x,phase)
	# 焦面半径只换算一次，灯口到焦点的同一个截锥供雾、车漆和雨水采样。
	var depth:=(Deck.CAMERA_HEIGHT-focus.y)*sin(deg_to_rad(Deck.CAMERA_PITCH))-focus.z*cos(deg_to_rad(Deck.CAMERA_PITCH)) # 焦点的相机空间深度。
	var radius_m:=radius*depth/Deck.FOCAL # 光轴垂直截面的半径，米。
	var clip:=clampf((-95.-head.y)/maxf(.01,point.y-head.y),0.,1.) # 画外仍保留镜头光晕的余量。
	var tip:=head.lerp(point,clip) # 只裁几何包围盒，保留真实光源位置。
	var axis:=(point-tip).normalized() # 沿光轴延展，横扫到最远一列时也不裁掉下沿。
	var cross_axis:=axis.orthogonal() # 侧向保留散射和灯头晕光。
	var start:=tip-axis*87. # 上端外接边中心。
	var r:=radius*2.65 # 潮湿地板上的斜切光斑与镜面反射。
	var end:=point+axis*r # 下端延伸至斜切光斑的外侧。
	var spread:=cross_axis*maxf(103.,radius*1.76) # 紧邻灯头的光晕。
	air.polygon=PackedVector2Array([start-spread,start+spread,end+cross_axis*r,end-cross_axis*r])
	floor_light.polygon=PackedVector2Array([point-Vector2(r,r*.67),point+Vector2(r,-r*.67),point+Vector2(r,r*.89),point+Vector2(-r,r*.89)])
	var track:=Vector4(head.x,head.y,point.x,point.y) # 同一条视锥贯穿体积光和地面。
	var power:=intensity*(.64 if reduced else 1.) # 低画质保留技能边界。
	var light:=Vector4(radius,power,_seconds,hit) # 半径、能量、时间和冲击。
	lamp.light=light
	lamp.time=_seconds
	var iris:=Vector4(ratio,float(sequence),danger,float(kind)) # 旋转灯片。
	var cadence:=Vector4(_kick,music.z,phase,float(reduced)) # 细小高光只跟高频。
	for plane:Polygon2D in [air,floor_light]: # 共用投影，脚点移动时不产生滑移。
		plane.show()
		var mat:=plane.material as ShaderMaterial # 两个表面各自的着色器。
		mat.set_shader_parameter(&"track",track)
		mat.set_shader_parameter(&"emitter_m",lamp_pos)
		mat.set_shader_parameter(&"focus_m",Vector4(focus.x,focus.y,focus.z,radius_m))
		mat.set_shader_parameter(&"hue",hue)
		mat.set_shader_parameter(&"light",light)
		mat.set_shader_parameter(&"mark",iris)
		mat.set_shader_parameter(&"pulse",cadence)
	if _used<MAX_LIGHTS:
		_table.set_pixel(_used,0,Color(head.x,head.y,point.x,point.y))
		_table.set_pixel(_used,1,Color(hue,power))
		_table.set_pixel(_used,2,Color(radius,hit,danger,kind))
		_table.set_pixel(_used,3,Color(lamp_pos.x,lamp_pos.y,lamp_pos.z,0.))
		_table.set_pixel(_used,4,Color(focus.x,focus.y,focus.z,radius_m))
	if _live:
		contacts.append(Vector4(point.x,point.y,clampf((point.x-head.x)/maxf(1.,point.y-head.y),-1.7,1.7),power))
	if kind>=0 and kind==action and _live and not reduced and not is_zero_approx(power):
		_hardware.signal_lamp(origin,head,hue,_seconds-attack,sequence)
	_used+=1

## 定位第 [param lamp] 盏灯的真实灯头，尝试避免同时占据相同的吊位。
func _source(lamp:Score.Cue) -> Vector2:
	var second:=_seconds*.34+lamp.index*1.872 # 灯头视差慢于车顶。
	var column:=float(posmod(lamp.index*7,17)) # 相邻灯位交替分到两侧。
	var pos:=Vector2(97.+column*77.+sin(second)*29.,118.+31.*sin(second*.81)+4.*cos(_seconds*.49)) # 上层桁架所在的窄带。
	if lamp.kind==Score.Act.FIRE:
		var side:=-1. if lamp.cell.x%2==0 else 1. # 从相反方向追上横向风压。
		pos.x=lerpf(739.+side*337.,lamp.point.x+side*101.,.58)
		pos.y=82.+lamp.cell.x*18.
	if lamp.kind==Score.Act.HUNGER:
		pos.x=114.+272.*lamp.cell.x+sin(second)*33.
	pos.x=clampf(pos.x,lamp.point.x-468.,lamp.point.x+468.)
	return pos


## 读取 [param score] 的真实灯位。半血时所有灯按 [param gather] 合流到 [param center]，逻辑目标不变。
func show_score(score:Score,center:Vector2,gather:float) -> void:
	for lamp:Score.Cue in score.lamps: # 灯号不因同帧删除其它灯而改变。
		var head:=_source(lamp) # 摇头过程中灯的出光口也跟随。
		var left:=maxf(0.,lamp.end-lamp.age) # 倒数时间。
		var age:=maxf(0.,lamp.age) # 实际扫描由战斗时钟起拍。
		var hue:Color=COLORS[lamp.kind] # 主谱与副谱共用色相。
		var warning:=0. # 孤独即将引爆的独立警告。
		var main:=not lamp.single # 副灯压低上半部光雾。
		var power:=lamp.energy*(1. if main else .68) # 行为倒数与亮度解绑。
		var burst:=maxf(lamp.pulse,1.-smoothstep(0.,.31,age)) # 灯门的第一束光。
		if lamp.kind==Score.Act.FIRE:
			hue=COLORS[1] if lamp.single else BURN[lamp.cell.x]
			if lamp.age<0.:
				burst=.0
				power=.28+.22*smoothstep(-1.1,0.,lamp.age)
		if lamp.kind==Score.Act.ALONE and gather<.1:
			warning=1.-smoothstep(.08,1.91,left)
			_hardware.warn(lamp.cell,lamp.point,left,warning)
		if lamp.kind==Score.Act.HUNGER:
			burst=maxf(burst,smoothstep(2.38,3.,fposmod(age,3.))*.79)
		if lamp.kind==Score.Act.ABYSS:
			burst=maxf(lamp.pulse,1.-smoothstep(0.,.32,fposmod(age,1.4)))
		power*=lerpf(1.,.79,smoothstep(5.,13.,score.lamps.size()))
		power*=1.+.21*_kick+.24*burst
		var radius:float=[46.,51.,48.,53.,43.][lamp.kind] # 光圈按格宽布置，避免遮住邻行主体。
		radius*=Deck.visual_scale(lamp.cell.x)
		radius*=1.+.17*burst
		# 听到继电器撞下时光阑才完全打开。蓝灯每轮重新起弧，红灯预热后再开全。
		if lamp.age>=0.:
			var ignition:=fposmod(age,1.4) if lamp.kind==Score.Act.ABYSS else age # 从当前一次开闸算起。
			var open:=smoothstep(.0,.093,ignition) # 数帧的机械行程不推迟技能效果。
			power*=lerpf(.48 if lamp.kind==Score.Act.FIRE else .34,1.,open)
			radius*=lerpf(.71,1.,open)
		if main and gather<.001:
			power*=.87+.13*smoothstep(.0,.46,age)
		beam(head.lerp(Vector2(head.x,-153.),gather),lamp.point.lerp(center,gather),
			lerpf(radius,58.,gather),power*(1.-gather*.88),hue.lerp(Color.WHITE,gather),
			clampf(left/lamp.end,0.,1.),burst,warning,lamp.kind,lamp.index,lamp.age)


## 在脚点下方生成水幕，并把瞬间的反照光写到剩余灯位。返回实灯与反光的合计数。
func _waterfront() -> int:
	var active:=0 # 有效水幕数。
	var count:=mini(MAX_LIGHTS,_used) # 先保证当前技能光路，余下槽位才给爆点。
	for burst:Dictionary in _bursts: # 每个实际命中的脚点独立起波。
		var point:Vector2=burst.point # 逻辑像素坐标。
		var kind:int=burst.kind # 发光与水汽的运动方向。
		var age:float=burst.time # 只使用本次命中后的时长。
		var blast:=kind in [Score.Act.ALONE,SUPPORT] # 爆破向外排水，召唤和冻结只扰动当前格。
		if age>=(1.14 if blast else (.75 if kind==Score.Act.HUNGER else .59)):
			continue
		if active>=_waves.size():
			_waves.append(_surface(-20,preload("surface_break.gdshader")))
		var wave:=_waves[active] # 汽雾位于地面光斑之前、实体之后。
		var w:=230. if blast else 122. # 避免对整幅画面求噪声。
		wave.position=point
		wave.polygon=PackedVector2Array([Vector2(-w,-263.),Vector2(w,-263.),Vector2(w,119.),Vector2(-w,119.)])
		var mat:=wave.material as ShaderMaterial # 只传位置与时间，波面在片元中合成。
		mat.set_shader_parameter(&"origin",Vector4(point.x,point.y,age,kind))
		mat.set_shader_parameter(&"quiet",float(reduced))
		wave.show()
		active+=1
		if reduced or count>=MAX_LIGHTS or age>.38:
			continue
		var power:=(1.-smoothstep(.0,.38,age))*(1.69 if blast else .61) # 水面上翻时周围跟着亮起。
		var floor_m:=Deck.unproject(point,Deck.HEIGHT) # 反射的冷光只照到爆点所在平面。
		var hue:Color=Color("ff9553") if kind==SUPPORT else COLORS[kind].lerp(Color.WHITE,.24) # 液滴比滤色片更接近白光。
		_table.set_pixel(count,0,Color(point.x,point.y-138.,point.x,point.y))
		_table.set_pixel(count,1,Color(hue,power))
		_table.set_pixel(count,2,Color(141. if blast else 69.,1.,0.,-1.))
		_table.set_pixel(count,3,Color(floor_m.x,floor_m.y+3.2,floor_m.z,0.))
		_table.set_pixel(count,4,Color(floor_m.x,floor_m.y,floor_m.z,2.96 if blast else 1.45))
		count+=1
	for i:int in range(active,_waves.size()): # 只隐藏，不在击中时来回销毁。
		_waves[i].hide()
	return count


## 只让当帧实灯影响植物和僵尸。收闸余辉不进灯光表，空表不上传。
func finish_frame() -> void:
	shutters.finish_frame()
	_afterglow()
	var available:=_waterfront() # 喷流与受光使用同一帧数据。
	if is_instance_valid(_skin):
		var count:=0 if reduced else available # 演出时车体同样需要接收追光。
		if count>0:
			_texture.update(_table)
		_skin.set_shader_parameter(&"theatre_count",count if _live else 0)
		for surface:ShaderMaterial in _metal: # 直接照到车漆、玻璃、湿金属上的光。
			surface.set_shader_parameter(&"theatre_count",count)
		for mat:ShaderMaterial in _water: # 急雨受红光影响时仍有偏冷的反射芯。
			mat.set_shader_parameter(&"storm_score",.0 if reduced else storm)
	_hardware.finish(_bursts)
	queue_redraw()


## 每次关闭或提前结束都归还原始材质，不往同一关的下一局泄漏灯阵。
func _exit_tree() -> void:
	if is_instance_valid(arch):
		arch.queue_free()
	if is_instance_valid(_adapter):
		var empty:Array[Vector4]=[] # 解除对当前灯表的引用。
		_adapter.link_spots(empty)
	for mat:ShaderMaterial in _metal: # 材质由车队持有，解除本场绑定。
		mat.set_shader_parameter(&"theatre_count",0)
		mat.set_shader_parameter(&"theatre_lights",null)
	for mat:ShaderMaterial in _water: # 关卡回到常态雨量。
		mat.set_shader_parameter(&"storm_score",.0)
	if is_instance_valid(_skin):
		_skin.set_shader_parameter(&"theatre_count",0)
		_skin.set_shader_parameter(&"theatre_lights",null)
