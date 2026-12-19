## 一个在手实物的翻面与开封目标。摄像机和实体同时读取终点，不等补间末帧回调。
extends RefCounted
class_name RiftPhysicalPose

## 该物件最后一次明确开合命令的目标开度。
const LID:=&"inspect_lid_target"
## 该物件最后一次明确翻面的目标偏航（弧度）。
const YAW:=&"inspect_yaw_target"
## 进托前保存的目的地世界坐标；离开托盘后删除。
const TRAY:=&"inspect_tray_position"
## 托上最终尺寸，不受进货途中实时缩放干扰。
const SCALE:=&"inspect_tray_scale"
## 单个实物的弱引用，成交时即使已摘去注册键也能解除旧目标。
var _owner:WeakRef
## 物理节点被换版为另一实例时，同一个注册键也应失去旧目标。
var _identity:String=""
## 正在执行的独立转身轨道。
var _turn:Tween
## 手持书的开度速度，以一整次开合归一化后的单位/秒计。
var _lid_velocity:float=0.
## 当前页片是否仍有未耗尽的运动。
var _lid_moving:bool=false
## 背面拿书时，手腕先转过初始角度再带开书扣，单位秒。
var _lid_lead:float=0.
## 当前仍由书页运动驱动近景取景。
var _framing:bool=false

## [param obj] 目前重新登记的对象。仅清除已被替换实例的旧目标。
func reconcile(obj:RiftPhysicalObject)->void:
	if _owner and (_owner.get_ref()!=obj or not obj or _identity!=str(obj.data.get("identity",""))): stop()

## 捕获、成交、失焦和换件均从当前真实姿态停住，不在结束回调里重启相机。
func stop()->void:
	if _turn: _turn.kill()
	_lid_moving=false
	_lid_velocity=0.
	_lid_lead=0.
	_framing=false
	var obj:RiftPhysicalObject=_owner.get_ref() if _owner else null # 即便原键已经指向新货，也只清理旧实物。
	if obj:
		if obj.has_meta(YAW): obj.remove_meta(YAW)
		if obj.has_meta(LID): obj.remove_meta(LID)
	_owner=null

## [param obj] 当前主物。绑定姿态轨前处理同键换货或同节点换书。
func _bind(obj:RiftPhysicalObject)->void:
	reconcile(obj)
	_owner=weakref(obj)
	_identity=str(obj.data.get("identity",""))

## [param stage] 所属舞台，[param obj] 当前实物；转向下一面，保留同时正在执行的开度目标。
func flip(stage:Control,obj:RiftPhysicalObject)->void:
	_bind(obj)
	if _turn: _turn.kill()
	obj.angle_velocity=Vector2.ZERO
	var yaw:float=obj.rotation.y+angle_difference(obj.rotation.y,float(obj.get_meta(YAW,obj.rotation.y)))+PI # 连按时从上一意图续翻，避免累计整周。
	obj.set_meta(YAW,yaw)
	_turn=obj.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_turn.tween_property(obj,"rotation:y",yaw,.49 if obj.is_book else .40)
	if obj.is_book and (obj.opening>.02 or _lid_moving): _framing=stage.director.book_view(obj)
	stage.wake(.55)

## [param stage] 所属舞台，[param obj] 当前书本；按目标而非途中的开度切换，打开时让页口朝向玩家。
func open_book(stage:Control,obj:RiftPhysicalObject)->void:
	_bind(obj)
	var opened:float=0.0 if opening(obj)>.48 else 1.0 # 途中反向会保留上一帧的速度与开度。
	obj.set_meta(LID,opened)
	# 只有开书意图才准备墨版；合拢后可回收，下一次打开时重印。
	if opened>0.: obj.prepare_reading(false)
	_lid_lead=0.
	if opened>0.:
		var turning:float=_turn_to_reader(stage,obj) # 背面对着玩家时，先起手调整可阅读角度。
		if obj.opening<.06: _lid_lead=.102*smoothstep(.48,2.80,turning)
	_lid_moving=true
	_framing=stage.director.book_view(obj)
	stage.wake(.20)

