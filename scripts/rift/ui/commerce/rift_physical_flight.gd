## 已成交物品脱离可交互字典后，飞行节点独立保存其姿态与回调；不同货品可同时收尾。
extends Node3D
class_name RiftPhysicalFlight

## 房间共用的拟音并发与音量设置。
const SOUND:=preload("res://scripts/rift/ui/production/rift_commerce_sound.gd")
## 起跳边缘只发声一次。
var sounded:bool=false
## 本次离手拟音；购买声同时标记商店的箔屑和收纳回执。
var _cue:String
## 正在离台的物件。
var item:RiftPhysicalObject
## 随高度变化的接触投影。
var patch:MeshInstance3D
## 动作主人的弱引用，离房后不再回调。
var stage_ref:WeakRef
## 已成功扣款的一次性收尾。
var done:Callable
## 起抛时真实的位置。
var start:Vector3
## 起抛时真实的欧拉角。
var angles:Vector3
## 输入手感留下的初始角速度。
var speed:Vector2
## 起抛时的书封开度，允许已打开的书承接本次抛物。
var initial_open:float=0.0
## 当前飞行秒数。
var elapsed:float=0.0
## 少量金箔边屑及其独立速度。
var sparks:Array[Dictionary]=[]

## [param stage] 舞台，[param obj] 实物，[param shadow] 投影，[param callback] 安全的结束通知，[param cue] 离手拟音。
func launch(stage:Control,obj:RiftPhysicalObject,shadow:MeshInstance3D,callback:Callable,cue:String="buy")->void:
	stage_ref=weakref(stage)
	item=obj
	patch=shadow
	done=callback
	_cue=cue
	start=item.position
	angles=item.rotation
	initial_open=item.opening
	speed=item.angle_velocity
	if _cue=="buy" and not bool(item.data.get("optional_rendering_disabled",false)): _burst()
	stage.wake(1.2)

## 箔屑从真实卡边朝外散开，金白色短促至多十二片。
func _burst()->void:
	var gold:=RiftPhysicalInk.solid(Color("f0c57a"),.42,.30) # 随灯闪过的一次性金箔。
	var pearl:=RiftPhysicalInk.solid(Color("fff2d3"),.15,.39) # 较少量的白色碎纸。
	for i in 12: # 只覆盖局部边缘，不刷满画面。
		var angle:=TAU*i/12.0+.22 # 沿外轮廓均匀布点。
		var ray:=Vector2(cos(angle),sin(angle)) # 局部出射方向。
		var edge:=ray/maxf(absf(ray.x)/1.16,absf(ray.y)/1.62) # 实际圆角卡外沿。
		var pos:=item.transform*Vector3(edge.x,edge.y,.055) # 已翻背或侧面时仍跟从边缘。
		var piece:=RiftPhysicalMesh.block(self,pos,Vector3(.022,.09 if i%3 else .052,.015)*item.scale.x,gold if i%3 else pearl) # 有体积小片。
		piece.rotation.z=-angle
		var v:=item.basis*Vector3(ray.x*1.64,ray.y*1.49,.35+(i%3)*.23) # 与出射侧边方向一致。
		sparks.append({"part":piece,"pos":pos,"v":v,"span":.22+.045*(i%4)})

## [param delta] 帧秒数。纸卡与书共用重力，书的向上冲量及角速度较低。
func _process(delta:float)->void:
	if not is_instance_valid(item): queue_free(); return
	elapsed+=delta
	var t:=maxf(0.0,elapsed-.048) # 边缘短促蓄力后自由飞行。
	if not sounded and t>0:
		sounded=true
		SOUND.contact(stage_ref.get_ref(),_cue)
	var kick:=7.1 if item.is_book else 8.85 # 书重，初始线速度较低。
	var y:=kick*t-19.8*t*t # 重力加速度 39.6 舞台单位/秒²。
	var sign_y:=signf(speed.x) if absf(speed.x)>.18 else 1.0 # 保留最后的甩动方向。
	var spin:=3.9 if item.is_book else 7.5 # 书的角惯量更大。
	var carry:float=(1.0-exp(-3.2*t))/3.2 # 收到的原始角速度连续衰减。
	item.position=start+Vector3(.25*t,y,.84*t)
	item.rotation=angles+Vector3(speed.y*carry-.58*t,speed.x*carry+sign_y*spin*t*(1.0-exp(-10.0*t)),sign_y*(-.39 if item.is_book else -.72)*t)
	if item.is_book:
		var flutter:=sin(PI*clampf(t/.24,0,1)) # 纸张先轻颤，书板保留原开启状态。
		item.opening=clampf(initial_open+(.075 if initial_open<.5 else -.04)*flutter,0,1)
		item.body.rotation.x=.032*flutter
	if is_instance_valid(patch):
		RiftPhysicalLight.shade(patch,start+Vector3(.25*t,0,0),item.scale.x,maxf(0,y))
		patch.visible=y>-.21
	for spark:Dictionary in sparks: # 飞散后收缩到零，不驻留渲染。
		var p:Node3D=spark.part # 独立碎屑的局部节点。
		var st:=maxf(0.0,elapsed-.012) # 与边缘发力有极小错时。
		p.position=spark.pos+spark.v*st+Vector3.DOWN*st*st*2.0
		p.rotation.z+=delta*5.0
		p.scale=Vector3.ONE*clampf(1.0-st/float(spark.span),.001,1.0)
		p.visible=st<float(spark.span)
	var stage=stage_ref.get_ref() # 只有仍在显示的房间才收到结算结束。
	if elapsed>1.14 or (t>.36 and stage!=null and stage.screen(item.position).y>810+190*item.scale.x):
		if _cue=="buy" and stage!=null and stage.is_inside_tree() and not stage.is_queued_for_deletion(): stage.collected.emit(str(item.data.kind))
		item.queue_free()
		if is_instance_valid(patch): patch.queue_free()
		if stage!=null: stage.wake(.08)
		if stage!=null and done.is_valid(): done.call()
		queue_free()
