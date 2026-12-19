## 不日城正式战斗的演出总控。三维城市只负责表现，原生棋盘、伤害、
## 选卡、Boss 遭遇和战斗实体均不改变。
extends Node2D

const CityWorld = preload("res://scripts/adventure/midnight_city/city_world_3d.gd")
const NewsDirector = preload("res://scripts/adventure/midnight_city/city_news_director.gd")
const NewsFeed = preload("res://scripts/adventure/midnight_city/city_world_news_feed.gd")
const Deck := preload("res://scripts/adventure/midnight_city/city_deck_geometry.gd")
var _deck:=Deck.bounds()
const ActorLight := preload("res://scripts/adventure/midnight_city/city_actor_light.gd")
const BEAM := preload("res://shaders/adventure/midnight_city/world3d_beam.gdshader")

@export_range(180.0,640.0) var travel_speed: float = 420.0
@export var art_preview_mode: bool = false
var _distance: float = 0.0
var _showtime: float = 0.0
var _city_time: float = 0.0
var _preview_directed: bool = false
var _news_started: bool = false
var _reduced: bool = false
var _battle: MainGameManager
var _bound: bool = false
## 新闻调度器，挂接前才创建，进场中断时没有游离节点。
var _director: NewsDirector
## 当前场景入树后立即挂接，随关卡一起释放。
var _world: CityWorld
## 新闻画面，挂接前才创建，进场中断时没有游离节点。
var _broadcast: NewsFeed
var _helicopter := Vector2(1720,495)
## 真实环轨、全城转播和阶段调色只在本关创建。
const Airwatch := preload("heart/airwatch.gd")
## 高空环轨，挂接前才创建，进场中断时没有游离节点。
var _air: Airwatch
## 广告画源在 Boss 离场时归还。
var _relay := preload("heart/heart_relay.gd").new()
## 红光、白幕或收灯、机灯功率、向演员聚焦权重。
var heart_light := Vector4(0.,0.,1.,0.)
## 机灯焦点接收凌空高度和跪地姿势。
var heart_focus := Vector2.ZERO
## 起雨后独立计时，每个巡航周期只经过一圈。
var _patrol := 0.
## 空中累计航时，离开时不回绕。
var _flight_age: float = 0.0
var _flight_strength: float = 0.0
var _lamp_strength: float = 0.0
var _rotor_phase: float = 0.0
var _overhead_source := Vector2(1740,-215)
## 旋翼下洗的脚本，实例由当前场景接管。
const Downwash := preload("res://scripts/adventure/midnight_city/city_downwash.gd")
## 旋翼下洗，挂接前才创建，进场中断时没有游离节点。
var _downwash: Downwash
## 城市雨幕的脚本，实例由当前场景接管。
const CityRain := preload("res://scripts/adventure/midnight_city/city_rain.gd")
## 城市雨幕，挂接前才创建，进场中断时没有游离节点。
var _rain: CityRain
var _rain_state := Vector2.ZERO
## 直升机声源的脚本，实例由当前场景接管。
const RotorAudio := preload("res://scripts/adventure/midnight_city/city_rotor_audio.gd")
## 直升机声源，挂接前才创建，进场中断时没有游离节点。
var _rotor_audio: RotorAudio
## 环境声场的脚本，实例由当前场景接管。
const Soundscape := preload("res://scripts/adventure/midnight_city/city_soundscape.gd")
## 环境声场，挂接前才创建，进场中断时没有游离节点。
var _soundscape: Soundscape
var _spot_target := _deck.get_center()
var _duke: WeakRef
var _beam: Polygon2D
var _optical_layer: CanvasLayer
var _actor_light := ActorLight.new()
## 接驳使用原生战斗秒数，快进和波次暂停必须与首波保持一致。
var _boarding_time: float=0.0
## 从实际波次配置读取的开场保护时长。
var _opening_seconds: float=25.0
## 首波开始后保持桥面连接，直到退出战场。
var _boarding_ready: bool=false
## 负值表示未失守，0..1 为暂停期间的机械失守时间轴。
var _failure_progress: float=-1.0
## 触发失守的实际行，只用于控制舱局部红灯。
var _failure_lane: int=0
## 轿车入场独立于白爵士在桥上的原生身体与受击位置。
var _boss_car_age: float=-1.0
## 城市速度、车组机械、暴雨和失守镜头。
const CityRun := preload("res://scripts/adventure/midnight_city/city_run.gd")
## 追逐表现，挂接前才创建，进场中断时没有游离节点。
var _run: CityRun
## 景深层的脚本，实例由当前场景接管。
const DepthPresentation := preload("res://scripts/adventure/midnight_city/city_depth_presentation.gd")
## 景深层，挂接前才创建，进场中断时没有游离节点。
var _depth: DepthPresentation

