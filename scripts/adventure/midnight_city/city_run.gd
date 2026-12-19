## 不日城车队的行驶、登车、风暴投影和断联镜头。只持有本局的模型和声部，不接管战斗或阶段。
extends CanvasLayer

## 城市渲染和棋盘共用的物理尺度。
const Deck := preload("res://scripts/adventure/midnight_city/city_deck_geometry.gd")
## 雨幕前的透景隧道，入口按米定位到高架列车第二段。
const ENTRANCE := 1292.0
## 超车与压弯共用九秒主周期，叠加五秒的小幅变速。
const TURN := TAU/9.0
## 车内电驱、门洞回声与立体声投影。
var _sound:=preload("res://scripts/adventure/midnight_city/city_resonance.gd").new()
## 以车体、路面和桥顶为边界的局地降雨。
var _fall:=preload("res://scripts/adventure/midnight_city/city_squall.gd").new()
## 驾驶舱弧形速度仪表与车身共享真实景深。
var _hud_emitter:=ShaderMaterial.new()
## 速度投影跟随悬架，缩减画质时收起。
var _dash: MeshInstance3D
## 本车材料与实际倒影共用同一批速度信号。
var _panels: Array[ShaderMaterial]=[]
## 二阶段实体隧道。
var _tube: Node3D
## 本关灯场，借用一个可用的动态灯槽做真实路面反射。
var _city: Node
## 高架外缘巡航的三个相控阵发射器。
var _gantry:=MeshInstance3D.new()
## 扇面和基座共用投影强度和转速。
var _signal:=ShaderMaterial.new()
## 环城广播系统的全息鲸。
var _whale: Node3D
## 各截面权重由离线模型存入 UV。
var _projection := ShaderMaterial.new()
## 世界合成后、卡槽前的一次镜头采样。
var _lens := ShaderMaterial.new()
## 各通道接驳秒数，超过一秒的动作不再点亮。
var _loads := Vector4.ONE*2.0
## 四闸各自的飞溅开始时间和真实脚点。
var _splashes := Vector4.ONE*2.0
## 脚点按行存放，免于每帧重新换算。
var _feet := PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
## 信号重放的最短间隔，防止整波音量叠加。
var _cooldown := 0.0
## 上次闪电所处的时间段。
var _last_storm := -1
## 自进入雨幕后累积的真实秒，路段与本时钟独立。
var _storm_time := 0.0
## 以关卡天气实测雨量驱动远景雾和新闻机。
var rainfall := 0.0
## 都市之心摘下墨镜后，暴雨随全城红光一起涌上来。
var storm_crescendo := 0.
## 按雷声传播时间延迟的倒数。
var _rumble := -1.0
## 失守音效只触发一次。
var _braking := false
## 远雷按露天和入洞比例衰减。车内敲击声和电驱由 [member _sound] 单独混音。
var _thunder: AudioStreamPlayer
## 接驳闸锁。
var _impact: AudioStreamPlayer
## 失守刹停后的短促警报。
var _alarm: AudioStreamPlayer
## 可选的原生天气声与轮胎水雾。降雨几何由 [member _fall] 驱动。
var _showers: Node


