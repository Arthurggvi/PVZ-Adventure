## 房间工序调度器。一次成功回执创建一台独立机构，将形成、可交互与观察结束分别通知页面。
extends RefCounted
class_name RiftForgeCycle

## 本次保存结果已经在实物上形成。
signal result_formed
## 夹具退出并恢复操作。
signal interaction_ready
## 可取消观察尾段结束。
signal presentation_settled
## 实体机床。
var rig:RiftForgeRig
## 跨页面刷新的回收书、弹药及纸样。
var stock:=RiftForgeStock.new()
## 当前一次性机构。
var sequence:RiftForgeSequence
## 房间绑定的工作时钟。
var clock:Tween
## 旧时间读数，只用于将绝对时刻转为实际秒增量。
var last_time:=0.0
## 原房间刷新回调。
var finished:Callable
## 中途退出时不再驱动观察段或页面回调。
var closing:=false
## 导演的尾段是否属于本工序。
var observing:=false
## 工序脚本按真实的命令选择；书与词条的淬质共用热辊机。
const KITS:Dictionary={
	"upgrade":preload("res://scripts/rift/ui/commerce/forge/rift_forge_stamp.gd"),
	"fusion":preload("res://scripts/rift/ui/commerce/forge/rift_forge_laminate.gd"),
	"enchant":preload("res://scripts/rift/ui/commerce/forge/rift_forge_inlay.gd"),
	"extract":preload("res://scripts/rift/ui/commerce/forge/rift_forge_extract.gd"),
	"upgrade_book":preload("res://scripts/rift/ui/commerce/forge/rift_forge_finish.gd"),
	"upgrade_affix":preload("res://scripts/rift/ui/commerce/forge/rift_forge_finish.gd"),
	"reroll":preload("res://scripts/rift/ui/commerce/forge/rift_forge_proof.gd")}

## [param machine] 房间唯一机台；在本地导演上监听观察段结束。
func build(machine:RiftForgeRig)->void:
	rig=machine
	stock.build(rig)
	rig.stage.director.presentation_settled.connect(_settled)

## [param cmd] 权威已接受命令，[param facts] 材料/槽位/候选，[param new_face] 已保存事实，[param done] 仅在解除夹持后回调一次。
func start(cmd:String,facts:Dictionary,new_face:Dictionary,done:Callable)->void:
	observing=false
	rig.stage.director.cancel_tail()
	closing=false
	var rail: Tween = rig.switching # 允许玩家提前下单，真实开工等这一把工具锁住再衔接。
	if rail != null and rail.is_running():
		await rail.finished
	else:
		# 事务落盘先交还按压帧，随后才建立工序专用的网格和印版。
		await rig.get_tree().process_frame
	if closing or not is_instance_valid(rig) or not rig.is_inside_tree(): return
	var main:=rig.stage.get_object("forge_main") # 开工时已经锁定的实际工件。
	if main==null or not KITS.has(cmd):
		if done.is_valid(): done.call()
		return
	if clock!=null and clock.is_valid(): clock.kill()
	if sequence!=null and not sequence.ready: finish_now()
	closing=false
	rig.use_book(main.is_book,main.scale.x)
	main.angle_velocity=Vector2.ZERO
	var materials:=facts.duplicate(true) # 房间可以立即开始处理下一份仓储快照。
	var old:=main.data.duplicate(true) # 真实星、词条及插槽独立读取。
	var index:=int(materials.get("affix",-1)) # 安装新槽时才使用尾部位置。
	if cmd in ["upgrade","fusion"]: index=int(old.get("stars",0))
	elif index<0: index=Array(old.get("affixes",[])).size()
	stock.prepare(materials)
	var context:Dictionary={"rig":rig,"main":main,"stock":stock,"action":cmd,"slot":index,"before":old,"after":new_face.duplicate(true),"materials":materials,"pending":materials.get("pending",{}),"anchors":rig.site.anchors} # 工序只消费回执。
	sequence=KITS[cmd].new()
	sequence.result_formed.connect(result_formed.emit,CONNECT_ONE_SHOT)
	sequence.interaction_ready.connect(_ready.bind(cmd),CONNECT_ONE_SHOT)
	finished=done
	last_time=0
	rig.stage.director.enter(main,cmd)
	sequence.begin(context)
	rig.stage.wake(sequence.ready_at+.40)
	clock=rig.create_tween()
	clock.tween_method(_tick,0.,sequence.ready_at,sequence.ready_at)

## [param t] 原生补间的绝对秒数；补间掉帧也越过正确的物理边界。
func _tick(t:float)->void:
	var dt:=maxf(0.0,t-last_time) # 不用显示帧数近似工序时间。
	last_time=t
	sequence.advance(dt)

## [param cmd] 已经收势的工序。纸样由玩家决定观察时长。
func _ready(cmd:String)->void:
	if closing: return
	var callback:=finished # 先移走旧回调，防止在房间刷新中重复执行。
	finished=Callable()
	observing=cmd!="reroll"
	if observing: rig.stage.director.observe(.35)
	interaction_ready.emit()
	if callback.is_valid(): callback.call()

## 转发当前工序的观察结束，仅导演持有尾段。
func _settled()->void:
	if observing:
		observing=false
		presentation_settled.emit()

## 冻结已提交工序的可见位置。离场镜头独占取景，等待中的开工不会重新夺走镜头。
func stop_motion() -> void:
	closing=true
	finished=Callable()
	if clock!=null and clock.is_valid(): clock.kill()
	observing=false
	if is_instance_valid(rig) and is_instance_valid(rig.stage): rig.stage.director.cancel_tail()

## 房间销毁时安静收束成最新权威状态，不在退出回调中重画已释放页面。
func finish_now()->void:
	stop_motion()
	if sequence!=null and not sequence.ready:
		if is_instance_valid(sequence.main) and sequence.main.is_inside_tree() and is_instance_valid(sequence.temp) and sequence.temp.is_inside_tree(): sequence.finish_now()
		elif is_instance_valid(sequence.main) and not sequence.after.is_empty() and sequence.ctx.action!="reroll": sequence.main.apply_result(sequence.after)
