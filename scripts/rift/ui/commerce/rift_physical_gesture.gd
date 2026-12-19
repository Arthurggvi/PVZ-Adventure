## 手指与鼠标共用一次捕获。只处理中央检视矩形，第二根手指、报价、货架和库存滚动均独立。
extends RefCounted
class_name RiftPhysicalGesture

## 舞台实例，用于局部坐标与刷新；反向只持弱引用。
var stage_ref:WeakRef
## 当前检视商品键。
var key:String=""
## 设计坐标中的检视区。
var region:Rect2
## 捕获编号，-2 为空，-1 为鼠标，其余是触摸点。
var pointer:int=-2
## 主触点占用时到来的其他手指数，保存到各自抬起，避免接管货架或价格牌。
var _ignored_fingers:Dictionary={}
## 按下位置，用于长按取消与边缘杠杆。
var start:Vector2
## 上次本地采样位置。
var last:Vector2
## 上次输入采样的真实微秒。
var sampled:int=0
## 从按下起累计的短暂驻留。
var dwell:float=0.0
## 已经拖动，长按不能再成立。
var dragged:bool=false
## 已经触发长按。
var fired:bool=false
## 边缘抓取加大旋转杠杆。
var leverage:float=1.0
## 当前拿起进度，放手后连续回到 0。
var _lift: float=0.
## 有真实抓持动作时才写纸坯局部姿态，避免改写进场和锻造的独立轨道。
var _carrying: bool=false
## 抬手沿拿起瞬间的观察方向，背面朝玩家时仍向玩家靠近。
var _lift_axis:=Vector3.ZERO
## 抓持时从枢轴后的轻微手腕侧倾，弧度。
var _grip_roll: float=0.
## 明确翻面和开书指令共同预测的终姿。
var _pose:=RiftPhysicalPose.new()

## [param stage] 所属房间，使用弱引用以便离场释放。
func _init(stage:Control)->void:
	stage_ref=weakref(stage)

## [param wanted] 新的检视键，[param area] 对应区域。原位重排不重新捕获鼠标。
func inspect(wanted:String,area:Rect2)->void:
	if wanted!=key:
		cancel()
		key=wanted
	var obj:RiftPhysicalObject=stage_ref.get_ref().get_object(wanted) # 仅绑定真实检视物，合拢书不提前分配墨版。
	_pose.reconcile(obj)
	region=area

## 终止本轮捕获与选物绑定，防止旧触点继续作用到下一件。
func cancel()->void:
	release_capture()
	key=""

## [param stop_motion] 换货时停止整件动作。单纯窗口失焦只释放指针，让已经启动的开合继续归位。
func release_capture(stop_motion:bool=true)->void:
	var stage=stage_ref.get_ref() # 退出场景时此引用可能为空。
	if stop_motion: _pose.stop()
	_lift=0.
	_grip_roll=0.
	var obj:RiftPhysicalObject=stage.get_object(key) if stage!=null else null # 移除键之后尾声保留真实物件。
	if obj!=null:
		if stop_motion: obj.release_reading()
		if _carrying:
			obj.body.position=Vector3.ZERO
			obj.body.rotation.z=0.
		obj.angle_velocity=Vector2.ZERO
	_carrying=false
	pointer=-2
	_ignored_fingers.clear()
	if stage!=null: stage.wake(.08)

## [param event] 真实抓取期间，额外指尖或合成鼠标不得穿透到价格牌。原主指由 GUI 保持捕获。
func secondary(event:InputEvent)->bool:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return _ignored_fingers.has(event.index) or (pointer>=0 and event.index!=pointer)
	return pointer>=0 and event is InputEventMouse and event.device==InputEvent.DEVICE_ID_EMULATION