## 先挂接世界节点。正式转场由父场景在原揭幕屏障内完成剩余装配。
func _ready() -> void:
	process_mode=Node.PROCESS_MODE_PAUSABLE
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_to_group(&"midnight_city_environment")
	_battle=get_parent().get_parent() as MainGameManager
	_world = CityWorld.new()
	# 在首次入树和分帧装配前沿用玩家设置，挂接演出时再同步装配期间的变更。
	if is_instance_valid(Global.config_service):
		_world.set_reduced(Global.config_service.optional_rendering_disabled)
	_world.build_on_ready = art_preview_mode or _battle == null or not _battle.has_meta(&"prepared_resources") \
			or DisplayServer.get_name() == "headless"
	_world.name="PhysicalWorld"
	_world.z_index=-20
	add_child(_world)
	if _world.build_on_ready:
		_attach_presentation()
	else:
		set_process(false) # 幕后搭建时不推进演出和车程。

## 由战斗入口在原生选卡初始化前调用。美术预览与直入已同步完成，装配途中退出则返回 false。
func prepare_for_selection() -> bool:
	if _world.build_on_ready:
		return true
	if not await _world.build_environment(_battle):
		return false
	_attach_presentation()
	set_process(true)
	return true

## 依赖物理世界的声场、镜头、天气和追逐只在模型就绪后接入。
func _attach_presentation() -> void:
	_actor_light.configure(_world)
	_depth = DepthPresentation.new()
	_depth.name="MidnightDepthPresentation"
	add_child(_depth)
	_director = NewsDirector.new()
	add_child(_director)
	_director.first_contact.connect(_on_first_contact)
	_make_light()
	_make_battle_optics()
	_rain = CityRain.new()
	_rain.name="CityRain"
	add_child(_rain)
	_rain.setup(_world,_optical_layer.get_node("OpticalFinish").material as ShaderMaterial)
	_rain.set_weather_strength(_rain_state)
	_downwash = Downwash.new()
	_downwash.z_index=5
	add_child(_downwash)
	_downwash.bind_light_field(_world.road_field_texture(),_world.light_data_texture())
	_rotor_audio = RotorAudio.new()
	_rotor_audio.name="OverheadRotorAudio"
	add_child(_rotor_audio)
	_soundscape = Soundscape.new()
	_soundscape.name="MidnightCitySoundscape"
	add_child(_soundscape)
	_soundscape.configure(_world)
	_broadcast = NewsFeed.new()
	_broadcast.name="PhysicalNewsFeed"
	add_child(_broadcast)
	_run = CityRun.new()
	_run.name="MidnightRun"
	add_child(_run)
	_run.setup(_world)
	_air = Airwatch.new()
	_air.setup(_world)
	_relay.setup(_world)
	_depth.boarding.connect(_run.unlatch)
	if is_instance_valid(Global.config_service):
		Global.config_service.optional_rendering_changed.connect(_on_rendering_changed)
		_reduced=Global.config_service.optional_rendering_disabled
	_on_rendering_changed(_reduced)
	_update_presentation(0.0)

func _make_light() -> void:
	var light_canvas := CanvasLayer.new()
	light_canvas.name="MidnightLocalLight"
	light_canvas.layer=2
	light_canvas.follow_viewport_enabled=true
	add_child(light_canvas)
	_beam=Polygon2D.new()
	var material := ShaderMaterial.new()
	material.shader=BEAM
	_beam.material=material
	light_canvas.add_child(_beam)
