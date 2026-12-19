## 新技能与已有熔炉光场的桥接；重用真实平台遮罩，不建立任何离屏目标。
extends RefCounted
## 读取现有事件和真实接触点的共享环境交互器。
const SceneInteraction := preload("res://scripts/character/zombie_boss/john/scene_interaction.gd")
## 本角色独立的多源环境租约，保留已有十二点平台反射。
var _interaction := SceneInteraction.new()
## 地表电光反射仅在已有钢板上出现。
const REFLECTION:=preload("res://shaders/character/john/barrage_reflection.gdshader")
## 当前熔炉导演，场外为空，不跨场景保存。
var _director:Node
## 本场既有盘面渲染器，提供平台纹理引用。
var _renderer:Node
## 当前约翰表现根，负责局部到世界坐标转换。
var _owner:Node2D
## 跟随实际镜头的世界反射画布。
var _layer:CanvasLayer
## 使用已有钢板遮罩的固定范围反射矩形。
var _rect:ColorRect
## 当前逆UV节点的登记身份；释放本招时只撤这一组，不影响John待机材质。
var _receiver_id: int = 0

## [param owner] 为角色表现根；[param pose] 为共用身体受光的逆UV播放器。
func bind(owner:Node2D,pose:ColorRect)->void:
	_owner=owner
	var game:Node=Global.main_game # 现有真实战斗，不在图鉴创建场景目标。
	if not is_instance_valid(game) or not game.is_ancestor_of(owner):return
	_director=game.get_node_or_null("FurnaceDirector")
	_renderer=game.get_node_or_null("CanvasLayerBG/BoardArt")
	if not is_instance_valid(_director):return
	_interaction.bind(owner, _director)
	pose.material.set_shader_parameter("furnace_enabled",true)
	pose.material.set_shader_parameter("furnace_disk",_director.call("john_disk_texture"))
	var receivers: Array[ShaderMaterial] = [pose.material as ShaderMaterial] # 复用本次原逆UV材质，不复制纹理。
	_receiver_id = pose.get_instance_id()
	_director.call("register_skill_light_receiver", pose, receivers, owner.get_instance_id())

## [param anchors]为局部关节；[param center]、[param radius]、[param power]为局部光中心、半径和强度。
## [param shock_age]为落地后的秒数，负值禁用冲击；只更新本角色的共享光场参数。
func advance(anchors:Dictionary,center:Vector2,radius:float,power:float,shock_age:float=-1.)->void:
	if not is_instance_valid(_director):return
	var left:Vector2=_owner.to_global((anchors.ltoe+anchors.lheel)*.5) # 左脚接触中心。
	var right:Vector2=_owner.to_global((anchors.rtoe+anchors.rheel)*.5) # 右脚接触中心。
	var world:=_owner.to_global(center) # 光场真实位置。
	var factor:=absf(_owner.global_scale.x) # 角色局部像素转世界单位。
	if left.y<right.y-18.*factor:left=right # 抬起的靴子不在空中产生接触阴影，能量仍使用真实脚锚点。
	var light:=Vector4(world.x,world.y,radius*factor,power) # 使用现有演员受光。
	var shock:=Vector4(left.x,left.y,shock_age,2.2) if shock_age>=0. else Vector4(-10000.,-10000.,-1.,0.) # 地面冲击的位置、时间和强度，负时间表示关闭。
	_director.call("set_john_visual",_owner.get_instance_id(),Vector4(left.x,left.y,right.x,right.y),1.,light,Vector2.ZERO,shock)
	var driver := _owner.get("_extended") as Node # 现有动作驱动，只读取其当前特效与物理时钟。
	var effect := driver.get("_effect") as Node2D if is_instance_valid(driver) else null # 已采样的同帧原生特效。
	var action := StringName(driver.get("_action")) if is_instance_valid(driver) else &"idle" # 使用实际驱动中的动作名，兼容验收按帧采样。
	var sample_time := float(_owner.get("elapsed")) # 无当前特效时才使用表现控制器的物理时钟。
	if is_instance_valid(effect) and action == &"barrage":
		sample_time = float(effect.get("clock"))
	elif is_instance_valid(effect) and action == &"earthbreaker":
		var eruption := effect.get("_eruption") as Node # 已被当前 advance 更新的原喷发绘制器。
		if is_instance_valid(eruption): sample_time = float(eruption.get("_time"))
	_interaction.apply(action, sample_time, Vector4(left.x,left.y,right.x,right.y), light, effect, anchors)

## [param points] 为同一发射时钟的局部弹体位置，数量上限12，着色器固定成本。
func reflect(points:PackedVector3Array)->void:
	if not is_instance_valid(_renderer):return
	if _rect==null:
		_layer=CanvasLayer.new();_layer.layer=-8;_layer.follow_viewport_enabled=true;_owner.add_child(_layer)
		_rect=ColorRect.new();_rect.position=Vector2(-200.,0.);_rect.size=Vector2(1500.,750.)
		_rect.mouse_filter=Control.MOUSE_FILTER_IGNORE;_layer.add_child(_rect)
		var mat:=ShaderMaterial.new() # 只持有场景已有平台原图的引用。
		mat.shader=REFLECTION;mat.set_shader_parameter("platform",_renderer.get("platform_texture"));_rect.material=mat
	var world_points:=PackedVector3Array() # 有界的本帧世界位置列表。
	world_points.resize(12)
	for i:int in range(12): # 其余槽位清零，停火之后不会留下旧光。
		if i<points.size():
			var p:=_owner.to_global(Vector2(points[i].x,points[i].y)) # 当前反射光弹的真实世界位置。
			world_points[i]=Vector3(p.x,p.y,points[i].z)
	_rect.material.set_shader_parameter("lights",world_points)
	_rect.visible=not points.is_empty()

## 角色完成或被移除时立即归还共享光场并断开平台纹理引用。
func release()->void:
	_interaction.release()
	if is_instance_valid(_director) and _receiver_id != 0:
		_director.call("unregister_skill_light_receiver", _receiver_id)
	if is_instance_valid(_director) and is_instance_valid(_owner):
		_director.call("clear_john_visual",_owner.get_instance_id())
	if is_instance_valid(_layer):_layer.hide();_layer.queue_free()
	_layer=null;_rect=null;_director=null;_renderer=null;_owner=null
	_receiver_id = 0
