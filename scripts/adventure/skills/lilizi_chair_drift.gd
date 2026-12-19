## 电脑椅漂移独立控制器：真实地面路径、连续骨骼式形变、物理扫掠命中与有限程序化特效。
## 仅彩蛋被触发时构造；不增加常驻扫描、屏幕采样、动画资产或新美术。
extends Node2D

const Path = preload("res://scripts/adventure/skills/lilizi_chair_drift_path.gd")
const Pose = preload("res://scripts/adventure/skills/lilizi_chair_drift_pose.gd")
const FX = preload("res://scripts/adventure/skills/lilizi_chair_drift_fx.gd")
const DURATION: float = Path.DURATION
const DAMAGE: int = 550
const PUSH: float = 180.0
var lane: int = -1
var affected: int = 0
var _context: CharacterSkillContext
var _rng: RandomNumberGenerator
var _path: RefCounted
var _pose: Node2D
var _fx: Node2D
var _engine: AudioStreamPlayer2D
var _hit: Dictionary[int,bool] = {}
var _last_x: float
var _last_time: float = 0.0
var _last_impact: float = -10.0
var _impact_recoil: float = 0.0
var _last_sound: float = -10.0
var _phase: int = 0
var _wheel_phase: float = 0.0
var _active: bool = false

func _init(context: CharacterSkillContext, random: RandomNumberGenerator) -> void:
	_context = context
	_rng = random

## [param context] 在正式战场中决定真实地块；加载的只有已经存在的角色立绘。
func _ready() -> void:
	_path = Path.new()
	if not _context.is_active() or not _path.configure(_context,_rng): return
	var portrait: Texture2D = load("res://assets/adventure/ui/player/portraits/lilizi.png") as Texture2D
	if portrait == null: return
	lane = _path.lane
	# 世界绝对层级：本行僵尸/植物之前、下一行自然遮挡；与 HUD 分离。
	z_as_relative = false
	z_index = lane*50+36
	_last_x = _path.x_at(0.0)
	var ground: Vector2 = _path.ground_at(_last_x)
	_fx = FX.new(_path.height,_rng,ground)
	_fx.z_index = -1
	add_child(_fx)
	_pose = Pose.new(portrait,_path.height)
	add_child(_pose)
	_pose.present(ground,-0.02,0.0,0.94,0.0,0.0,0.0,0.0)
	_active = true
	_start_engine(ground)

## 直接复用音效缓存，不新建音频资源。单个跟随音源可随彩蛋提前退出而停止。
func _start_engine(at: Vector2) -> void:
	var stream: AudioStream = SoundManager._select_stream(SoundManager.SFXCharacterMap.get(&"zamboni"))
	if stream == null: return
	_engine = AudioStreamPlayer2D.new()
	_engine.stream = stream
	_engine.bus = SoundManager.spatial_sfx_bus()
	_engine.volume_db = -24.0
	_engine.pitch_scale = 1.15
	_engine.max_distance = 1600.0
	add_child(_engine)
	_engine.global_position = at
	_engine.play()