## [param stage] 当前舞台，[param obj] 同一实物，[param dt] 帧秒数。开合中反向保留动量，镜头跟随真实开幅。
func step(stage:Control,obj:RiftPhysicalObject,dt:float)->bool:
	if not _owner or _owner.get_ref()!=obj: return false
	if _lid_moving:
		var elapsed:float=maxf(0.,dt-_lid_lead) # 起手段跨帧时只扣实际等候时长。
		_lid_lead=maxf(0.,_lid_lead-dt)
		if elapsed>0.: _step_lid(obj,elapsed)
	var turning:bool=_turn!=null and _turn.is_running() # 固定机位也要画完被反向开合打断的起手转身。
	if _framing:
		var shifting:bool=stage.director.follow_book(obj,dt) # 构图接收本帧真实页幅，不提前跳到最终位置。
		_framing=shifting or _lid_moving or turning
	return _lid_moving or _framing or turning

## [param obj] 可开合的书，[param dt] 帧秒数。临界阻尼的解析积分在掉帧时仍连续。
func _step_lid(obj:RiftPhysicalObject,dt:float)->void:
	var target:float=opening(obj) # 当前命令的书封目标，范围 0 到 1。
	var delta:float=obj.opening-target # 当前开度与命令的实际距离。
	var rate:float=8.8 if target>0. else 10.7 # 打开时有读页的停势，合上稍利落。
	var carry:float=_lid_velocity+rate*delta # 上一动作留下的斜率随新目标一起积分。
	var decay:float=exp(-rate*dt) # 按真实秒消耗动量。
	var reached:float=target+(delta+carry*dt)*decay # 裁到可实现的封面范围。
	_lid_velocity=(_lid_velocity-rate*carry*dt)*decay
	if reached<0. or reached>1.: _lid_velocity=0.
	_lid_moving=absf(reached-target)>.0015 or absf(_lid_velocity)>.013
	obj.opening=clampf(reached,0.,1.) if _lid_moving else target
	if not _lid_moving: _lid_velocity=0.

## [param stage] 实际接收点击的视口，[param obj] 打开后的两页应面向读者。展开后仍可自由拖转。
func _turn_to_reader(stage:Control,obj:RiftPhysicalObject)->float:
	var ray:Dictionary=stage.ray_for_view(stage.project_for_view(obj.global_position)) # 使用视线而非广告牌朝向。
	var reader:Vector3=-Vector3(ray.direction).normalized() # 页面外法向指向读者。
	var facing:float=atan2(reader.x,reader.z) # 可读的正面偏航。
	var pitch:float=-atan2(reader.y,Vector2(reader.x,reader.z).length()) # 与物体 X 轴的旋转符号一致。
	var yaw:float=obj.rotation.y+angle_difference(obj.rotation.y,facing) # 跨 ±π 时仍走最近的翻身方向。
	var target_pitch:float=clampf(obj.rotation.x,pitch-.16,pitch+.16) # 已经便于阅读的小倾斜保留。
	var remaining:float=absf(yaw-obj.rotation.y) # 背面开启时先留出转腕动作。
	if absf(angle_difference(float(obj.get_meta(YAW,obj.rotation.y)),yaw))<=.23 and is_equal_approx(obj.rotation.x,target_pitch): return remaining
	if _turn: _turn.kill()
	obj.angle_velocity=Vector2.ZERO
	obj.set_meta(YAW,yaw)
	_turn=obj.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).set_parallel()
	_turn.tween_property(obj,"rotation:y",yaw,lerpf(.27,.52,smoothstep(.20,PI,remaining)))
	_turn.tween_property(obj,"rotation:x",target_pitch,.40)
	return remaining

## [param obj] 书本；有在途意图时优先使用其落定开度。
static func opening(obj:RiftPhysicalObject)->float:
	return float(obj.get_meta(LID,obj.opening))

## [param obj] 书本，[param predicted] 是否按在途翻面终点确定展开位置，实时镜头使用当前书页的方向。
static func spread(obj:RiftPhysicalObject,predicted:bool=true)->Vector3:
	var turn:float=float(obj.get_meta(YAW,obj.rotation.y))-obj.rotation.y if predicted else 0. # 相对于眼下物体姿态还需走过的角度。
	var size_at_rest:Vector3=obj.get_meta(SCALE,obj.global_basis.get_scale()) # 进托缩放不缩小预计的双页范围。
	return Basis(Vector3.UP,turn)*obj.global_basis.orthonormalized()*(Vector3(-1.02,0,.40)*size_at_rest)
