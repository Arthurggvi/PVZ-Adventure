## 单笔回执的演出生命周期。派生工序各自决定工件、工具与材料的运动，仅共享读数和收束。
extends RefCounted
class_name RiftForgeSequence

## 已经形成与仓储一致的结果。
signal result_formed
## 工具退让，可以处理新输入。
signal interaction_ready
## 已保存工序及其部件引用，不向派生类暴露仓库。
var ctx:Dictionary
## 工作台。
var rig:RiftForgeRig
## 真实主工件。
var main:RiftPhysicalObject
## 工作头。
var head:RiftForgeHeads
## 供料、回收与纸样。
var stock:RiftForgeStock
## 本次临时工具与材料的释放根。
var temp:Node3D
## 单次事件发送器。
var cues:=RiftCommerceCues.new()
## 之前的权威展示快照。
var before:Dictionary
## 之后的权威展示快照。
var after:Dictionary
## 已经提交的材料清单。
var facts:Dictionary
## 受影响的唯一星位或镶片号。
var slot:int
## 独立的形成时刻。
var formed_at:=0.0
## 独立的可再操作时刻。
var ready_at:=0.0
## 已过实际秒数。
var elapsed:=0.0
## 形成事件防重。
var formed:=false
## 交互事件防重。
var ready:=false
## 工件开工时的位置及朝向。
var initial:=Transform3D.IDENTITY
## 停靠位置及姿态。
var parked:=Transform3D.IDENTITY
## 开工时床座铰链的角度，连续加工沿用上次支承姿态。
var bed_start:=0.0
## 开工时的封板角。
var opening:=0.0

## [param context] 已冻结的只读回执与房间内的渲染对象，先装夹再启用时钟。
func begin(context:Dictionary)->void:
	ctx=context
	rig=ctx.rig
	main=ctx.main
	stock=ctx.stock
	facts=ctx.materials
	before=ctx.before
	after=ctx.after
	slot=ctx.slot
	head=rig.heads[rig.selected]
	initial=main.global_transform
	parked=head.root.global_transform
	opening=main.opening
	bed_start=rig.hinge.rotation.x
	temp=rig.m.joint(rig,Vector3.ZERO)
	temp.name="WorkInProgress"
	cues.build(rig,temp,not bool(before.get("optional_rendering_disabled",false)))
	setup()
	sample(0.0)

## 派生工序制造专用夹具，并设置其形成和退出时刻。
func setup()->void:
	pass

## [param sec] 自主工作开始至今的实际秒数。派生工序只推进物理部件。
func sample(sec:float)->void:
	pass

## [param seconds] 自上一帧经过的时间，越过击点时仍按顺序结算两个独立事件。
func advance(seconds:float)->void:
	if ready: return
	var next:=minf(ready_at,elapsed+maxf(0.0,seconds)) # 跨帧时先采样形成时刻，再继续退场。
	if ready_at-next<.000001: next=ready_at
	if not formed and next>=formed_at:
		elapsed=formed_at
		sample(elapsed)
		form_result()
		formed=true
		result_formed.emit()
	elapsed=next
	sample(elapsed)
	if elapsed > ready_at - .14: head.soften_joints(smoothstep(ready_at - .14, ready_at, elapsed)) # 完成后只收最后一截机械关节的余量。
	if next>=ready_at:
		ready=true
		head.root.global_transform=parked
		rig.at(rig.selected,rig.ready_point())
		temp.hide()
		temp.queue_free()
		interaction_ready.emit()

## 对当前真实主件应用最终描述，空回执和纸样动作由各自分支处理。
func form_result()->void:
	if not after.is_empty(): main.apply_result(after)

## 安静推进至已提交的结果与机构退场；不会重新付款或取随机数。
func finish_now()->void:
	if ready: return
	cues.muted=true
	advance(ready_at+.001)

## [param a]、[param b] 起止秒，[param t] 采样秒数；返回平滑夹紧或移位进度。
func phase(a:float,b:float,t:float)->float:
	return smoothstep(a,b,t)

## [param role]、[param i] 工件局部锚，返回不受镜头平移干扰的真实工作点。
func point(role:String,i:int=-1)->Vector3:
	return main.to_global(main.anchor(role,maxi(0,i)))

## 返回以工件表面法线为工具 Y 轴的一组正交轴。
func tool_axes()->Basis:
	var board:=main.global_basis.orthonormalized() # X 横过工件，工具 Z 指向纸面下缘。
	return Basis(board.x,board.z,-board.y)

## [param target] 当前工作点，[param axes] 工具坐标，[param weight] 相对待命位的滑车装入比例。
func drive(target:Vector3,axes:Basis,weight:float=1.0)->void:
	head.root.global_basis=parked.basis.orthonormalized().slerp(axes.orthonormalized(),weight)
	rig.at(rig.selected,parked.origin.lerp(target,weight))

## [param at] 触发时刻，[param t] 采样秒数，[param id] 声光身份，[param pos] 真实声源，[param level] 强度。
func hit(at:float,t:float,id:String,pos:Vector3,level:float=1.0)->void:
	if t>=at: cues.emit_once(id,pos,level)

## [param tilt] 床架角度，[param grip] 夹紧量，[param load] 装夹进度，[param strain] 击点传给床托的实际位移。
func support(tilt:float,grip:float,load:float,strain:Vector3=Vector3.ZERO)->void:
	var align: float = smoothstep(0.0, .55, load) # 卡角和书页转动时，中心停在安全检视点。
	var seat: float = smoothstep(.55, 1.0, load) # 转正后再向支承中心移动。
	var center: Vector3 = rig.bed(tilt, grip * smoothstep(.90, 1.0, seat), strain) # 快落稳时才合拢夹具，给卡边让行。
	main.global_position = initial.origin.lerp(center, seat)
	main.quaternion = initial.basis.orthonormalized().get_rotation_quaternion().slerp(Quaternion(Vector3.RIGHT, tilt), align)
	if main.is_book: main.set_opening_silent(opening * (1.0 - align))

## [param descriptor] 已保存的新描述。建立隐藏的制件样模，可读取新装五金和准确的最终局部坐标。
func pattern(descriptor:Dictionary)->RiftPhysicalObject:
	var model:=RiftPhysicalObject.new() # 机器样模不纳入交互或权威库存。
	temp.add_child(model)
	model.hide()
	model.configure(descriptor)
	model.global_transform=main.global_transform
	return model
