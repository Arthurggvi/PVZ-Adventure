## 台缘上唯一的加工压柄。原生报价热区和真实金工件共用一次触发。
extends RefCounted

## 固定视口上的压柄基点，近景时深度和侧料一致。
const MOUNT := Vector2(1018,710)
## 站直状态与压下时比它多转的弧度。
const REST: float = -.29
## 压柄绕固定铰轴旋转。
var pivot: Node3D
## 承重轴座和它投在台缘上的接触影。
var root: Node3D
## 铜套独占自己的暖色反光，工位其它金工件仍用原材质。
var sleeve: ShaderMaterial
## 下沿自己的固定视口更新请求。
var stage: RiftPhysicalStage
## 本次点击左侧费用或右侧实物，按下和抬起的原生入口都相同。
var input: Button
## 只在发生动作时分配一条有限长的补间。
var motion: Tween

## [param rig] 同一机台的材质和光照，[param button] 与实物对准的实际加工入口。
func build(rig: RiftForgeRig,button: Button) -> void:
	stage=rig.stage
	input=button
	var metal:=rig.m # 延续真实工具的铸铁、黄铜和车木。
	root=metal.joint(rig,stage.point(MOUNT,.43))
	root.name="ForgePressHandle"
	var shade:=RiftPhysicalLight.shadow(root) # 从轴根向右下铺开的小半影。
	shade.position=Vector3(.11,-.175,-.23)
	shade.scale=Vector3(.48,.62,1.0)
	metal.block(root,Vector3(0,-.076,-.02),Vector3(.57,.24,.23),metal.IRON)
	metal.rod(root,Vector3(-.16,.003,-.04),Vector3(.16,.003,-.04),.155,metal.STEEL)
	metal.bolt(root,Vector3(-.193,-.081,.099),.044)
	metal.bolt(root,Vector3(.193,-.081,.099),.044)
	pivot=metal.joint(root,Vector3(0,.016,.08))
	pivot.rotation.z=REST
	var stem:=metal.rod(pivot,Vector3.ZERO,Vector3(0,.545,.092),.052,metal.BRASS) # 真实铜杆会跟随轴转。
	sleeve=stem.material_override.duplicate() as ShaderMaterial
	stem.material_override=sleeve
	metal.rod(pivot,Vector3(0,.437,.073),Vector3(0,.556,.094),.077,metal.GOLD)
	metal.rod(pivot,Vector3(-.158,.554,.100),Vector3(.169,.554,.100),.106,metal.WOOD)
	metal.rod(pivot,Vector3(-.17,.554,.100),Vector3(-.143,.554,.100),.084,metal.BRASS)
	metal.rod(pivot,Vector3(.154,.554,.100),Vector3(.175,.554,.100),.084,metal.BRASS)
	stage.set_layer(root,stage.SHELF)
	input.button_down.connect(_press)
	input.button_up.connect(release)
	for change: Signal in [input.mouse_entered,input.mouse_exited,input.focus_entered,input.focus_exited]: # 只提亮实际金属。
		change.connect(light)
	input.visibility_changed.connect(_visibility)

## 同一入光边只在当前报价可执行时回应。
func light() -> void:
	var warmth: float=.07 if input.disabled else (.94 if input.is_hovered() or input.has_focus() else .31) # 左侧读数之后的下一处暖色反光。
	sleeve.set_shader_parameter("selection_glint",warmth)
	stage.request_layout_update()

## 点击区在模型移动时仍留在同一个基座。
func _press() -> void:
	_move(REST-.91,.087,Tween.TRANS_CUBIC)

## 松手或确认收件后的短弹回。
func release() -> void:
	_move(REST,.235,Tween.TRANS_BACK)
	light()

## [param angle] 目标轴角，[param seconds] 此段秒数，[param curve] 按下及回弹的机械运动曲线。
func _move(angle: float,seconds: float,curve: Tween.TransitionType) -> void:
	if motion!=null and motion.is_valid(): motion.kill()
	if is_equal_approx(pivot.rotation.z,angle): return
	motion=pivot.create_tween().set_trans(curve).set_ease(Tween.EASE_OUT)
	motion.tween_property(pivot,"rotation:z",angle,seconds)
	stage.request_layout_update(seconds+.03)

## 洗炼待决定时将这笔收费的动作随报价一同收起。
func _visibility() -> void:
	root.visible=input.is_visible_in_tree()
	stage.request_layout_update()
