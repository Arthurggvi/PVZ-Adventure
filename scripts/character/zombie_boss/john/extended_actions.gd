## 震击与过载倾泻的原生动作驱动；角色、音频和特效共用动作秒数。
extends Node2D
## 固定逆UV播放器类型，不持有逐帧画面。
const Pose:=preload("res://scripts/character/zombie_boss/john/inverse_pose.gd")
## 震击的地面撕裂、建筑传导与黑洞喷发模块。
const Earthbreaker:=preload("res://scripts/character/zombie_boss/john/earthbreaker_fx.gd")
## 过载倾泻的光弹、供能与自击雷模块。
const Barrage:=preload("res://scripts/character/zombie_boss/john/barrage_fx.gd")
## 复用现有环境光场的接触与反射桥。
const Link:=preload("res://scripts/character/zombie_boss/john/extended_furnace.gd")
## 按需加载的事件表位置。
const ROOT:="res://assets/adventure/zombies/john/"
## 既有表现控制器引用，继续沿用其公开动作请求。
var _presentation:Node2D
## 当前扩展动作名，idle表示没有租约。
var _action:StringName=&"idle"
## 仅本次动作使用的固定逆UV角色绘制节点。
var _pose:ColorRect
## 当前技能唯一的程序化特效实例。
var _effect:Node2D
## 本场熔炉共享光场的接触与反射租约。
var _link:=Link.new()
## 上次采样的动作秒数，负值确保首个事件只触发一次。
var _previous:=-1.
## 过载瞬时曝光所在世界画布，不遮挡HUD。
var _exposure_layer:CanvasLayer
## 复用的全场短闪矩形，透明度由发射事件控制。
var _exposure:ColorRect
## 已完成后台读取和原精度CPU解压的单招资源组。
var _bank:RefCounted
## 原节点分帧创建阶段，不推进原演出时钟。
var _prepare_phase:int=0

## [param owner]沿用原控制器；[param action]为原扩展动作，[param bank]只提供同一原资源。
func prepare(owner:Node2D,action:StringName,bank:RefCounted)->void:
	stop();_presentation=owner;_action=action;_previous=-1.;_bank=bank;_prepare_phase=0

## 每自然帧建立一个原有节点组；只迁移准备位置，构造参数与原采样公式不变。
func prepare_next()->bool:
	if _prepare_phase==0:
		_pose=Pose.new();add_child(_pose);_pose.begin(_action,_presentation._mesh,_bank);_pose.hide()
	elif _prepare_phase==1:
		if _action==&"earthbreaker":
			_effect=Earthbreaker.new();add_child(_effect);_effect.setup(_presentation,Global.main_game,false)
		else:
			_effect=Barrage.new();_effect.z_index=3;add_child(_effect)
			var schedule:Dictionary=_bank.resource(ROOT+"barrage_schedule.res").schedule # 完全保留原565弹、11雷事件。
			_effect.configure(schedule);assert(_effect.event_counts()==Vector2i(565,11))
		_effect.hide()
	elif _prepare_phase==2 and _action==&"barrage":
		_exposure_layer=CanvasLayer.new();_exposure_layer.layer=2;_exposure_layer.follow_viewport_enabled=true
		add_child(_exposure_layer);_exposure_layer.hide()
		_exposure=ColorRect.new();_exposure.position=Vector2(-300.,-100.);_exposure.size=Vector2(1800.,950.)
		_exposure.mouse_filter=Control.MOUSE_FILTER_IGNORE;_exposure_layer.add_child(_exposure)
	_prepare_phase+=1
	return _prepare_phase>=3

## 真正出招时捕获当前待机姿态；原音轨与零帧同步，准备期间没有提前漏出的粒子或曝光。
func activate()->void:
	_pose._capture(_presentation._mesh)
	_presentation._mesh.hide();_presentation._mesh.release_visual();_presentation._transition.release();_presentation._transition.hide()
	if _action==&"earthbreaker":_effect.activate(_presentation,Global.main_game)
	_link.bind(_presentation,_pose)
	_pose.show();_effect.show()
	if is_instance_valid(_exposure_layer):_exposure_layer.show()
	advance(0.)
	if _action==&"barrage":finish_barrage_sample()

