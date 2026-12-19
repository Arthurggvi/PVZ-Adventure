## 从权威弹药素材产生纯篮中视觉。只在显示种类变化时创建，不加载额外贴图或物理。
extends RefCounted
class_name RiftHeldAmmoArt

## [param definition] 实际弹药定义；程序皮肤复用飞行绘制，原生弹使用原 Sprite2D。
static func create(definition: Dictionary) -> Node2D:
	var skin: String = str(definition.get("skin", "")) # 程序弹使用同一个造型实现。
	if not skin.is_empty():
		return RiftAmmoFlightArt.make_visual(skin, true)
	var scene: PackedScene = Global.bullet_registry.get_bullet_scenes(int(definition.bullet) as BulletRegistry.BulletType) # 唯一原生资源入口。
	if scene == null:
		return null
	var root: Node = scene.instantiate() # 树外读取弹身，未启动任何碰撞/伤害或计时。
	var source: Sprite2D = root.get_node_or_null("Body/BulletBody") as Sprite2D
	var visual: Sprite2D # 独立静态篮中弹身。
	if root is Bullet006PeaFire:
		visual = Sprite2D.new() # 篮中静态火核按原尺寸居中，不实例化火舌和火花。
		visual.texture = root.held_core_texture
	elif is_instance_valid(source) and source.texture != null:
		visual = source.duplicate(0) as Sprite2D
		visual.centered = true
		visual.offset = Vector2.ZERO
		visual.position = Vector2.ZERO
		visual.rotation = 0.0
		visual.show()
	root.free()
	return visual