## 在 [param world] 的实际镜头和镜像层里装配隧道和全息投影。
func setup(world: Node) -> void:
	layer=7
	_city=world
	var space := world.get("_main_scene") as Node3D # 城市、地面和轮胎都在这个三维空间。
	_tube=preload("res://assets/adventure/midnight_city/world3d/drift_viaduct.glb").instantiate() as Node3D
	_whale=preload("res://assets/adventure/midnight_city/world3d/drift_leviathan.glb").instantiate() as Node3D
	var lining := ShaderMaterial.new() # 实体灯具的涂层。
	lining.shader=preload("res://shaders/adventure/midnight_city/drift_viaduct.gdshader")
	_projection.shader=preload("res://shaders/adventure/midnight_city/drift_leviathan.gdshader")
	_projection.render_priority=18
	for part: Node3D in [_tube,_whale]: # 只实例化一次；离开各自路段时整体剔除。
		space.add_child(part)
		part.visible=false
		for piece: MeshInstance3D in part.find_children("*","MeshInstance3D",true,false): # GLB 内各表面。
			piece.material_override=lining if part==_tube else _projection
			piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			piece.extra_cull_margin=6.
			piece.layers=1
	var bridge := world.get("_boarding_bridge") as MeshInstance3D # 隔离桥面灯，不给街车增加动态参数。
	bridge.material_override=bridge.material_override.duplicate() as ShaderMaterial
	for material: ShaderMaterial in [world.get("_truck_material"),world.get("_raider_material"),bridge.material_override]: # 车队三种表面。
		material.set_shader_parameter("run_enabled",true)
		_panels.append(material)
	_panels.append(world.get("_road_material") as ShaderMaterial)
	_showers=get_parent().get_node_or_null(^"CityRain")
	_fall.setup(world,_showers)
	_assemble_rig(space)
	add_child(_sound)
	_sound.setup(get_parent().get_node_or_null(^"MidnightCitySoundscape"))
	var glass_arc := QuadMesh.new() # 让实际发光面有连续曲率。
	glass_arc.size=Vector2(2.12,2.54)
	glass_arc.subdivide_width=18
	_hud_emitter.shader=preload("res://shaders/adventure/midnight_city/drift_dash.gdshader")
	_hud_emitter.render_priority=12
	_dash=MeshInstance3D.new()
	_dash.mesh=glass_arc
	_dash.rotation_degrees=Vector3(-24.,-9.,0.)
	_dash.material_override=_hud_emitter
	_dash.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(world.get("_truck") as MeshInstance3D).add_child(_dash)
	var snap := BackBufferCopy.new() # 获取三维镜头、演员和已有光学层的合成结果。
	snap.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(snap)
	var glass := ColorRect.new() # 只处理图像，不消费鼠标或键盘。
	glass.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_lens.shader=preload("res://shaders/adventure/midnight_city/drift_run.gdshader")
	_lens.set_shader_parameter("end_title",preload("res://assets/adventure/midnight_city/world3d/drift_signal.webp"))
	glass.material=_lens
	add_child(glass)
	glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_thunder=_voice(preload("res://assets/audio/sounds/thunder.ogg"),-13.,.79)
	_impact=_voice(preload("res://assets/adventure/midnight_city/cinema/drift_joint.ogg"),-14.,1.72)
	_alarm=_voice(preload("res://assets/audio/SFX/progress/siren.ogg"),-20.,.78)
	_prepare_crossing(space)


## 在 [param space] 的首帧提交一次相同的透明材质，避免雨夜投影与探空灯首次出画时集中准备绘制程序。
## 每个面的三枚顶点和属性完全重合，投影后面积为零，不产生颜色、深度或遮挡。首帧绘制后自动回收。
func _prepare_crossing(space: Node3D) -> void:
	var sky := ShaderMaterial.new() # 演出探空灯使用同一镜头参数，不挂接演出节点。
	sky.shader = preload("res://scripts/adventure/midnight_city/heart/sky_lights.gdshader")
	sky.set_shader_parameter(&"projection_data", _city.light_data_texture())
	sky.render_priority = -11
	var mesh := ImmediateMesh.new() # 所有材质共用同一实例，沿用普通空间网格的渲染路径。
	for material: ShaderMaterial in [sky, _signal, _projection]: # 仅包含旅途中延后出现的透明表面。
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
		for vertex: int in 3: # 法线和两组纹理坐标也保持相同，顶点变形不能展开三角形。
			mesh.surface_set_normal(Vector3.UP)
			mesh.surface_set_uv(Vector2.ZERO)
			mesh.surface_set_uv2(Vector2.ZERO)
			mesh.surface_add_vertex(Vector3.ZERO)
		mesh.surface_end()
	var first := MeshInstance3D.new() # 只在主镜头的当前城市空间内存活一帧。
	first.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	first.mesh = mesh
	first.position = Vector3(0.0, 0.0, -65.0)
	first.extra_cull_margin = 80.0
	space.add_child(first)
	RenderingServer.frame_post_draw.connect(first.queue_free, CONNECT_ONE_SHOT)


## 在 [param space] 中只构建一个批次。各圆台从下往上依次为散热座、发光环、透镜和水雾。
func _assemble_rig(space: Node3D) -> void:
	var surface:=SurfaceTool.new() # 固定精度足以覆盖近端三只透镜。
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for center: float in [-5.06,-.74,3.66]: # 投影头相对鲸体核心的偏移。
		for part: Vector4 in [Vector4(.51,.0,.64,.18),Vector4(.64,.18,.61,.26),Vector4(.61,.26,.38,.32),Vector4(.38,.32,.02,.39),Vector4(.29,.39,3.11,3.91)]: # 下半径、高度和上半径、高度。
			var kind:=1. if part.w>1. else (.5 if is_equal_approx(part.w,.26) or is_equal_approx(part.w,.39) else .0) # 分段材质编号。
			surface.set_color(Color(kind,.0,.0,1.))
			for step: int in range(48): # 方位角离散。
				for corner: int in [0,1,2,1,3,2]: # 四角组成一对扇面。
					var top:=corner>1 # 锥台的上沿。
					var u:=float(step+corner%2)/48. # 绕轴转角的比例。
					var r:=(part.z if top else part.x)*(.98 if top and part.w>1. else .667) # 对应截面半径。
					surface.set_uv(Vector2(u,1. if top else 0.))
					surface.add_vertex(Vector3(center+r*cos(TAU*u),part.w if top else part.y,.41*r*sin(TAU*u)))
	_signal.shader=preload("res://shaders/adventure/midnight_city/drift_projector.gdshader")
	_signal.render_priority=15
	_gantry.mesh=surface.commit()
	_gantry.material_override=_signal
	_gantry.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gantry.visible=false
	space.add_child(_gantry)


