## 热辊上的一张薄膜。真实卷轴位置驱动网格，两种透明颜色共用房间已有的普通材质路径。
extends MeshInstance3D

## 整张薄膜展平的世界尺寸。
var _extent: Vector2
## 膜卷每圈增加的实际厚度。
var _gauge: float
## 仅在可见工序内更新的窄条网格。
var _strip := ImmediateMesh.new()
## 未进入热辊的暖金涂层。
var _foil: StandardMaterial3D
## 已完成转印的透明基膜。
var _carrier: StandardMaterial3D

## [param host] 一次性工装根，[param extent] 展平尺寸，[param gauge] 单层厚度。
func build(host: Node3D,extent: Vector2,gauge: float) -> void:
	name="PeelFoil"
	_extent=extent
	_gauge=gauge
	mesh=_strip
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 两种面沿用场内软影的轻量透明材质。薄膜颜色由实际光向计算。
	var common: Material=RiftPhysicalLight.shadow_mesh().surface_get_material(0)
	_foil=common.duplicate() as StandardMaterial3D
	_foil.albedo_texture=null
	_foil.render_priority=0
	_carrier=_foil.duplicate() as StandardMaterial3D
	host.add_child(self)

## [param lay] 铺入比例，[param roll] 已转印比例，[param peel] 收卷比例。
## [param spool] 卷轴世界中心，[param radius] 卷芯半径，[param lens] 当前实际镜头。
func wind(lay: float,roll: float,peel: float,spool: Vector3,radius: float,lens: Camera3D) -> void:
	if not visible: return
	var apparent := (lens.global_position-global_position).normalized() # 观察方向决定透明度和反光。
	var normal := global_basis.z.normalized() # 外露平面朝观察侧。
	var warm := Vector3(-.31,.56,.77) # 取工作灯在台面左上方的方向。
	var side := Vector3(.88,.35,.35) # 后侧冷灯只抬亮少量金边。
	var rim: float=pow(clampf(1.0-absf(normal.dot(apparent)),0.0,1.0),2.8) # 掠角让基膜仍有可见轮廓。
	var lit: float=.51+.53*maxf(normal.dot(warm),0.0)+.12*maxf(normal.dot(side),0.0) # 与工位暖光同侧。
	var shine: float=pow(maxf(normal.dot((warm+apparent).normalized()),0.0),38.0) # 热辊前的薄层金属高光。
	var brass: Color=Color("b7a06c")*lit+Color(.61,.39,.15)*(.73*shine+.12*rim) # 保留暖金箔的表面质感。
	var clear: Color=Color(.55,.62,.60)*(.57+.34*lit)+Color(.25,.30,.35)*(.38*shine+.17*rim) # 转印后的透明聚酯仍有掠光。
	_foil.albedo_color=Color(brass,.65+.13*rim)
	_carrier.albedo_color=Color(clear,.075+.43*rim)
	var fold: float=_extent.x*(.5-peel) # 卷起开始于正在后退的接触点。
	var reel: Vector3=to_local(spool) # 与实装收箔轴同坐标，可跨近景角度。
	var height: float=maxf(.002,reel.z) # 至少保留一段物理弯半径。
	var arc_radius: float=maxf(.002,(height+radius)*.5) # 起揭处转过半圆。
	var bridge: float=maxf(0.0,fold-reel.x) # 半圆顶端到卷芯的切线距离。
	var ends: float=clampf(lay*1.12,0.0,1.0) # 伸出供料口的真实前沿。
	var transferred: float=clampf(roll*1.018-.009,0.0,ends) # 热辊左边只剩透明基膜。
	_strip.clear_surfaces()
	_section(0.0,transferred,_carrier,lay,fold,arc_radius,bridge,reel.x,height,radius)
	_section(transferred,ends,_foil,lay,fold,arc_radius,bridge,reel.x,height,radius)

## [param start]、[param end] 薄膜归一化区间，[param material] 该段涂层，[param lay] 铺入比例。
## [param fold] 起揭位置，[param bend] 起揭半径，[param bridge] 切线直段，[param reel_x]、[param height] 卷芯轴心，[param radius] 卷芯半径。
func _section(start: float,end: float,material: StandardMaterial3D,lay: float,fold: float,bend: float,bridge: float,reel_x: float,height: float,radius: float) -> void:
	if end-start<.0001: return
	var columns: int=maxi(1,ceili((end-start)*64.0)) # 即使卷起一圈也不需要每帧重建旧厚片的上千个顶点。
	var arch: float=PI*bend # 半圆与切线的交界长度。
	var rim_vertices:=PackedVector3Array() # 两面共享同次采样，保留已有透明材质的背面裁剪方式。
	rim_vertices.resize((columns+1)*2)
	_strip.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,material)
	for column: int in columns+1: # 同一段两侧共用计算后的折弯坐标。
		var u: float=lerpf(start,end,float(column)/columns) # 映射回完整原膜。
		var x: float=_extent.x*(u-.5) # 局部横坐标。
		var z: float=0.0 # 还未被掀起的一段平贴书封。
		var distance: float=x-fold # 折线之后顺次经过半圆、切线、卷层。
		if distance>0.0:
			if distance<arch:
				var angle: float=distance/bend # 起揭半圆。
				x=fold+bend*sin(angle)
				z=bend*(1.0-cos(angle))
			elif distance<arch+bridge:
				x=fold-(distance-arch)
				z=2.0*bend
			else:
				var coil: float=(distance-arch-bridge)/radius # 卷芯上的实际弧度。
				var wound: float=radius+_gauge*coil/TAU # 后一圈稍叠在上一层外面。
				x=reel_x-wound*sin(coil)
				z=height+wound*cos(coil)
		var lift: float=(1.0-lay)*.047*_extent.x*u*u # 未夹住的膜角略高于封面。
		rim_vertices[column*2]=Vector3(x,-_extent.y*.5,z+lift)
		rim_vertices[column*2+1]=Vector3(x,_extent.y*.5,z+.5*lift)
		_strip.surface_add_vertex(rim_vertices[column*2])
		_strip.surface_add_vertex(rim_vertices[column*2+1])
	# 两个重复端点连接正反条带，不出现跨到另一端的可见三角形。
	_strip.surface_add_vertex(rim_vertices[-1])
	_strip.surface_add_vertex(rim_vertices[1])
	for column: int in columns+1: # 反向绕序使卷到背面的片段仍保持真实遮挡。
		_strip.surface_add_vertex(rim_vertices[column*2+1])
		_strip.surface_add_vertex(rim_vertices[column*2])
	_strip.surface_end()
