## 约翰纯表现控制器。外部手动请求动作；不处理血量、伤害、索敌、波次。
extends Node2D
## [param action] 已接纳并开始播放的动作名。
signal action_started(action: StringName)
## [param action] 已越过的关键事件名，供实机验收和外部表现订阅。
signal action_cue(action: StringName)
## [param action] 已完成并恢复待机的动作名。
signal action_finished(action: StringName)
## 准备失败与完整动作结束分别通知调度。
signal action_failed(action: StringName)
## 原动作采样前发布，真实瞬移在同帧姿态和光效前完成。
signal action_sampling(action: StringName, time: float)
## 原动作姿态和时钟采样后发布；弹幕战斗可在飞行几何与环境光更新前登记命中。
signal action_sampled(action: StringName, time: float)
## 主动取消或死亡，不冒充完整动作结束。
signal action_cancelled(action: StringName)
## 只改变资源准备位置的有限生命周期。
const Lifecycle = preload("res://scripts/character/zombie_boss/john/john_action_lifecycle.gd")
## 原待机公式与原音轨的已准备资源消费。
const Idle = preload("res://scripts/character/zombie_boss/john/john_idle_playback.gd")
## 当前本体唯一资源生命周期。
var _lifecycle: Lifecycle = Lifecycle.new()
## Keep the raw entry resources until both native batch requests have been accepted.
var _warm_entry:Array[Resource]=[]
## 同步伤害可取消原动作，代号防止继续访问已释放特效。
var _generation: int = 0
## 新旧动作解耦，保留原有两招的表现和时钟。
const Extended:=preload("res://scripts/character/zombie_boss/john/extended_actions.gd")
## 原有瞬移践踏与恒星坍缩的无图像驱动。
const Legacy:=preload("res://scripts/character/zombie_boss/john/legacy_actions.gd")
## 原有动作的单网格数值轨播放器。
const MeshPose := preload("res://scripts/character/zombie_boss/john/mesh_pose.gd")
## 恒星起手与复位的原画遮挡过渡。
const Transition := preload("res://scripts/character/zombie_boss/john/pose_transition.gd")
## 既有动作时长及恒星姿态的精确交接。
const StellarPose := preload("res://scripts/character/zombie_boss/john/stellar_pose_driver.gd")
## 旧动作与熔炉场景共享的视觉光源桥。
const FurnaceLink := preload("res://scripts/character/zombie_boss/john/furnace_link.gd")
## 旧技能的局部程序化能量绘制。
const EnergyFX := preload("res://scripts/character/zombie_boss/john/energy_fx.gd")
## 待机期间有限数量的排气和放电。
const IdleFX := preload("res://scripts/character/zombie_boss/john/idle_fx.gd")
## 旧网格姿态共用的原画受光材质。
const BODY := preload("res://shaders/character/john/body.gdshader")
## 本角色按需加载的原画、数值轨和音效目录。
const ROOT := "res://assets/adventure/zombies/john/"
## 撕裂重力原音轨与动作的空中显形采样点，单位秒；跳过地面蓄力。
const ENTRANCE_START: float = 8.94
## 原动作第一次落地后收势的闪光末段，单位秒；闪光过渡至同一落点的待机姿态。
const ENTRANCE_END: float = 13.50
## 演出比例，保持原画宽高比。
@export var body_height := 310.0
## 新技能按需创建资源；原有两招只共用无图像的驱动。
var _extended:Extended
## 无资源常驻负担的旧技能行为实例。
var _legacy:=Legacy.new()
## 唯一当前演出名；idle表示可以接受下一动作。
var action: StringName = &"idle" # 唯一当前演出。
## 当前动作在原始轨道上的采样秒数，切换动作时归零。
var elapsed := 0.0
## 各招原始蓄力段的起止秒数。瞬移后的落地预警、发射和收势保持原速。
const CHARGE_WINDOWS: Dictionary[StringName, Vector2] = {
	&"stomp": Vector2(0.4, 0.4 + StellarPose.STOMP_CHARGE),
	&"stellar": Vector2(1.5, 1.5 + StellarPose.STELLAR_CHARGE),
	&"earthbreaker": Vector2(0.25, 8.4),
	&"barrage": Vector2(1.5, 9.9),
}
## 战斗适配器在起手时写入本招蓄力耗时比例，展示和入场默认原速。
var charge_duration_factor: float = 1.0
## 待机27秒循环的物理时间相位。
var idle_clock := 0.0 # 待机事件相位。
## 仅持有当前旧动作数值轨和原画的网格节点。
var _mesh: MeshPose
## 只在恒星起手和收势期间持有双原画的过渡节点。
var _transition: Transition
## 原有两招的局部能量绘制实例。
var _fx: EnergyFX
## 待机排气和偶发放电的绘制实例。
var _idle_fx: IdleFX
## 旧网格姿态的身体受光材质。
var _body: ShaderMaterial
## 原有技能的解析光场矩形，随实际可见范围适配。
var _field: ColorRect
## 仅瞬移践踏动作期间持有的光场材质。
var _stomp: ShaderMaterial
## 仅恒星坍缩动作期间持有的光球材质。
var _stellar: ShaderMaterial
## 当前技能完整音轨的音效总线播放器。
var _audio: AudioStreamPlayer
## 待机循环音床播放器，施法时停止并解除引用。
var _idle_audio: AudioStreamPlayer
## 待机一次性机械与电弧音效播放器。
var _event_audio: AudioStreamPlayer
## 上次事件坐标，负值表示本动作尚未采样。
var _previous := -1.0 # 一次性事件的上一时间。
## 恒星精确姿态交接的实例状态。
var _stellar_pose:=StellarPose.new() # 恒星精确姿态交接。
## 既有熔炉共享光场租约，角色退出时归还。
var _furnace:=FurnaceLink.new() # 正式熔炉的光场桥接。
## 恒星脱手后冻结的局部手掌锚点，单位原画像素。
var _release_hand := Vector2(-223.0679,-231.1201) # 原版脱手固定点。
## 初始化固定数量的绘制节点，动作切换不创建渲染目标。
func _ready() -> void:
	scale=Vector2.ONE*body_height/550.0
	_extended=Extended.new();add_child(_extended)
	_mesh=MeshPose.new(); add_child(_mesh)
	_mesh.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_body=ShaderMaterial.new(); _body.shader=BODY; _mesh.material=_body
	_transition=Transition.new(); add_child(_transition); _transition.hide()
	_stellar_pose.configure(_mesh,_transition)
	_furnace.bind(self,_body,_transition)
	_field=ColorRect.new(); _field.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_field.position=Vector2(-2700,-1650); _field.size=Vector2(3900,2250)
	_field.z_index=2; add_child(_field); _field.hide()
	_fx=EnergyFX.new(); _fx.z_index=3
	var game:MainGameManager=Global.main_game
	if is_instance_valid(game) and game.is_ancestor_of(self):
		var warm:Node=game.get_node_or_null("FurnaceDirector/BossRootWarm")
		if is_instance_valid(warm):
			var assets:RefCounted=warm.john_spawn_assets()
			if assets!=null:
				_warm_entry=assets.take_entry()
				_fx.event_catalog=assets.take_catalog()
	add_child(_fx); _fx.hide()
	_idle_fx=IdleFX.new(); _idle_fx.pose=_mesh; _idle_fx.z_index=1; add_child(_idle_fx)
	_audio=_player(); _idle_audio=_player(); _event_audio=_player()
	_lifecycle.initialize()
