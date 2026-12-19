## 在园丁的实际碰撞点印出一记短促的漫画撞击星。纸面始终面向当前家园镜头。
extends RefCounted

## 一张透视纸片绘出外墨线、奶黄色星芒和随后散开的几笔短线。
const INK := preload("res://shaders/home/character/home_hit_burst.gdshader")
## 从第一帧闪光到最后一笔收尖的时长，单位秒。
const DURATION := 0.33


## 在树内的 [param host] 下生成一次反馈，场景退出时随宿主释放。
## [param world_hit] 是世界空间接触点，[param world_velocity] 指定笔势和力度，单位米每秒。
static func spawn(host: Node3D, world_hit: Vector3, world_velocity: Vector3) -> void:
	if not is_instance_valid(host) or not host.is_inside_tree() or not world_hit.is_finite() or not world_velocity.is_finite():
		return
	var material := ShaderMaterial.new() # 每次命中独占寿命和方向，可以在同一帧正常绘制。
	material.shader = INK
	material.set_shader_parameter("travel_direction", world_velocity.normalized())
	var strength := smoothstep(0.35, 4.2, world_velocity.length()) # 普通推动也有清楚的星芒，重甩略大。
	material.set_shader_parameter("diameter", lerpf(1.03, 1.28, strength))
	var stamp := MeshInstance3D.new() # 全部笔线共用一面纸片，不产生逐笔的场景节点。
	stamp.name = &"HitBurst"
	stamp.mesh = QuadMesh.new()
	stamp.material_override = material
	stamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stamp.extra_cull_margin = 1.0 # 包住转向镜头后的四角和总览中略扩大的外笔。
	stamp.top_level = true
	host.add_child(stamp)
	stamp.global_position = world_hit
	var life := stamp.create_tween() # 绑定纸片，提前切走室内时也能停止并回收。
	life.tween_method(func(age: float) -> void: material.set_shader_parameter("progress", age), 0.0, 1.0, DURATION)
	life.tween_callback(stamp.queue_free)