## Capture only the composed game world; card slots start at layer 8.
## Explicit copy avoids reusing the earlier near-occlusion backbuffer.
func _make_battle_optics() -> void:
	_optical_layer=CanvasLayer.new()
	_optical_layer.name="MidnightBattleOptics"
	_optical_layer.layer=7
	add_child(_optical_layer)
	var back := BackBufferCopy.new()
	back.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT
	_optical_layer.add_child(back)
	var rect := ColorRect.new()
	rect.name="OpticalFinish"
	rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader=preload("res://shaders/adventure/midnight_city/world3d_battle_optics.gdshader")
	rect.material=material
	_optical_layer.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _on_rendering_changed(disabled: bool) -> void:
	_reduced=disabled
	_world.set_reduced(disabled)
	_optical_layer.visible=not disabled
	_downwash.visible=not disabled
	_rain.set_reduced(disabled)
	_broadcast.set_reduced(disabled)
	_refresh_lamp()
	_actor_light.set_reduced(disabled)
	_actor_light.advance(1.0/30.0)

## 艺术定位接口仅供录制起始画面；实际关卡只连续推进路线。
func set_preview_time(seconds: float) -> void:
	_preview_directed=true
	_showtime=maxf(seconds,0.0)
	_city_time=maxf(seconds,0.0)
	_flight_age=maxf(0.0,_showtime-27.0)
	_update_presentation(0.0)

func set_preview_distance(distance: float) -> void:
	_distance=maxf(distance,0.0)
	_update_presentation(0.0)

func get_showtime() -> float:
	return _showtime

func _process(delta: float) -> void:
	var seconds := minf(delta/maxf(Engine.time_scale,0.001),0.10)
	if not _bound and is_instance_valid(_battle) and not art_preview_mode:
		_bind_battle()
	_advance_convoy(delta,seconds)
	if _preview_directed or art_preview_mode or (_bound and _battle.zombie_manager.is_game_running()):
		_showtime+=seconds
	_city_time+=seconds
	_distance+=_convoy_speed()*seconds
	_update_presentation(seconds)
	_actor_light.advance(seconds)

func _update_presentation(seconds: float) -> void:
	_world.set_speed(_convoy_speed())
	_world.set_city_clock(_city_time)
	_world.set_travel(_distance)
	_director.advance(seconds,_distance/travel_speed,_deck)
	var on_air := _news_started or _preview_directed
	var boss: Node2D = _duke.get_ref() as Node2D if _duke!=null else null
	_update_overflight(seconds,is_instance_valid(boss))
	_world.set_boss_convoy(_boss_car_age,is_instance_valid(boss))
	_broadcast.set_capture_rect(_director.capture_rect)
	_broadcast.set_screen_rects(_world.get_hero_screens())
	_broadcast.citywide = is_instance_valid(boss)
	_broadcast.set_live(_broadcast.citywide or (on_air and _showtime>=38.0))
	_world.set_news_frame(_broadcast.get_frame_texture(),_broadcast.get_previous_frame_texture(),_broadcast.get_frame_blend())
	_run.advance(_battle,_distance/CityWorld.ROUTE_PIXELS_PER_M,_convoy_speed()/CityWorld.ROUTE_PIXELS_PER_M,_city_time,seconds,_failure_progress,_failure_lane,_reduced)
	_relay.advance(_broadcast.get_frame_texture(),Vector4(_run.rainfall,float(_broadcast.citywide),heart_light.x,heart_light.y),_city_time)
	_world.advance_lighting()
	_rain.advance(seconds,_convoy_speed(),_distance,_helicopter,_flight_strength,_spot_target,_overhead_source,_lamp_strength)
	_soundscape.advance(seconds,_convoy_speed())
	_refresh_lamp()