## [param time] 为控制器的物理秒数；事件边界只触发一次，不更改全局倍速。
func advance(time:float)->void:
	if _pose==null:return
	_pose.sample(time)
	var points:Dictionary=_pose.anchors # 实际形变后的局部锚点。
	var power:=0.;var darkness:=0.;var flash:=0. # power为身体受光，darkness为压暗，flash为瞬态曝光。
	var center:Vector2=points.core;var radius:=150. # center为局部受光中心，radius为局部像素半径。
	if _action==&"earthbreaker":
		var world:Dictionary={} # 特效钢板与角色共享真实世界坐标。
		for key:String in points:world[key]=_presentation.to_global(points[key]) # 当前解剖锚点名称，保持预览与实景映射一致。
		_effect.advance(time,world);darkness=_effect.dark_value*.71
		flash=.63*exp(-.5*pow((time-8.416)/.035,2.))*float(time>=8.4)
		center=(points.ltoe+points.lheel)*.5;radius=110.
		power=pow(smoothstep(.2,8.4,time),2.)*.6*float(time<8.4)+2.3*exp(-maxf(0.,time-8.4)*2.)*float(time>=8.4)
		_link.advance(points,center,radius,power,time-8.4 if time>=8.4 and time<12.4 else -1.)
		if _previous<8.4 and time>=8.4 and not _cue(&"earthbreaker_impact"):return
		if _previous<9.42 and time>=9.42 and not _cue(&"earthbreaker_eruption"):return
	else:
		_effect.sample(time,points);center=_effect.light_center;radius=_effect.light_radius;power=_effect.light_power
		flash=_effect.flash;darkness=_effect.blackout*.30
		_exposure.color=Color(.97,.91,1.,flash);_exposure.visible=flash>.001
		if _previous<9.9 and time>=9.9:
			if not _cue(&"barrage_fire"):return
			_presentation._shake(Vector2(8.,6.),.32)
		if _effect.strikes_crossed>0:_presentation._shake(Vector2(9.,11.),.24)
		if _previous<15.5 and time>=15.5 and not _cue(&"barrage_stop"):return
	_pose.material.set_shader_parameter("clock",time)
	_pose.material.set_shader_parameter("energy",minf(power,1.5))
	_pose.material.set_shader_parameter("body_darken",darkness)
	_pose.material.set_shader_parameter("contact_flash",flash if _action==&"earthbreaker" else 0.)
	_pose.material.set_shader_parameter("light_power",power)
	_pose.material.set_shader_parameter("light_center",center)
	_pose.material.set_shader_parameter("light_radius",radius)
	_previous=time

func earthbreaker_foot() -> Vector2:
	return _effect.impact_foot() if _action == &"earthbreaker" and is_instance_valid(_effect) else Vector2.INF

## 弹幕扫掠记录完成后发布同帧环境光与钢板反光，避免反光继续跟随已经命中的弹体。
func finish_barrage_sample() -> void:
	if _action != &"barrage" or not is_instance_valid(_effect) or not is_instance_valid(_pose):
		return
	_effect.sample_projectiles()
	_link.advance(_pose.anchors, _effect.light_center, _effect.light_radius, _effect.light_power)
	_link.reflect(_effect.reflection_points)

## [param cue]订阅者可同步取消本招；取消后不再访问已释放原材质。
func _cue(cue:StringName)->bool:
	var owner:Node2D=_presentation # 回调前保留当前身份，防止同步重入。
	owner.action_cue.emit(cue)
	return is_instance_valid(owner) and owner==_presentation and is_instance_valid(_pose)

## [param action] 对应批准预览的完整动作时间，含自然起手和收势。
static func duration(action:StringName)->float:
	return 15.5 if action==&"earthbreaker" else 18.5

## 正常结束、打断和角色删除都释放相同租约，避免在待机保留多个技能显存。
func stop()->void:
	_link.release()
	if is_instance_valid(_effect):
		if _action==&"earthbreaker":_effect.stop()
		else:_effect.reset()
		_effect.hide();_effect.queue_free()
	if is_instance_valid(_pose):_pose.release();_pose.queue_free()
	if is_instance_valid(_exposure_layer):_exposure_layer.hide();_exposure_layer.queue_free()
	_pose=null;_effect=null;_exposure=null;_exposure_layer=null;_presentation=null;_action=&"idle";_bank=null;_prepare_phase=0

## 场景切换也执行完整释放。
func _exit_tree()->void:
	stop()

