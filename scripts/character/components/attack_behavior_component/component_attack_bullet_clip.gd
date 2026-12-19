## 原生 AnimationPlayer 武器的通用离手适配；外部模式仍使用标准攻击计时、检测与回执。
extends AttackComponentBulletBase
class_name AttackComponentBulletClip

## 原始单独动作播放器和两段原生动画。
var clip_player: AnimationPlayer
var attack_clip: StringName
var idle_clip: StringName

## [param plant] 树外原生植物，[param player] 已有播放器，[param detector] 已有索敌，[param muzzle] 真实弹口，
## [param action] 攻击片段，[param idle] 待机片段，[param release_time] 原生离手刻点。
static func install(plant: Plant000Base,player: AnimationPlayer,detector: DetectComponent,muzzle: Marker2D,action: StringName,idle: StringName,release_time: float) -> AttackComponentBulletClip:
	if plant.is_inside_tree() or plant.has_node("AttackComponent") or player==null or detector==null or muzzle==null or not player.has_animation(action) or not player.has_animation(idle):
		return null
	var weapon:=AttackComponentBulletClip.new() # 复用标准攻击基类，不拥有第二份角色动作状态。
	weapon.name="AttackComponent"
	weapon.clip_player=player
	weapon.attack_clip=action
	weapon.idle_clip=idle
	weapon.detection_path=^"../DetectComponent"
	weapon.markers_2d_bullet.assign([muzzle])
	var timer:=SpeedTimer.new() # 本株唯一攻击调度时钟。
	timer.name="BulletAttackCdTimer"
	timer.one_shot=true
	timer.process_callback=Timer.TIMER_PROCESS_PHYSICS
	weapon.add_child(timer)
	plant.add_child(weapon)
	weapon.owner=plant
	timer.timeout.connect(weapon._on_bullet_attack_cd_timer_timeout)
	var animation: Animation=player.get_animation(action).duplicate() as Animation # 仅复制一个动作资源，所有贴图仍共享。
	var library:=AnimationLibrary.new() # 独立实例动作库，不改写共享原生动画。
	var track: int=animation.add_track(Animation.TYPE_METHOD)
	animation.track_set_path(track,plant.get_path_to(weapon))
	animation.track_insert_key(track,release_time,{"method":&"_shoot_bullet","args":[]})
	library.add_animation(&"fire",animation)
	player.add_animation_library(&"external_weapon",library)
	weapon.attack_clip=&"external_weapon/fire"
	return weapon

## 标准检测和时钟由父类建立；这里只同步原生角色时标与动画收尾。
func _ready() -> void:
	super()
	owner.signal_update_speed.connect(owner_update_speed)
	clip_player.animation_finished.connect(_finished)

## 外部动画武器的原生载荷尚要求目标；显式声明，不依赖脚本身份。
func supports_native_unbound_payload() -> bool:
	return false

## 原生动作仍在执行。
func attack_animation_busy() -> bool:
	return is_instance_valid(clip_player) and clip_player.current_animation==attack_clip and clip_player.is_playing()

## 按当前攻速请求一次原生攻击动作。
func request_attack_animation() -> void:
	if not attack_animation_busy():
		clip_player.play(attack_clip,-1.0,_attack_rate_multiplier)

## [param name] 已结束的原生动作。
func _finished(name: StringName) -> void:
	if name==attack_clip and not owner.is_death:
		clip_player.play(idle_clip)

## 失去攻击资格时取消未离手动作，保持普通待机。
func set_cancel_attack() -> void:
	if attack_animation_busy():
		clip_player.play(idle_clip)
