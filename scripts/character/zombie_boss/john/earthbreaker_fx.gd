## 震击原生演出：15.5 秒物理时钟、8.4 秒落脚、9.42 秒黑洞爆发；复用场景纹理。
extends Node2D
## 熔炉与镜头借用管理器。
const SceneLink:=preload("res://scripts/character/zombie_boss/john/earthbreaker_scene_link.gd")
## 钢梁传导网格类型。
const Conduction:=preload("res://scripts/character/zombie_boss/john/earthbreaker_conduction.gd")
## 盘面喷发绘制类型。
const Eruption:=preload("res://scripts/character/zombie_boss/john/earthbreaker_eruption.gd")
## 前景电能绘制类型。
const Foreground:=preload("res://scripts/character/zombie_boss/john/earthbreaker_foreground.gd")
## 解析压力波材质。
const FIELD:=preload("res://shaders/character/john/earthbreaker_field.gdshader")
## 覆盖战斗舞台的世界矩形。
const RECT:=Rect2(-300.,-100.,1800.,950.)
## 必须由实际形变网格提供的身体锚点名。
const REQUIRED:=["ltank","rtank","lshoulder_base","tube","core","hip","lthigh","lknee","lankle","lheel","ltoe","rheel","rtoe"]
## 借用并恢复原生场景状态。
var _scene:=SceneLink.new()
## 位于战斗角色后面的世界画布。
var _back:CanvasLayer
## 位于角色前、HUD 后面的世界画布。
var _front:CanvasLayer
## 本次动作的钢梁传导实例。
var _conduction:Conduction
## 本次动作的透镜喷发实例。
var _eruption:Eruption
## 本次动作的前景几何实例。
var _foreground:Foreground
## 解析压力波的固定绘制矩形。
var _field:ColorRect
## 仅供本动作使用的压力波参数材质。
var _field_mat:ShaderMaterial
## 唯一的全画面曝光脉冲层。
var _flash:ColorRect
## 冲击起始帧锁定的世界接触位置。
var _foot:=Vector2.ZERO
## 是否绑定真实熔炉钢板；其它场景不出现虚假的建筑光流或黑洞。
var _stage_bound:=false
## 防止重复构建冲击传导路径。
var _impact_started:=false
## 原预览特效到实际角色尺度的换算。
var _unit:=1.3020833333
## 供角色受光读取的压暗强度。
var dark_value:=0.
## 供角色受光读取的黑洞喷发强度。
var burst_value:=0.

## 创建固定前后景画布，复用正式场景纹理并记录角色尺度。
## [param presentation] 现有约翰表现节点，提供实际世界缩放与关卡归属。
## [param game] 当前主战斗场景；未绑定熔炉时不绘制建筑和黑洞效果。
func setup(presentation:Node2D,game:Node,activate_scene:bool=true)->void:
	if is_instance_valid(_front):return
	if activate_scene:_scene.setup(presentation,game)
	_unit=clampf(absf(presentation.global_scale.x)/.465,.8,2.)
	var stage:Node=game.get_node_or_null("CanvasLayerBG/BoardArt") if is_instance_valid(game) else null # stage：当前战斗场景的实际舞台美术节点。
	var platform:Texture2D=stage.get("platform_texture") as Texture2D if is_instance_valid(stage) and stage.has_method("set_john_visual") else null # platform：借用已有钢板纹理及其透明遮罩，不复制像素。
	_stage_bound=platform!=null
	_back=_layer(-8);_front=_layer(2)
	_conduction=Conduction.new();_back.add_child(_conduction);_conduction.setup(platform)
	_eruption=Eruption.new();_back.add_child(_eruption);_eruption.setup(platform)
	_field_mat=ShaderMaterial.new();_field_mat.shader=FIELD
	_field=ColorRect.new();_field.position=RECT.position;_field.size=RECT.size
	_field.mouse_filter=Control.MOUSE_FILTER_IGNORE;_field.material=_field_mat;_front.add_child(_field)
	_foreground=Foreground.new();_front.add_child(_foreground)
	_flash=ColorRect.new();_flash.position=RECT.position;_flash.size=RECT.size
	_flash.mouse_filter=Control.MOUSE_FILTER_IGNORE;_flash.color=Color(.99,.91,1.,0.);_front.add_child(_flash)
	_back.hide();_front.hide();_impact_started=false

## [param presentation]和[param game]只在正式零帧取得场景租约；准备取消不会恢复别人的镜头/材质。
func activate(presentation:Node2D,game:Node)->void:
	_scene.setup(presentation,game)

## 创建跟随实际镜头的世界画布。
## [param index] CanvasLayer 的绘制层级，控制角色与 HUD 之间的前后关系。
func _layer(index:int)->CanvasLayer:
	var layer:=CanvasLayer.new();layer.layer=index;layer.follow_viewport_enabled=true # layer：跟随实际镜头的当前画布实例。
	add_child(layer);return layer

## 同步身体汇流、一次性落脚、建筑传导、黑洞喷发和曝光。
## [param t] 完整震击动作的物理时间，单位秒。
## [param world_anchors] 同一帧实际形变后的身体世界坐标锚点字典。
func advance(t:float,world_anchors:Dictionary)->void:
	if not is_instance_valid(_front):return
	for key:String in REQUIRED: # key 为必须由实际姿态提供的锚点名称。
		if not world_anchors.has(key):return
	_back.visible=_stage_bound;_front.show();_scene.advance(t)
	dark_value=_scene.controls.x;burst_value=_scene.controls.z
	if not _impact_started:
		_foot=(world_anchors.ltoe+world_anchors.lheel)*.5
		if t>=8.4:
			_impact_started=true
			if _stage_bound:_conduction.start(_foot)
	_conduction.advance(t);_eruption.advance(t)
	_foreground.advance(t,world_anchors,_foot,_unit)
	_field_mat.set_shader_parameter("action_time",t);_field_mat.set_shader_parameter("foot",_foot)
	_field.visible=t>=8.4 and t<13.9
	var a:=t-8.4;var flash:=.63*SceneLink.bell(a,.016,.035)+.30*SceneLink.bell(a,1.02,.065) # a：相对落脚时刻的物理时间，单位秒；flash：落脚及黑洞爆发的单次全画面曝光强度。
	_flash.color=Color(.99,.91,1.,flash);_flash.visible=flash>.002

## The same locked foot used by the rendered pressure wave, only after ground contact.
func impact_foot() -> Vector2:
	return _foot if _impact_started else Vector2.INF

## 完成、打断或离场时恢复共享状态并释放本动作的画布与资源引用。
func stop()->void:
	_scene.stop()
	for layer:CanvasLayer in [_back,_front]: # layer 为需要隐藏并释放的前景或后景画布。
		if is_instance_valid(layer):layer.hide();layer.queue_free()
	_back=null;_front=null;_conduction=null;_eruption=null;_foreground=null
	_field=null;_field_mat=null;_flash=null;_impact_started=false;dark_value=0.;burst_value=0.

## 节点离开场景树时执行相同清理，避免镜头或熔炉参数残留。
func _exit_tree()->void:
	stop()