func _update_overflight(seconds: float,present: bool) -> void:
	if _run.rainfall>.015:
		_patrol+=seconds
	else:
		_patrol=0.
	var cycle := fposmod(_patrol,49.) # 暴雨中每隔一段时间抵近一次。
	var passing := smoothstep(.45,2.65,cycle)*(1.-smoothstep(11.6,15.,cycle)) # 一圈后离场。
	var desired := heart_light.z if present else passing # 都市之心在场全程跟拍。
	_flight_strength=move_toward(_flight_strength,desired,1.48*seconds)
	if _flight_strength>.001:
		_flight_age+=seconds
	_air.fly(_flight_age,_flight_strength,_reduced,heart_light.y)
	_run.storm_crescendo=heart_light.x
	_helicopter=_air.footprint
	_rotor_phase=fposmod(_flight_age*34.1,TAU)
	_overhead_source=_air.source
	_lamp_strength=(maxf(.86,_flight_strength) if present else .78*_flight_strength)*heart_light.z
	var aim := _director.spot_position # 探照灯始终跟随真实战斗事件，只有转场和告别时全部交给爵士。
	if present:
		aim=aim.lerp(heart_focus,heart_light.w)
	_spot_target=aim
	_rotor_audio.set_flight(_helicopter,_flight_strength,seconds)
	if not _reduced:
		_downwash.set_wind(_helicopter,_flight_strength,_distance,_spot_target,_overhead_source,_lamp_strength,_rain.surface_wetness())
	_world.set_overflight(_helicopter,_flight_strength if not _reduced else 0.0,_rotor_phase,_spot_target,_lamp_strength if not _reduced else 0.0,_overhead_source)

## [param strength] 是原生天气导演的当前样本；不创建第二条阶段时间轴。
func set_weather_strength(strength: Vector2) -> void:
	_rain_state=strength
	if _rain != null:
		_rain.set_weather_strength(strength)

func _refresh_lamp() -> void:
	var active := not _reduced and _lamp_strength>0.02
	_beam.visible=active
	if not active:
		return
	var head := _overhead_source
	var axis := (_spot_target-head).normalized()
	var normal := axis.orthogonal()
	var end := _spot_target+axis*30.0
	_beam.polygon=PackedVector2Array([head-normal*4.0,head+normal*4.0,end+normal*98.0,end-normal*98.0])
	var material := _beam.material as ShaderMaterial
	material.set_shader_parameter("head",head)
	material.set_shader_parameter("target",end)
	material.set_shader_parameter("light_strength",_lamp_strength)
	material.set_shader_parameter("wind_time",_flight_age)
	var bridge := _world.get_bridge_rect()
	material.set_shader_parameter("bridge_rect",Vector4(bridge.position.x,bridge.position.y,bridge.size.x,bridge.size.y))

func _bind_battle() -> void:
	if _battle.board==null or not _battle.board.configured or not is_instance_valid(_battle.zombie_manager) or not is_instance_valid(_battle.zombie_manager.zombie_wave_manager):
		return
	_bound=true
	var profile := _battle.zombie_manager.zombie_wave_manager.zombie_wave_create_manager.adventure_wave_profile # 与首波使用同一份配置。
	if profile!=null:
		_opening_seconds=profile.classic_opening_seconds if profile.classic_opening_protection else 0.0
	_battle.zombie_manager.zombie_wave_manager.adventure_battle_started.connect(_on_boarding_ready)
	_depth.configure(_battle)
	for cell: Variant in _battle.board.cells():
		cell.signal_plant_create.connect(_on_plant)
		_on_plant(cell)
	_battle.zombie_manager.signal_zombie_created.connect(_watch)
	_battle.zombie_manager.zombie_wave_manager.adventure_wave_started.connect(_on_wave)
	_battle.zombie_manager.boss_member_registered.connect(_on_boss)
	for zombie: Variant in _battle.zombie_manager.all_zombies_1d:
		_watch(zombie)
	for boss: Variant in _battle.zombie_manager.get_living_bosses():
		_on_boss(boss)

func _on_plant(cell: Variant,plant_type: int = -1) -> void:
	for plant: Variant in cell.living_plants(true):
		_watch(plant)
	if plant_type>=0:
		_director.planted(cell.get_spawn_global_position())

func _watch(actor: Variant) -> void:
	if is_instance_valid(actor) and _actor_light.register(actor as Character000Base):
		_depth.register_entity(actor)
		_director.watch_actor(actor)