## [param clip] 的电平 [param db] 和音高 [param pitch] 只作用于返回的本地播放器。
func _voice(clip: AudioStream,db: float,pitch: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new() # 退出关卡自动释放。
	player.bus=&"SFX"
	player.stream=clip
	player.volume_db=db
	player.pitch_scale=pitch
	add_child(player)
	return player


## [param lane] 对应实际踏板，落地时刻 [param landed] 采集真实脚点 [param foot]。
func unlatch(lane: int,foot: Vector2,landed: bool) -> void:
	if not landed:
		_loads[lane]=0.
		return
	_feet[lane]=foot
	_splashes[lane]=0.
	_lens.set_shader_parameter("feet",_feet)
	if _cooldown<=0.:
		_impact.play()
		_cooldown=.18


## [param clock] 为环境时钟，返回两次变速叠加的倍率；不影响角色和攻击时钟。
func pace(clock: float) -> float:
	return 1.+.155*sin(TURN*clock+.2)+.081*sin(clock*TAU/5.-.57)


## [param raw] 源自阶段的天气采样，[param shelter] 是整车入洞比例。
## [param dt] 使用实际秒，[param reduced] 禁用放电，返回本帧天空补光。
func _storm(raw: Vector2,shelter: float,dt: float,reduced: bool) -> float:
	var amount := raw.x # 与关卡导演同步，干燥阶段不推进雨夜。
	if amount>.01:
		_storm_time+=dt
	else:
		_storm_time=0.
		_last_storm=-1
		_rumble=-1.
	var gust := .93+.086*sin(2.33*_storm_time)+.073*cos(_storm_time*.78) # 雨阵变密后仍能看见稀疏间隙。
	if _showers!=null:
		_showers.call(&"set_weather_strength",Vector2(amount*(1.-shelter*.984)*gust*1.27,raw.y*(1.-shelter*.56)))
	var epoch := floori((_storm_time+4.35)/10.76) # 分段雷暴。同一组云只发声一次。
	var age := fposmod(_storm_time+4.35,10.76) # 首次放电距离起雨六秒。
	if epoch!=_last_storm:
		_last_storm=epoch
		if epoch>0 and amount>.17:
			_rumble=.43
	if _rumble>0.:
		_rumble-=dt
		if _rumble<=0.:
			_thunder.volume_db=-13.-shelter*8.
			_thunder.play()
	if reduced or epoch==0:
		return 0.
	var impulse := exp(-age*5.3)+.49*exp(-absf(age-.29)*16.) # 一个宽主峰和短回击。
	return impulse*smoothstep(.14,.58,amount)*(1.-shelter*.94)


## 驱动 [param route] 米处的立体投影，[param clock] 是游动相位，[param rain] 控制出场。
## [param reduced] 关闭投影，返回鲸体反照的横向位置和强度。
func _crossing(route: float,clock: float,rain: float,reduced: bool) -> Vector2:
	var elapsed := wrapf(route-1518.,-900.,900.) # 雨幕出口上的航迹。
	var alpha := (1.-smoothstep(84.,138.,absf(elapsed)))*smoothstep(.23,.6,rain) # 横渡后分解成光点。
	_whale.visible=not reduced and alpha>.002
	_gantry.visible=_whale.visible
	if not _whale.visible:
		_city.set(&"convoy_beacon",Vector4.ZERO)
		return Vector2.ZERO
	_whale.position=Vector3(-elapsed*.186,4.67+.38*sin(clock*1.43),-65.65)
	_gantry.position=Vector3(_whale.position.x,1.054,-63.18)
	_signal.set_shader_parameter("signal_data",Vector2(clock,alpha))
	_city.set(&"convoy_beacon",Vector4(_gantry.position.x,2.51,_gantry.position.z,alpha))
	_whale.rotation=Vector3(-.245+.092*sin(clock*1.53),.13*cos(clock*.93),-.10+.089*sin(clock*1.7))
	_projection.set_shader_parameter("seconds",clock)
	_projection.set_shader_parameter("presence",alpha)
	return Vector2(_whale.position.x,alpha)


## [param battle] 只读取当局天气，[param meters] 为直至当前帧的累计行程。
## [param speed] 为实际米速，[param time] 与 [param dt] 是实际秒数和时间步，[param loss] 的负值表示正常驾驶。
## [param lane] 是失守行，[param reduced] 服从关卡原生特效开关。
func advance(battle: MainGameManager,meters: float,speed: float,time: float,dt: float,loss: float,lane: int,reduced: bool) -> void:
	var raw := Vector2.ZERO # 原生导演在选卡前可能尚未装配。
	if is_instance_valid(battle) and is_instance_valid(battle.background_manager) and is_instance_valid(battle.background_manager.weather):
		raw=battle.background_manager.weather.current_strength()
		if _showers==null and raw.x<=.0:
			var phase := AdventureSession.get_active_phase(battle.game_para) # 兼容未装配专属雨层和天气曲线的旧版关卡。
			if phase!=null and phase.kind==StagePhaseDefinition.Kind.NIGHTMARE and phase.weather_sequence==null:
				raw=Vector2(.10+.58*smoothstep(.0,14.,_storm_time),.0)
	if raw.x>0. and storm_crescendo>0.:
		raw.x=lerpf(raw.x,maxf(raw.x,.942),storm_crescendo)
	rainfall = raw.x
	var route := fposmod(meters,1800.) # 城区回卷，物理姿态不跨圈跳变。
	var entry := route-ENTRANCE # 入口相对车头的距离。
	var roof := smoothstep(-14.,13.,entry)*(1.-smoothstep(115.,143.,entry))*smoothstep(.09,.31,raw.x) # 跨洞口时雨声渐变。
	_tube.visible=raw.x>.09 and entry > -36. and entry<165.
	_tube.position.x=entry-128.
	var projection := _crossing(route,time,raw.x,reduced) # 全息鲸与雨雾共用的散射位置。
	var bolt := _storm(raw,roof,dt,reduced) # 城市雷暴照亮同一帧的车与路。
	var bank := .68*sin(time*TURN+.71)+.31*sin(time*1.26-.61) # 双向压弯。
	if reduced:
		bank=0.
	elif raw.x>.35:
		bolt=maxf(bolt,.63*exp(-absf(entry-144.)*.17))
	var motion := Vector4(meters,time,raw.x,roof) # 雨层、表面与车速共用数据。
	var alarm := Vector4(loss,lane,bolt,bank) # 方向和光照。
	_fall.advance(motion,speed,entry,projection,bolt,reduced)
	_sound.advance(motion,speed,projection,loss,dt)
	_dash.visible=not reduced and loss<.39
	if _dash.visible:
		var damper:=fposmod(meters+12.4+21.,42.) # 与主机盖同一轮轴的运动。
		var lift:=sin(damper*1.08)*exp(-damper*.244)*.061 # 舱盖法线偏移。
		_dash.position=Vector3(-11.36,4.69+lift-bank*.041,-3.47)
		_hud_emitter.set_shader_parameter("meter",Vector3(roundf(speed*3.6),time,loss))
	var locks := Vector4.ZERO # 各行弹簧门的当前负荷。
	_cooldown-=dt
	for i: int in range(Deck.ROWS): # 同一实际跨桥动作发出一次机械撞击。
		var last := _loads[i] # 战斗秒数对齐原生步态。
		if loss<0.:
			_loads[i]=minf(2.,last+dt*Engine.time_scale)
			_splashes[i]=minf(2.,_splashes[i]+dt*Engine.time_scale)
		locks[i]=1.-smoothstep(.54,1.1,_loads[i])
	if loss>=0. and not _braking:
		_braking=true
		_alarm.play()
	if loss>.28 and _alarm.playing:
		_alarm.volume_db=-20.-smoothstep(.28,.62,loss)*45.
		if loss>.62:
			_alarm.stop()
	for mat: ShaderMaterial in _panels: # 驾驶室、后车、桥、路。
		mat.set_shader_parameter("run_drive",motion)
		mat.set_shader_parameter("run_alarm",alarm)
		mat.set_shader_parameter("run_emitter",projection)
		if mat!=_panels[-1]:
			mat.set_shader_parameter("run_lanes",locks)
	visible=not reduced or loss>=0.
	if visible:
		_lens.set_shader_parameter("drive",motion)
		_lens.set_shader_parameter("alarm",alarm)
		_lens.set_shader_parameter("quiet",reduced)
		_lens.set_shader_parameter("shock",_splashes)
		_lens.set_shader_parameter("breach",Deck.project(Deck.local_to_world(Vector2(Deck.CONTROL_X,Deck.lane_local_z(lane))))/Deck.VIEW)