## 创建并返回本角色拥有的播放器；所有音频沿用游戏音效总线。
func _player() -> AudioStreamPlayer:
	var p:=AudioStreamPlayer.new() # 本角色拥有的单个音效播放器。
	if AudioServer.get_bus_index(&"SFX")>=0:p.bus=&"SFX"
	add_child(p); return p
## 仅在新生成时请求入场；原地等待撕裂重力的空中素材就绪后才显形。
func play_entrance() -> void:
	if action != &"idle":
		return
	play_action(&"entrance")


## 请求[param request]对应的单次动作；忙时或未知动作返回false，没有自动攻击调度。
func play_action(request: StringName) -> bool:
	if request not in [&"stomp", &"stellar", &"earthbreaker", &"barrage", &"entrance"]:
		return false
	if action == &"entrance" and request != &"entrance":
		stop() # 明确的技能指令可提前结束纯表现入场。
	if action != &"idle":
		return false
	var source_action: StringName = &"stomp" if request == &"entrance" else request # 入场借用同一资源组。
	if not _lifecycle.begin(source_action):
		return false
	action=request;elapsed=0.;_previous=-1.;_generation+=1
	if request == &"entrance":
		_hide_before_entrance()
	return true
## 原资源全部就绪后才开始动作；原音轨、起手、粒子与事件共用零时刻。
func _begin_prepared_action() -> void:
	charge_duration_factor = 1.0
	_audio.pitch_scale = 1.0
	_idle_audio.stop();_idle_audio.stream=null;_event_audio.stop();_event_audio.stream=null
	var source_action: StringName = &"stomp" if action == &"entrance" else action # 原动作特效与音轨资源键。
	_idle_fx.hide();_fx.mode=source_action;_fx.show()
	_audio.stream=_lifecycle.current.resource(ROOT+String(source_action)+".ogg")
	if action == &"entrance":
		_sample_entrance()
		_audio.play(ENTRANCE_START)
		action_started.emit(action)
		return
	if action in [&"earthbreaker",&"barrage"]:
		_fx.hide();_extended.activate()
	elif action==&"stomp":_legacy.stomp(self,0.)
	else:_legacy.stellar(self,0.)
	_audio.play();action_started.emit(action)