func _on_first_contact() -> void:
	if _bound and not _news_started and not _preview_directed:
		_news_started=true
		_showtime=27.0

func _on_wave(number: int) -> void:
	_on_boarding_ready()
	if number>=8 and not _news_started:
		_showtime=27.0
		_news_started=true

func _on_boss(boss: Variant) -> void:
	if is_instance_valid(boss):
		_duke=weakref(boss)
		_boss_car_age=0.0
		_on_boarding_ready()
		_news_started=true
		_showtime=maxf(_showtime,62.0)
		_watch(boss)
		_director.boss_arrived(boss)


## [param game_delta] 跟随战斗倍率；[param seconds] 仅用于真实秒数的城市演出。
func _advance_convoy(game_delta: float,seconds: float) -> void:
	if _boss_car_age>=0.0:
		_boss_car_age+=seconds
	if art_preview_mode or _preview_directed:
		_boarding_ready=true
	elif _bound and not _boarding_ready and _failure_progress<0.0:
		var waves := _battle.zombie_manager.zombie_wave_manager # 首波暂停仍由原生管理器持有。
		if not waves.is_advancement_suspended:
			_boarding_time+=game_delta
		if waves.curr_wave>=0:
			_boarding_ready=true
	var fraction := 1.0 if _boarding_ready else clampf(_boarding_time/maxf(_opening_seconds,0.001),0.0,1.0) # 首波前留出接桥余量。
	var approach := smoothstep(0.12,0.58,fraction) # 预览乘员与真实敌车共用位姿。
	_world.set_boarding(approach,smoothstep(0.58,0.76,fraction))
	_arrange_preview_passengers(approach)
	if _failure_progress>=0.0:
		_world.set_convoy_failure(_failure_progress,_failure_lane)

## [param approach] 与三维追击车同步；只搬移 IsShow 预览，不触碰战斗僵尸。
func _arrange_preview_passengers(approach: float) -> void:
	if not _bound or _battle.main_game_progress!=MainGameManager.E_MainGameProgress.CHOOSE_CARD:
		return
	var previews := _battle.zombie_manager.zombie_show_in_start.show_zombies_array # 原生准备阶段展示列表。
	for index: int in range(previews.size()): # 少量展示乘员，每种仍来自原关卡配置。
		var actor: Zombie000Base=previews[index] # 仅用于选卡画面的展示实体。
		if not is_instance_valid(actor):
			continue
		var row := index%Deck.ROWS # 按四条真实甲板路径排列。
		var local_x := Deck.RAIDER_FRONT_X+24.0*(1.0-approach)+0.9+float(index/Deck.ROWS)*1.25 # 与敌车相同的接近位移。
		actor.global_position=Deck.project(Deck.local_to_world(Vector2(local_x,Deck.lane_local_z(row))))
		_actor_light.register(actor)
		_depth.register_entity(actor)

## 首波接纳时保证甲板已连通，不修改或延迟原生出怪。
func _on_boarding_ready() -> void:
	_boarding_ready=true
	_world.set_boarding(1.0,1.0)

## 返回路面、车轮、光学拖影和声场共同使用的速度。
func _convoy_speed() -> float:
	var cruise := travel_speed*_run.pace(_city_time) # 速度只进入景物、风场与轮迹。
	return cruise*lerpf(1.,.085,smoothstep(.024,.71,_failure_progress)) if _failure_progress>=0. else cruise

## [param progress] 为失败时间轴；[param lane] 只选失守控制端，不触碰胜负。
func set_convoy_failure(progress: float,lane: int) -> void:
	_failure_progress=clampf(progress,0.0,1.0)
	_failure_lane=clampi(lane,0,Deck.ROWS-1)
	# 只有环境继续减速；战斗实体保持基类 GameOver 暂停。
	process_mode=Node.PROCESS_MODE_ALWAYS
	_world.process_mode=Node.PROCESS_MODE_ALWAYS
	_world.set_convoy_failure(_failure_progress,_failure_lane)

func _exit_tree() -> void:
	_relay.release()
	if _actor_light!=null:
		_actor_light.release()
	if is_instance_valid(_world) and _world.is_inside_tree():
		_world.set_news_frame(null)