## [param event] 视口事件，返回此检视区域是否实际消费输入。
func handle(event:InputEvent)->bool:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		var finger:int=event.index # 次指即使先移到别处、再于主指之后抬起，仍属于这次已屏蔽的接触。
		if _ignored_fingers.has(finger) or (pointer>=0 and finger!=pointer):
			if event is InputEventScreenTouch and not event.pressed: _ignored_fingers.erase(finger)
			else: _ignored_fingers[finger]=true
			return true
	if pointer>=0 and event is InputEventMouse and event.device==InputEvent.DEVICE_ID_EMULATION: return true
	var stage=stage_ref.get_ref() # 当前舞台。
	var obj:RiftPhysicalObject=stage.get_object(key) if stage!=null else null # 已购买或拿走即不可再次抓取。
	if not is_instance_valid(obj): return false
	if event is InputEventKey:
		if event.pressed and not event.echo and event.keycode==KEY_F and not stage.get_viewport().gui_get_focus_owner() is LineEdit:
			flip()
			return true
		return false
	if not (event is InputEventMouseButton or event is InputEventMouseMotion or event is InputEventScreenTouch or event is InputEventScreenDrag): return false
	if event is InputEventMouseButton and event.button_index!=MOUSE_BUTTON_LEFT: return false
	var id:int=event.index if event is InputEventScreenTouch or event is InputEventScreenDrag else -1 # 真触摸的独立编号。
	var pos:Vector2=stage.get_global_transform_with_canvas().affine_inverse()*event.position # 还原至设计画布坐标。
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		if event.pressed:
			if pointer!=-2 or not stage.director.permits_grab() or (not stage.director.is_close and not region.has_point(pos)): return false
			if not _hits(stage,obj,pos): return false
			stage.director.yield_to_drag()
			_pose.stop()
			pointer=id
			start=pos
			last=pos
			dwell=0.0
			dragged=false
			fired=false
			sampled=Time.get_ticks_usec()
			var center:Vector2=stage.project_for_view(obj.global_position) # 拾起点越靠近边缘，转动越有力。
			leverage=lerpf(.86,1.25,clampf(absf(pos.x-center.x)/maxf(1,obj.scale.x*120),0,1))
			var ray:Dictionary=stage.ray_for_view(center) # 触点与主体深度不同，用实体中心的实际入射方向抬手。
			_carrying=true
			_lift_axis=-Vector3(ray.direction).normalized()+Vector3.UP*.73
			_grip_roll=obj.body.rotation.z
			obj.angle_velocity=Vector2.ZERO
			stage.wake(.65)
			return true
		if pointer!=id: return false
		pointer=-2
		if Time.get_ticks_usec()-sampled>85000: obj.angle_velocity*=.12
		stage.wake(.8)
		if not dragged and not fired and not event.canceled and (stage.director.is_close or region.has_point(pos)): stage.tapped.emit(key,pos)
		return true
	if pointer!=id: return false
	if fired: return true
	if not dragged and pos.distance_to(start)<5.0: return true
	if not dragged: _grip_sound(obj)
	dragged=true
	var now:=Time.get_ticks_usec() # 真实鼠标事件间隔。
	var dt:=clampf(float(now-sampled)*.000001,1.0/120,.064) # 避免输入批次导致无限角速度。
	var weight:float=.77 if obj.is_book else lerpf(1.0,.87,clampf(float(obj.data.get("rarity",0))/3.,0.,1.)) # 夹层与硬板越厚，单次拖拽角位移越小。
	var step:Vector2=(pos-last)*Vector2(.012,.008)*leverage*weight # 水平自由转，垂直受限。
	_grip_roll=clampf(_grip_roll-.36*step.x,-.071,.071)
	obj.rotation.y+=step.x
	obj.rotation.x=clampf(obj.rotation.x+step.y,-.81,.81)
	obj.angle_velocity=obj.angle_velocity.lerp((step/dt).limit_length(9.0),.54)
	sampled=now
	last=pos
	stage.wake(.22)
	return true

## [param stage] 当前舞台，[param obj] 活动物体，[param pixel] 设计像素。检测实际可见网格，翻到卡背或张开书也能抓取。
func _hits(stage:Control,obj:RiftPhysicalObject,pixel:Vector2)->bool:
	if not obj.is_visible_in_tree(): return false
	var ray:Dictionary=stage.ray_for_view(pixel) # 投射与真正负责绘制的机位一致。
	for mesh:Node3D in obj.find_children("*","MeshInstance3D",true,false): # 双面、书脊及打开的封板均使用自身变换。
		if not mesh.is_visible_in_tree() or mesh.mesh==null or absf(mesh.global_basis.determinant())<.0000001: continue
		var inv:=mesh.global_transform.affine_inverse() # 将射线变到本片几何的真实局部空间。
		var hit:Variant=mesh.get_aabb().grow(.012).intersects_ray(inv*Vector3(ray.origin),inv.basis*Vector3(ray.direction)) # 薄片留少许触摸容差。
		if hit!=null: return true
	return false

