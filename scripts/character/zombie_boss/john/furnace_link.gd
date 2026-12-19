## 约翰与正式熔炉的纯视觉桥接。场外不创建光场；场内复用盘面纹理及既有演员合成。
extends RefCounted
## 原动作的局部反射与受力桥，不创建视口或材质。
const SceneInteraction := preload("res://scripts/character/zombie_boss/john/scene_interaction.gd")
## 与本角色旧场景租约同时绑定、释放的多源通道。
var _interaction := SceneInteraction.new()

var _director:Node # 当前关卡的导演，不跨场保存。
var _source_id:=0 # 用于在角色离场时仅清理自己的视觉光源。
var _attempted:=false # 图鉴及其它场景只尝试一次。
var _pose_feet:=PackedVector2Array() # 上一次可见的接触位置。

## 仅在真实熔炉场景绑定已存在的光场。
func bind(owner:Node2D,body:ShaderMaterial,transition:Node2D)->void:
	if _attempted:return
	_attempted=true
	var game:Node=Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(owner):return
	_director=game.get_node_or_null("FurnaceDirector")
	if not is_instance_valid(_director) or not _director.has_method("john_disk_texture"):
		_director=null;return
	var disk:Texture2D=_director.call("john_disk_texture")
	if disk==null:
		_director=null;return
	_source_id=owner.get_instance_id()
	_interaction.bind(owner, _director)
	body.set_shader_parameter("furnace_enabled",true)
	body.set_shader_parameter("furnace_disk",disk)
	transition.set_furnace_disk(disk)
	var receivers: Array[ShaderMaterial] = [body] # 原网格仍只使用这一份现存材质。
	_director.call("register_skill_light_receiver", owner, receivers, _source_id)
	transition.bind_skill_receiver(_director, _source_id)

## 发布实际身体和弹体锚点。地表接触与球体光源均不改变实体逻辑位置。
func advance(owner:Node2D,mesh_pose:Node2D,transition:Node2D,action:StringName,elapsed:float,fx:Node2D)->void:
	if not is_instance_valid(_director):return
	var contact: float = 1.0 if mesh_pose.is_visible_in_tree() or transition.is_visible_in_tree() else 0.0 # 身体尚未显形时跳过地面接触光。
	if transition.visible and transition.feet.size()==2:
		_pose_feet=transition.feet
	elif mesh_pose.visible and not mesh_pose.vertices.is_empty():
		var braced:bool=mesh_pose.clip_name=="stellar"
		_pose_feet=PackedVector2Array([mesh_pose.anchor(Vector2(.18,.969) if braced else Vector2(.255,.982)),mesh_pose.anchor(Vector2(.86,.969) if braced else Vector2(.68,.982))])
	if _pose_feet.size()!=2:
		_pose_feet=PackedVector2Array([Vector2(-105.,-4.),Vector2(110.,-4.)])
	if action==&"stomp":
		if not mesh_pose.visible:contact=0.
		elif fx.altitude>1.:
			contact=.12
			_pose_feet=PackedVector2Array([Vector2(-105.,-4.),Vector2(110.,-4.)])
	var f0:=owner.to_global(_pose_feet[0])
	var f1:=owner.to_global(_pose_feet[1])
	var feet:=Vector4(f0.x,f0.y,f1.x,f1.y)
	var light:=Vector4(-10000.,-10000.,0.,0.)
	var wake:=Vector2.ZERO
	var shock:=Vector4(-10000.,-10000.,-1.,0.)
	var factor:=absf(owner.global_scale.x)
	if action==&"stellar" and fx.visible and elapsed>=2.:
		var age:float=fx.clock-7.2
		var q:float=fx.power
		var intensity:=pow(q,1.4)*1.48
		if age>=0.:intensity*=1.-.45*smoothstep(0.,4.2,age)
		var center:=owner.to_global(fx.orb)
		light=Vector4(center.x,center.y,fx.radius*factor,intensity)
		if age>=0.:wake=Vector2(fx.wake_length*factor,intensity*.75)
	elif action==&"stomp":
		var age:float=fx.clock-5.1
		var q:float=fx.power
		var core:Vector2=fx.points[4] if fx.points.size()>4 else Vector2(0.,-250.-fx.altitude)
		var center:=owner.to_global(core)
		var burst:=maxf(exp(-pow((fx.clock-4.2)/.09,2)),exp(-pow((fx.clock-4.33)/.09,2)))
		light=Vector4(center.x,center.y,75.,q*q*.8+burst*1.15)
		if age>=0. and age<3.65:
			shock=Vector4(owner.global_position.x,owner.global_position.y,age,1.7)
	_director.call("set_john_visual",_source_id,feet,contact,light,wake,shock)
	_interaction.apply(action, elapsed, feet, light, fx)

## 退出关卡或删除演出后清理共享视觉参数。
func release()->void:
	_interaction.release()
	if is_instance_valid(_director):
		_director.call("unregister_skill_light_receiver", _source_id)
		_director.call("clear_john_visual",_source_id)
	_director=null