## [param delta]为实际帧间隔；只推进表现，不接管战斗总时钟。
func _process(delta: float) -> void:
	# Factory starts the entry in the same call; the two batches now own their refs.
	if not _warm_entry.is_empty():_warm_entry.clear()
	if _lifecycle.advance(self, delta): return
	if action==&"idle":
		_idle_update(delta);_furnace.advance(self,_mesh,_transition,action,elapsed,_fx);return
	var current: StringName = action # 事件可能同步杀死本体，不能继续原调用栈。
	var generation: int = _generation # 同名重入也必须被识别为另一动作。
	elapsed = minf(elapsed + delta, ENTRANCE_END - ENTRANCE_START) if current == &"entrance" else _advance_clock(delta)
	action_sampling.emit(current,elapsed)
	if action!=current or generation!=_generation:return
	if current==&"entrance":_sample_entrance()
	elif current in [&"earthbreaker",&"barrage"]:_extended.advance(elapsed)
	elif current==&"stomp":_legacy.stomp(self,elapsed)
	else:_legacy.stellar(self,elapsed)
	if action!=current or generation!=_generation:return
	if current not in [&"earthbreaker",&"barrage",&"entrance"]:
		_furnace.advance(self,_mesh,_transition,current,elapsed,_fx)
		if _field.visible:StellarPose.fit_field(self,_field)
	action_sampled.emit(current,elapsed)
	if action!=current or generation!=_generation:return
	if current==&"barrage":_extended.finish_barrage_sample()
	var duration: float = ENTRANCE_END - ENTRANCE_START if current == &"entrance" else (Extended.duration(current) if current in [&"earthbreaker",&"barrage"] else StellarPose.duration(current)) # 保留原完整动作时长。
	if elapsed>=duration:
		_start_idle();_lifecycle.release_action();action_finished.emit(current)

## 把 [param delta] 战斗秒换算成原轨道位置。跨越蓄力边界的帧按段计时，音轨同步恢复原速。
func _advance_clock(delta: float) -> float:
	var end: float = elapsed + delta # 原速下本帧的终点。
	if charge_duration_factor == 1.0:
		return end
	var window: Vector2 = CHARGE_WINDOWS[action] # 起手和蓄力在原轨道上的分界点。
	if end <= window.x or elapsed >= window.y:
		return end
	var start: float = maxf(elapsed, window.x) # 排除本帧内原速播放的起手。
	var remaining: float = (window.y - start) * charge_duration_factor # 当前到蓄力结束还需的战斗秒数。
	if end - start >= remaining:
		_audio.pitch_scale = 1.0
		return window.y + (end - start - remaining)
	if elapsed <= window.x:
		_audio.pitch_scale = 1.0 / charge_duration_factor
	return start + (end - start) / charge_duration_factor

## 采样撕裂重力的空中、踩地和收势素材，同时更新同一组场景光与落脚位置。
func _sample_entrance() -> void:
	var source_time: float = ENTRANCE_START + elapsed # 撕裂重力原动作和音轨的秒制坐标。
	var generation: int = _generation
	_legacy.stomp(self, source_time, true)
	if action != &"entrance" or generation != _generation:
		return
	_furnace.advance(self, _mesh, _transition, &"stomp", source_time, _fx)
	StellarPose.fit_field(self, _field)


## 回到原始站姿；解除动作轨及过渡资源引用。
func _start_idle() -> void:
	var preparing_entrance: bool = action == &"entrance" and _lifecycle.request != &"idle" # 先备好待机资源，再等空中素材可用。
	Idle.begin(self, _lifecycle.idle)
	if preparing_entrance:
		_hide_before_entrance()