## [param dt] 帧间隔。返回抓持、收势期间是否继续请求绘制。
func step(dt:float)->bool:
	var stage=stage_ref.get_ref() # 所属舞台。
	var obj:RiftPhysicalObject=stage.get_object(key) if stage!=null else null # 当前检视物可能已离房。
	if obj==null: return false
	var carried:bool=_carry(obj,dt) # 相机方向的离架量随受力平滑接入，停止拖拽后归位。
	var motion:bool=_pose.step(stage,obj,dt) # 书页和镜头从同一时钟取连续姿态。
	if pointer!=-2:
		dwell+=dt
		if not dragged and not fired and dwell>.48:
			fired=true
			stage.held.emit(key)
		return carried or (not dragged and not fired)
	if obj.angle_velocity.length_squared()<.0009:
		obj.angle_velocity=Vector2.ZERO
		return carried or motion
	var damping:float=18.0 if obj.is_book else 14.0 # 书的沉重封板更快耗散；纸卡只留短促收势。
	var decay:float=exp(-damping*dt) # 积分指数衰减，帧率变化时总收势角度一致。
	var speed:Vector2=obj.angle_velocity.limit_length(3.1 if obj.is_book else 4.4) # 最多多转约 10 或 18 度。
	var turn:Vector2=speed*((1.0-decay)/damping) # 当前帧真实的角位移。
	obj.rotation.y+=turn.x
	obj.rotation.x=clampf(obj.rotation.x+turn.y,-.81,.81)
	obj.angle_velocity=speed*decay
	return true

## [param obj] 抓持物，[param dt] 帧秒数。将观察方向换回实物局部，释放后只留短收势。
func _carry(obj:RiftPhysicalObject,dt:float)->bool:
	if not _carrying: return false
	var holding:bool=pointer!=-2 # 拿起和放下都从目前的连续进度起步。
	var level:float=1. if holding else 0. # 放手须完全回到原承面。
	var roll:float=_grip_roll if holding else 0. # 禁止残余手腕角污染锻造或物件的原位置。
	var settle:float=1.-exp(-(17. if obj.is_book else 23.)*dt) # 重书上手更缓，卡牌保持直接。
	var next:float=lerpf(_lift,level,settle) # 与帧率无关的抬手插值。
	_lift=level if absf(next-level)<.004 else next
	var angle:float=lerpf(obj.body.rotation.z,roll,settle) # 手腕起止都带一小段滞后。
	if absf(angle-roll)<.001: angle=roll
	var offset:=obj.global_basis.orthonormalized().inverse()*_lift_axis*_lift*(.195 if obj.is_book else .276) # 真实朝镜头抬起，厚书保持更贴近掌心。
	var changed:bool=not obj.body.position.is_equal_approx(offset) or not is_equal_approx(obj.body.rotation.z,angle) # 静止时允许视口休眠。
	obj.body.position=offset
	obj.body.rotation.z=angle
	_carrying=holding or _lift>0. or angle!=0.
	return changed

## [param obj] 第一次发生真实拖动的物件。点按、长按和逐事件拖动不会反复触发摩擦。
func _grip_sound(obj:RiftPhysicalObject)->void:
	var sfx:=AudioStreamPlayer.new() # 跟随当前商品释放，使用真实纸/皮素材。
	var material: String="leather" if obj.is_book else "paper" # 复用书装已注册的同类接触声。
	sfx.stream=load("res://assets/rift/ui/commerce/sfx/rift_physical_"+material+".ogg")
	sfx.bus=&"SFX"
	sfx.volume_db=-19. if obj.is_book else -20.
	obj.add_child(sfx)
	sfx.finished.connect(sfx.queue_free)
	sfx.play()

## 从现有角度再翻半周，不吸附回最初的正面。
func flip()->void:
	var stage=stage_ref.get_ref() # 当前舞台。
	var obj:RiftPhysicalObject=stage.get_object(key) if stage!=null else null # 检视中的单件。
	if obj==null or pointer!=-2: return
	stage.director.cancel_tail()
	_pose.flip(stage,obj)

## 封皮有独立铰链；合开均从当前开度连续起步。
func open_book()->void:
	var stage=stage_ref.get_ref() # 当前舞台。
	var obj:RiftPhysicalObject=stage.get_object(key) if stage!=null else null # 非书物品没有翻页。
	if obj==null or not obj.is_book or pointer!=-2: return
	stage.director.cancel_tail()
	_pose.open_book(stage,obj)
