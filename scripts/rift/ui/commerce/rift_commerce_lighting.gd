## 房间由定向柔光与静态反射照明；工坊聚光在基础照明上渐进交接近台阴影。
extends Node3D
class_name RiftCommerceLighting

## 灯板在独立第 4 层；两台可见相机均不绘制它们。
const CARDS:int=8
## 商店灯泡的固定世界方向；贴在画中的投影也使用这个方向。
const SHOP_KEY:=Vector3(7.5,5.5,4.2)
## 暖色主灯覆盖所有固定货架。
var key:=DirectionalLight3D.new()
## 偏冷边缘光强调卡芯、压边及纸脊。
var rim:=DirectionalLight3D.new()
## 一盏聚光灯提供局部高分辨率接触影。
var contact:=SpotLight3D.new()
## 当前房间的环境漫射、静态反射天空。
var environment:=Environment.new()
## 单次采样灯板的房间反射探针。
var probe:ReflectionProbe
## 木柜商品使用共享的接触投影；工坊工装保留实时聚光灯影。
var _shop: bool=false
## 工作区常亮的聚光源只用于拥有真实砧台的铁匠房。
var _forge: bool=false

## [param kind] 房间身份，[param display_only] 小型陈列保留灯色，使用低分辨率静态环境反射。
func build(kind:String,display_only:bool=false)->void:
	var holder:=WorldEnvironment.new() # 透明视口保留手绘底图，天空只供反光。
	environment.background_mode=Environment.BG_COLOR
	environment.background_color=Color.BLACK
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	var sky:=Sky.new() # 天空只在载入时滤波；兼容渲染也有长窗与亮边。
	var sky_material:=ShaderMaterial.new() # 静态方向函数不依赖时钟或屏幕。
	sky_material.shader=preload("rift_commerce_sky.gdshader")
	sky_material.set_shader_parameter("forge_reflections",kind=="blacksmith")
	sky.sky_material=sky_material
	sky.process_mode=Sky.PROCESS_MODE_QUALITY
	sky.radiance_size=Sky.RADIANCE_SIZE_128 if kind=="blacksmith" else (Sky.RADIANCE_SIZE_64 if display_only or kind=="shop" else Sky.RADIANCE_SIZE_256)
	environment.sky=sky
	holder.environment=environment
	add_child(holder)
	add_child(key)
	add_child(rim)
	add_child(contact)
	key.layers=7
	rim.layers=7
	contact.layers=1
	contact.light_cull_mask=1
	contact.shadow_enabled=true
	contact.shadow_bias=.13
	contact.shadow_normal_bias=1.15
	contact.shadow_blur=1.30
	contact.spot_range=11.8
	contact.spot_angle=38
	contact.spot_attenuation=1.0
	contact.light_color=Color("fff0dc")
	contact.hide()
	configure(kind)
	if display_only or _shop or _forge: # 工坊是固定灯窗，直接用天空反射，免去整套房间探针图集。
		return
	_panel(Vector3(-3.7,4.9,6.1),Vector3(5.8,.95,.12),Color("ffe5b6"),2.4)
	_panel(Vector3(5.8,1.8,4.2),Vector3(.48,4.3,.11),Color("bdd5e2"),1.5)
	_panel(Vector3(0,-4.8,-1.7),Vector3(9.3,2.8,.10),Color("2c201a"),.46)
	probe=ReflectionProbe.new()
	probe.size=Vector3(22,14,18)
	probe.cull_mask=CARDS
	probe.layers=7
	probe.reflection_mask=7
	probe.intensity=.64
	probe.update_mode=ReflectionProbe.UPDATE_ONCE
	add_child(probe)

## [param kind] 商店为右暖灯，工坊为左暖灯；换房不会添加第二组灯具。
func configure(kind:String)->void:
	var shop:bool=kind=="shop" # 商店光源与画中的右上吊灯同侧。
	_shop=shop
	_forge=kind=="blacksmith"
	environment.ambient_light_color=Color("e2d6bd") if shop else Color("dde0d8")
	environment.ambient_light_energy=.23 if _forge else (.30 if shop else .32)
	key.light_color=Color("ffd9a3") if shop else Color("ffe0ad")
	key.light_energy=.51 if _forge else (1.08 if shop else .72)
	key.position=SHOP_KEY if shop else Vector3(-4,6,7)
	key.look_at(Vector3.ZERO)
	rim.light_color=Color("bbc9c7") if shop else Color("d0e1ec")
	rim.light_energy=.26 if _forge else (.31 if shop else .33)
	rim.position=Vector3(-5 if shop else 5,2,2)
	rim.look_at(Vector3.ZERO)
	contact.light_color=Color("fff2d9") if _forge else Color("fff0dc")
	contact.light_energy=2.22 if _forge else .75
	contact.spot_range=13.8 if _forge else 11.8
	contact.spot_angle=32.5 if _forge else 38.0
	contact.spot_angle_attenuation=1.36 if _forge else 1.0
	var center:=Vector3(-.61,.13,.26) if _forge else (Vector3(3.1,-.5,0) if shop else Vector3(-.8,-.6,-.55)) # 卡面到砧台的光斑用世界坐标。
	contact.position=center+(Vector3(-2.28,4.12,5.65) if _forge else Vector3(2.4 if shop else -2.7,4.7,4.3))
	contact.look_at(center)
	contact.shadow_opacity=0.0 if _forge else 1.0
	contact.shadow_caster_mask=1 if _forge else 0xffffffff
	contact.visible=_forge

## [param enabled] 其它房间只在近景启用聚光。铁匠灯连续点亮，实时影仅由近景视口混合。
func near_light(enabled:bool)->void:
	if not _forge: contact.visible=enabled and not _shop

## [param at] 灯板中心，[param extent] 全尺寸，[param tint] 板色，[param energy] 反射亮度。
func _panel(at:Vector3,extent:Vector3,tint:Color,energy:float)->void:
	var material:=StandardMaterial3D.new() # 探针只捕获本组无光照的布景。
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color=Color(tint.r*energy,tint.g*energy,tint.b*energy)
	var card:=RiftPhysicalMesh.block(self,at,extent,material) # 摄影机明确排除此通道。
	card.layers=CARDS
	card.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.look_at(Vector3.ZERO)