## [param elapsed] 来自父事件的连续战斗时间；每个渲染帧更新姿态，而命中采用前后两次世界位置的扫掠。
func advance(elapsed: float, delta: float) -> void:
	if not _active: return
	if not _context.is_active() or not _context.game.zombie_manager.is_lane_open(lane):
		shutdown()
		return
	var x: float = _path.x_at(elapsed)
	var ground: Vector2 = _path.ground_at(x)
	var speed: float = _path.velocity(elapsed)
	var velocity_factor: float = clampf(absf(speed)/520.0,0.0,1.4)
	var launch: float = smoothstep(Path.LAUNCH,Path.LAUNCH+0.25,elapsed)
	var exit: float = smoothstep(Path.SWEEP_END,Path.EXIT_END,elapsed)
	var charge: float = sin(PI*clampf((elapsed-Path.APPROACH_END)/(Path.LAUNCH-Path.APPROACH_END),0.0,1.0))
	# 先提交实际碰撞，再计算当帧姿态，避免火花领先于反冲。
	if elapsed>=Path.LAUNCH and _last_time<Path.EXIT_END:
		_sweep(maxf(_last_x,_path.launch_x),x,elapsed)
	var recoil_age: float = elapsed-_last_impact
	var recoil: float = _impact_recoil*exp(-recoil_age*8.2)*cos(recoil_age*20.0) if recoil_age>=0.0 and recoil_age<0.65 else 0.0
	var braking: float = smoothstep(Path.SWEEP_END-0.08,Path.SWEEP_END+0.14,elapsed)*(1.0-exit)
	var launch_kick: float = sin(PI*clampf((elapsed-Path.LAUNCH)/0.36,0.0,1.0))
	var steer: float = -0.9*charge+0.65*launch_kick-0.38*recoil+0.5*braking
	var lean: float = -0.115*charge+0.115*launch*(1.0-exit)-0.105*recoil-0.07*braking
	var compression: float = 0.066*charge+0.023*maxf(0.0,recoil)+0.043*braking+sin(_wheel_phase*0.51)*0.005*velocity_factor
	var yaw: float = 1.0-0.23*charge-0.18*braking+0.085*launch_kick-0.07*absf(recoil)
	var roll: float = -0.24*charge+0.10*launch*(1.0-exit)+0.18*launch_kick-0.22*recoil+0.14*braking
	var lift: float = absf(sin(roll))*_path.height*0.25+launch_kick*8.0
	_wheel_phase += absf(x-_last_x)*0.23
	var visible_chair: bool = elapsed<Path.EXIT_END
	_pose.visible = visible_chair
	if visible_chair:
		_pose.present(ground,lean,compression,yaw,recoil,roll,lift,_wheel_phase,steer)
	_fx.advance(elapsed,ground,speed,lift,roll,visible_chair,elapsed>=Path.APPROACH_END and elapsed<Path.EXIT_END and absf(speed)>12.0)
	_audio(ground,velocity_factor,charge,exit,elapsed)
	if _phase==0 and elapsed>=Path.APPROACH_END:
		_phase=1
		_cue(&"boing",ground,-15.0,1.35)
	elif _phase==1 and elapsed>=Path.LAUNCH:
		_phase=2
		_cue(&"Polevault",ground,-13.5,1.50)
		_fx.launch_burst(ground,elapsed)
		_shake(Vector2(4.0,3.0),0.20)
	_last_x=x
	_last_time=elapsed

func _sweep(from: float, to: float, elapsed: float) -> void:
	if to<=from or not _context.is_active(): return
	var manager: ZombieManager = _context.game.zombie_manager
	if lane<0 or lane>=manager.all_zombies_2d.size(): return
	var lead: float = _path.height*0.36
	var tail: float = _path.height*0.17
	# 复制这一行的引用快照，伤害可同步删除成员；以真实受击资格及世界位置为准。
	for zombie: Zombie000Base in manager.all_zombies_2d[lane].duplicate():
		if not _context.is_active(): break
		if not CharacterSkillTargetQuery.is_valid_hostile(_context,zombie) or _hit.has(zombie.get_instance_id()): continue
		var hurt: Area2D = zombie.hurt_box_component.hurt_box_real
		if not is_instance_valid(hurt): continue
		var at: Vector2 = hurt.global_position
		if at.x<from-tail or at.x>to+lead: continue
		_hit[zombie.get_instance_id()]=true
		affected+=1
		_impact_recoil = 1.0 if elapsed-_last_impact > 0.14 else 1.25
		_last_impact=elapsed
		_fx.impact(at,elapsed)
		# 原生抛飞轨迹服从韧性、特殊单位及移动平台约束，不修改世界坐标/行登记。
		if is_instance_valid(zombie.move_component):
			zombie.move_component.apply_forced_displacement(Vector2(PUSH,0.0),0.38,32.0)
		zombie.be_attacked_bullet(DAMAGE,BulletRegistry.AttackMode.Norm,true,false)
		if elapsed-_last_sound>=0.12:
			_last_sound=elapsed
			_cue(&"gargantuar_thump",at,-8.5,1.38)
			_shake(Vector2(7.5,4.6),0.23)

func _audio(at: Vector2, rate: float, charge: float, exit: float, elapsed: float) -> void:
	if not is_instance_valid(_engine): return
	_engine.global_position=at
	_engine.pitch_scale=1.03+rate*0.32+charge*0.17
	_engine.volume_db=-26.0+rate*8.0+charge*4.0-exit*12.0
	if elapsed>=Path.EXIT_END: _engine.stop()

func _cue(key: StringName, at: Vector2, volume: float, pitch: float) -> void:
	var stream: AudioStream = SoundManager._select_stream(SoundManager.SFXCharacterMap.get(key))
	if stream!=null: SoundManager.play_world_sfx(stream,self,at,volume,pitch,&"lilizi_chair",true,1)

func _shake(amplitude: Vector2, duration: float) -> void:
	var camera: MainGameCamera = get_viewport().get_camera_2d() as MainGameCamera
	if camera!=null: camera.shake_once(amplitude,duration,21.0)

func shutdown() -> void:
	if not _active: return
	_active=false
	if is_instance_valid(_engine): _engine.stop()
	hide()

func _exit_tree() -> void:
	shutdown()
