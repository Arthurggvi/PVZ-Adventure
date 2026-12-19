extends Node
## 统一驱动盘面、闪光、光痕、照明与冲击；仅接收真实冒险阶段旗帜信号。
@onready var _game: MainGameManager = get_parent()
@onready var _renderer = _game.get_node("CanvasLayerBG/BoardArt")
var _phase: StagePhaseDefinition
var _elapsed := 0.0
var _event_at := 3.6
## 终场租约切断原生炉膛的周期喷发，结算界面停留多久都不会重新打亮桥面。
var terminal_outage: bool = false
## 压轴约翰借用炉火时钟的导演。收束时暂停随机喷发，交还后按原相位继续。
var charge_owner: Node
var _strength := 1.0
var _hit := false
var _nightmare := false
var _target := 0.0
var _failure := 0.0
var _collapse_at := Vector2(-1.0,-1.0)
var _flags: Array[int] = []
## 场景独占的混音器，音效随同一事件时钟推进。
const FurnaceAudio := preload("res://scripts/adventure/john_furnace/furnace_audio.gd")
var _audio: FurnaceAudio
var _camera: MainGameCamera
var _quality := false
var _john_visual_owner:=0 # 只保存当前约翰的视觉光源身份。
## 本场活体光照、余烬与热流。
const ActorLight := preload("res://scripts/adventure/john_furnace/furnace_actor_light.gd")
## 实际战斗动作的局部反馈。
const ContactFX := preload("res://scripts/adventure/john_furnace/furnace_contact_fx.gd")
## 死亡后的纯视觉跌落代理。
const FallFX := preload("res://scripts/adventure/john_furnace/furnace_fall.gd")
## HUD边缘光学余辉。
const HudFX := preload("res://scripts/adventure/john_furnace/furnace_hud.gd")
var _actors: ActorLight # 活体共享材质。
var _contact: ContactFX # 有限池局部接触。
var _fall: FallFX # 有限池死亡代理。
var _hud: HudFX # 单一HUD覆盖层。
## 少量沿实际流场采样的表面余烬。
const EmberFX := preload("res://scripts/adventure/john_furnace/furnace_ember_contact.gd")
var _embers: EmberFX # 真实精灵接触池。
## 多角色共享的有限技能光；不占用约翰旧视觉源字段。
const SkillLights := preload("res://scripts/adventure/john_furnace/furnace_skill_lights.gd")
## 本场独占租约池，退出时随导演自动归还。
var _skill_lights: SkillLights
## 显式命令行开关才创建的有界CPU仪表。
const CPUProfile := preload("res://scripts/adventure/john_furnace/furnace_cpu_profile.gd")
## 本场统计随导演释放；默认关闭时为空。
var _cpu_profile: CPUProfile
const BossWarm=preload("res://scripts/adventure/john_furnace/furnace_boss_warm.gd")
var _boss_warm:BossWarm
var _bound:bool=false

func is_boss_visual_ready()->bool:
	return _bound and (not is_instance_valid(_boss_warm) or _boss_warm.ready_to_reveal)
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_process(false)
	call_deferred("_bind")
func _bind() -> void:
	if "--profile-furnace" in OS.get_cmdline_user_args():
		_cpu_profile = CPUProfile.new()
		add_child(_cpu_profile)
		_cpu_profile.configure_pipeline(_renderer._pool, _renderer._samples, _renderer._base_count, _renderer.target_bytes())
	_renderer.set("_profile", _cpu_profile)
	_camera = _game.get_node("Camera2D")
	_quality = Global.config_service.optional_rendering_disabled
	_game.zombie_manager.zombie_wave_manager.adventure_wave_started.connect(_on_wave_started)
	_audio = FurnaceAudio.new()
	add_child(_audio)
	_audio.configure(_game)
	# 独立画布位于主背景与所有战斗单位之间。
	var world_fx := CanvasLayer.new() # 无屏幕拷贝的本场表现层。
	world_fx.layer = -9
	world_fx.follow_viewport_enabled = true
	_game.add_child(world_fx)
	_contact = ContactFX.new()
	world_fx.add_child(_contact)
	_contact.configure(_quality or OS.has_feature("mobile"))
	_contact.contact_audio.connect(_audio.on_contact)
	_fall = FallFX.new()
	world_fx.add_child(_fall)
	_fall.configure(_renderer.platform_texture)
	_actors = ActorLight.new()
	add_child(_actors)
	_actors.set("_profile", _cpu_profile)
	_actors.configure(_game,_renderer._disk.get_texture(),_contact,_fall,_quality or OS.has_feature("mobile"))
	_skill_lights = SkillLights.new()
	add_child(_skill_lights)
	_skill_lights.configure(_renderer._composite, _actors._materials)
	var near_fx := CanvasLayer.new() # 近景接触需在身体前方，而非场景底图。
	near_fx.layer = 2
	near_fx.follow_viewport_enabled = true
	_game.add_child(near_fx)
	_embers = EmberFX.new()
	near_fx.add_child(_embers)
	_embers.set("_profile", _cpu_profile)
	_embers.configure(_renderer.orbit_lens,_contact._glow,_quality or OS.has_feature("mobile"))
	_hud = HudFX.new()
	_game.add_child(_hud)
	_hud.configure(_game,_quality)
	_sync_phase();_bound=true
	set_process(true)
