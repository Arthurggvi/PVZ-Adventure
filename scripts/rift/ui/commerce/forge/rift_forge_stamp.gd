## 弹簧储能、越死点、短程冲印与两级回弹；工件只有软衬和卡芯响应击点。
extends RiftForgeSequence

## 星坯贴在下模之上，成型后直接交给真实星章。
var blank:Node3D
## 下模压印圈。
var mark:Node3D
## 真实卡芯的松弛位置。
var core:Node3D
## 卡芯初始厚度方向位置。
var core_z:=0.0

## 制备无字星坯与压模，不提前绘制已保存的新星级。
func setup()->void:
	formed_at=.82
	ready_at=1.35
	blank=RiftForgeCast.star(rig.m,temp,Vector3.ZERO,.071,rig.m.BRASS)
	var ring:=TorusMesh.new() # 细闸线套在星尖外周。
	ring.inner_radius=.079
	ring.outer_radius=.094
	ring.rings=28
	ring.ring_segments=6
	mark=rig.m.part(temp,ring,Vector3.ZERO,rig.m.COPPER)
	core=main.part("core")
	if core==main.body: core=null
	if core!=null: core_z=core.position.z

## [param sec] 主时钟不冻结；只对冲头在接触处保留短暂停留。
func sample(sec:float)->void:
	var strain: float = phase(.556,.580,sec) - phase(.612,.700,sec) # 下模与软垫在冲头闭合后才吃力和回弹。
	support(lerpf(bed_start,-.98,phase(0,.21,sec)),phase(.025,.22,sec)*(1.-phase(.92,1.29,sec)),phase(0,.22,sec),Vector3(0,-.047,.026)*strain)
	var axes:=tool_axes() # 定位销垂直于星带。
	var target:=point("star",slot) # 沿新星实际槽位压合。
	var charge:=phase(.22,.514,sec) # 压簧提前蓄满，短暂等待偏心杆过死点。
	var flight: float = clampf((sec - .51) / .048, 0.0, 1.0) # 加速度累积到压模接触前的最后一段。
	var plunge: float = flight * flight # 触底立即停，不把敲击缓入成压下去。
	var return_ram:=phase(.59,.652,sec)-.25*phase(.656,.70,sec)+.25*phase(.70,.78,sec) # 主要回弹和很小的复震。
	var grip:=charge*(1.-phase(.72,1.14,sec)) # 手柄慢于冲头复位。
	var ram:Node3D=head.joints.Ram # 接触位置由真实滑块承担。
	var spring:Node3D=head.joints.Spring # 调节真实螺旋钢丝的节距。
	var lever:Node3D=head.joints.Lever # 回扣柄与铜轴同轴旋转。
	lever.rotation.z=-.53*grip+.77*phase(.514,.559,sec)*(1.-phase(.64,1.20,sec))
	spring.scale.y=1.-.54*grip+.18*plunge*(1.-return_ram)
	spring.position.y=.19+.135*grip-.036*plunge*(1.-return_ram)
	ram.position.y=.12*charge-.238*plunge+.191*return_ram-.073*phase(.83,1.12,sec)
	var clearance:=.122+.17*(1.-phase(.03,.21,sec)) # 闭模时恰剩星坯厚度。
	drive(target+axes.y*clearance,axes,phase(0,.215,sec)*(1.-phase(.90,1.31,sec)))
	if core!=null: core.position.z=core_z-.019*strain
	blank.global_basis=main.global_basis.orthonormalized()
	blank.global_position=target+axes.y*(.014-.012*strain)
	blank.visible=sec>.15 and sec<formed_at
	mark.global_position=target+axes.y*.003
	mark.global_basis=axes.scaled(Vector3.ONE*(.87+.13*strain))
	mark.visible=sec>.553 and sec<formed_at+.09
	hit(.19,sec,"stamp_locate",target,.43)
	hit(.31,sec,"spring_load",target,.56)
	hit(.558,sec,"stamp_impact",target,1.06)
	hit(.587,sec,"bed_thud",target,.82)
	hit(1.08,sec,"lever_return",head.root.global_position,.55)

## 已经成型后只更新星级，弹药和其他镶片保持原实例。
func form_result()->void:
	if not after.is_empty(): main.apply_result(after,["star"])
	if core!=null: core.position.z=core_z