## 资源准备时隐藏原站姿和机械排气，防止入场前在地面闪现。
func _hide_before_entrance() -> void:
	_mesh.hide()
	_idle_fx.hide()
	_idle_audio.stop()
	_event_audio.stop()


## [param delta]继续采样原待机轨，不在返回站姿时重新解压或读取音效。
func _idle_update(delta: float) -> void:
	if action != &"entrance":
		Idle.advance(self, _lifecycle.idle, delta)
## [param t]为秒制时钟，[param q]为余能，[param erasure]为白化，[param blackout]为压暗。
## [param light]、[param center]、[param r]为局部光强、中心及半径；[param braced]选择蓄力眼部UV。
func _body_values(t:float,q:float,erasure:float,blackout:float,light:float=0.,center:Vector2=Vector2.ZERO,r:float=1.,braced:bool=false)->void:
	_body.set_shader_parameter("clock",t);_body.set_shader_parameter("energy",q)
	_body.set_shader_parameter("erasure",erasure);_body.set_shader_parameter("blackout",blackout)
	_body.set_shader_parameter("light_power",light);_body.set_shader_parameter("light_center",center)
	_body.set_shader_parameter("light_radius",r);_body.set_shader_parameter("eye_uv",Vector2(244./600.,179./550.) if braced else Vector2(.39,.26))
## 将[param points]按原画[param width]归一后返回实际形变锚点，高度统一550像素。
func _anchors(points:Array,width:float)->PackedVector2Array:
	var result:=PackedVector2Array() # 与输入顺序一致的局部锚点数组。
	for p:Vector2 in points:result.append(_mesh.anchor(p/Vector2(width,550.))) # 当前原画标记点。
	return result
## 创建并返回采用[param shader]的局部光场材质，不采样屏幕或创建额外视口。
func _material(shader:Shader)->ShaderMaterial:
	var m:=ShaderMaterial.new();m.shader=shader # 当前技能独占的材质实例。
	m.set_shader_parameter("noise_tex",_lifecycle.current.resource(ROOT+"plasma_noise.png"))
	m.set_shader_parameter("rect_origin",_field.position);m.set_shader_parameter("rect_size",_field.size)
	_field.material=m;return m
## [param t] 为当前事件坐标；仅在首次越过[param event]时返回true。
func _cross(t:float,event:float)->bool:return _previous<event and t>=event
## [param strength] 为二维震幅，[param seconds]为持续时间；只作用于角色所在正式战场。
func _shake(strength:Vector2,seconds:float)->void:
	var game:Node=Global.main_game # 当前正式战场，展示场景可能为空。
	if is_instance_valid(game) and game.is_ancestor_of(self):
		var camera:=game.get_node_or_null("Camera2D") # 复用战场原有镜头震动接口。
		if camera!=null and camera.has_method("shake_once"):camera.shake_once(strength,seconds,9.)
## 当前准备各阶段实测耗时；不把后台等待混作渲染帧耗时。
func get_preparation_metrics() -> Dictionary:
	return _lifecycle.timings.duplicate(true)
## 主动取消与死亡清理技能资源，恢复原站姿供原生死亡淡出。
func stop(restore_idle: bool = true) -> void:
	var cancelled: StringName = action # 清理前保存身份，供战斗适配撤销该招。
	_generation+=1;action=&"idle";elapsed=0.;_previous=-1.
	_audio.stop();_audio.stream=null;_idle_audio.stop();_event_audio.stop()
	_field.hide();_field.material=null;_fx.hide();_idle_fx.hide();_transition.hide()
	_stomp=null;_stellar=null
	_extended.stop()
	if restore_idle and _lifecycle.idle_ready:
		_start_idle();_idle_audio.stop();_idle_fx.hide()
		_furnace.advance(self,_mesh,_transition,&"idle",0.0,_fx)
	_lifecycle.release_action()
	if cancelled != &"idle":action_cancelled.emit(cancelled)
## 删除角色同时解除动作和固定待机资源组。
func _exit_tree()->void:
	stop(false);_furnace.release();_lifecycle.stop();_mesh.bank=null;_transition.bank=null;_idle_fx.puff=null
## 公开现有音频节点供战场混音借用；技能可独立trim，机械待机始终保持原音量。
func get_boss_audio_players() -> Dictionary:
	return {"kind": &"john", "skill": [_audio], "idle": [_idle_audio, _event_audio]}