func _sync_phase() -> void:
	var phase := AdventureSession.get_active_phase(_game.game_para)
	if phase == _phase:
		return
	_phase = phase
	# Direct scene entry (including local tests) does not use the loading curtain.
	# Use the same bounded battle lease as the normal transition.
	if is_instance_valid(_boss_warm):
		remove_child(_boss_warm);_boss_warm.queue_free();_boss_warm=null
	if not BossWarm.paths(phase).is_empty():
		_boss_warm=BossWarm.new();_boss_warm.name="BossRootWarm";add_child(_boss_warm);_boss_warm.begin(_game,phase)
	_nightmare = phase != null and phase.kind == StagePhaseDefinition.Kind.NIGHTMARE
	_flags.clear() # 无波次独立遭遇仍需完成全部原生环境初始化。
	if phase != null and phase.wave_profile != null:
		_flags.assign(phase.wave_profile.flag_wave_numbers())
	_elapsed = 0.0
	_target = 0.0
	_failure = 0.0
	_collapse_at = Vector2(-1.0,-1.0)
	_event_at = 3.6
	_strength = 1.08 if _nightmare else 1.0
	_hit = false
	_renderer.reset_clock()
	if is_instance_valid(_actors):
		_actors.reset()
		_contact.reset()
		_fall.reset()
		_embers.reset()
		_audio.reset()
func _on_wave_started(wave: int) -> void:
	_sync_phase()
	if not _nightmare:
		return
	var idx := _flags.find(wave)
	if idx < 0:
		return
	var next := float(idx+1)/float(maxi(1,_flags.size()))
	if next <= _target:
		return
	_target = next
	if _target >= 0.6 and _collapse_at.x < 0.0:
		_collapse_at.x = _elapsed+0.32
	if _target >= 0.8 and _collapse_at.y < 0.0:
		_collapse_at.y = _elapsed+0.55
	_event_at = _elapsed+1.15
	_strength = lerpf(1.08,1.58,_target)
	_hit = false
func _process(delta: float) -> void:
	_sync_phase()
	_elapsed += delta
	_failure = move_toward(_failure,_target,delta*0.32)
	# 断电后使用有限的无光相位，避免长时间停留触发喷发或向着色器传入无穷大。
	var gathering := is_instance_valid(charge_owner) # 普通场景喷发不能盖过三次可听可见的真实进料。
	if gathering:
		_event_at += delta
	var q := -12.0 if terminal_outage or gathering else _elapsed-_event_at
	if q > 5.2:
		_event_at = _elapsed+(5.8 if _nightmare else 9.2)
		_strength = lerpf(1.08,1.58,_target) if _nightmare else 1.0
		_hit = false
		q = _elapsed-_event_at
	var flash := _strength*exp(-0.5*pow((q+0.025)/0.135,2.0))
	var after := _strength*smoothstep(0.02,0.25,q)*exp(-maxf(q,0.0)/0.86)
	var speed := 1.0+(2.25 if _nightmare else 1.55)*exp(-0.5*pow((q-0.06)/0.66,2.0))
	var density := 1.0+(1.75 if _nightmare else 1.05)*exp(-0.5*pow((q-0.08)/0.95,2.0))
	if q >= 0.0 and not _hit:
		_hit = true
		if not _quality:
			_camera.shake_once(Vector2(5.5,3.2)*_strength,0.55,6.5)
		_audio.on_flash(_strength)
	if _quality:
		flash *= 0.62
	var f := _failure
	var levels := Vector4(smoothstep(0.0,0.25,f),smoothstep(0.25,0.50,f),smoothstep(0.50,0.75,f),smoothstep(0.75,1.0,f))
	# 镜头震动与光场共用坐标，余辉不随实体位置移动。
	var shift := _camera.offset/Vector2(1500.0,750.0)
	var collapse_age := Vector2(_elapsed-_collapse_at.x if _collapse_at.x >= 0.0 else -1.0,_elapsed-_collapse_at.y if _collapse_at.y >= 0.0 else -1.0)
	_audio.advance(delta,q,_strength,flash,after,_failure,speed)
	var lease: Node = _game.get_node_or_null("FurnaceCinematicPause")
	_renderer.cinematic_budget = is_instance_valid(lease) and lease.is_active()
	_renderer.advance(_elapsed,q,_strength,flash,after,levels,speed,density,delta,shift,collapse_age)
	_actors.advance(delta,_elapsed,q,flash,after,_failure,density)
	_contact.advance(delta)
	if _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
		_embers.advance(delta,speed,density,_actors._actors)
	_fall.advance(delta,_failure)
	_hud.advance(q,flash,after,_failure)
## 角色采样已经存在的低分辨率盘面光场，不额外建立缓冲。
func john_disk_texture()->Texture2D:
	return _renderer._disk.get_texture() if is_instance_valid(_renderer) and is_instance_valid(_renderer._disk) else null
## 返回本场独占环境音总线，Boss避让只租用附加效果，不接管炉膛声的播放和滑杆。
func boss_environment_audio_bus() -> StringName:
	return _audio.bus_name() if is_instance_valid(_audio) else &""
## [param owner_id] 当前视觉源实例；所有参数只驱动场景颜色和接触阴影。
func set_john_visual(owner_id:int,feet:Vector4,contact:float,light:Vector4,wake:Vector2,shock:Vector4)->void:
	_john_visual_owner=owner_id
	if is_instance_valid(_renderer):_renderer.set_john_visual(feet,contact,light,wake,shock)
	if is_instance_valid(_actors):_actors.set_john_visual(light,wake,shock)
## 仅清除退出的视觉源，不污染其它角色的状态。
func clear_john_visual(owner_id:int)->void:
	if owner_id!=_john_visual_owner:return
	set_john_visual(0,Vector4(-10000.,-10000.,-10000.,-10000.),0.,Vector4(-10000.,-10000.,0.,0.),Vector2.ZERO,Vector4(-10000.,-10000.,-1.,0.))
## [param owner_id] 为本场角色实例；[param sources] 为世界位置、半径、增益，最多四源。
## [param strain] 只控制局部场压；[param color] 默认银蓝，也可供其它角色使用独立色。
func set_skill_lights(owner_id: int, sources: Array[Vector4], strain: float = 0.0, color: Color = Color(0.25, 0.7, 1.0)) -> void:
	if is_instance_valid(_skill_lights):
		_skill_lights.set_sources(owner_id, sources, strain, color)

## [param owner_id] 仅归还该角色的技能光，不改变约翰原通道或其它角色的租约。
func clear_skill_lights(owner_id: int) -> void:
	if is_instance_valid(_skill_lights):
		_skill_lights.clear_sources(owner_id)

## 返回本场CPU采样供验收JSON保存；关闭时无仪表、无采样分配。
func furnace_cpu_profile_report() -> Dictionary:
	return _cpu_profile.export_report() if is_instance_valid(_cpu_profile) else {"enabled": false}

## [param receiver]拥有现存[param materials]；排除[param source_owner_id]防止本体自光结算两次。
func register_skill_light_receiver(receiver: Node, materials: Array[ShaderMaterial], source_owner_id: int = 0) -> void:
	if is_instance_valid(_skill_lights): _skill_lights.register_receiver(receiver, materials, source_owner_id)

## [param receiver_id]只注销当前材料组，不能清除同场另一Boss或其它姿态的接收者。
func unregister_skill_light_receiver(receiver_id: int) -> void:
	if is_instance_valid(_skill_lights): _skill_lights.unregister_receiver(receiver_id)
