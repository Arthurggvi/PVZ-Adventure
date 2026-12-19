extends BulletEffect000Base
class_name BulletEffect001Norm
## 通用子弹(普通子弹)特效

## 可选的只在真实命中时构造的原素材表现；其他原生弹种沿用原子树。
@export var impact_visual_scene: PackedScene
## 正式普通豌豆与学校集中路径共用原素材命中池；其它弹型保留原独立表现。
const IMPACT_POOL_PATH: String = "res://scripts/fx/bullet_effect/pea_impact_pool.gd"
const PEA_VISUAL_PATH: String = "res://scenes/fx/pea_impact_visual.tscn"
@onready var all_particles_2d: Node2D = $AllParticles2D
@onready var splats: Sprite2D = get_node_or_null(^"Splats")

## 播放命中溅射贴图和一次性粒子，结束后独立释放。[br]
## [param is_boss_hit] 原样传给基类设置显示层级，不改变粒子播放时长。
func activate_bullet_effect(is_boss_hit: bool = false) -> void:
	_activate(is_boss_hit, false)

## 只有权威地形接触入口可声明环境撞击，普通敌人命中不进入新表现后端。
func activate_terrain_effect() -> void:
	_activate(false, true)

## [param terrain] 仅表示已由原生物理确认的环境接触；不参与攻击计算。
func _activate(is_boss_hit: bool, terrain: bool) -> void:
	if _try_present_dense_pea(is_boss_hit, terrain):
		return
	super.activate_bullet_effect(is_boss_hit)
	if impact_visual_scene != null:
		var visual: Node2D = impact_visual_scene.instantiate() as Node2D # 只在命中时分配同一原生粒子和碎屑。
		add_child(visual)
		all_particles_2d = visual.get_node(^"AllParticles2D")
		splats = visual.get_node_or_null(^"Splats")
	visible = true
	# 命中特效中的各粒子发射器，本次激活后同时开始播放。
	for gpu_particles_2d in all_particles_2d.get_children():
		gpu_particles_2d.emitting = true
	await get_tree().create_timer(0.2).timeout
	if splats:
		splats.visible = false
	if all_particles_2d.get_child_count() != 0:
		await get_tree().create_timer(all_particles_2d.get_child(0).lifetime).timeout
	queue_free()

## 只接纳高密度普通单次命中的标准表现；其它增益、反射、变体及未知绑定全部走原生。
func _try_present_dense_pea(is_boss_hit: bool, terrain: bool) -> bool:
	var bullet := owner as Bullet000NormBase
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(bullet) or not is_instance_valid(game) or bullet.get_parent() != game.bullets \
			or not bullet.merge_pea_splats or bullet.bullet_type != BulletRegistry.BulletType.Bullet001Pea \
			or bullet.max_attack_num != 1 or bullet.umbrella_reflected or bullet.hit_scope != null \
			or bullet.flight_binding != null or bullet.torchwood_infusion != null \
			or material != null or modulate != Color.WHITE or self_modulate != Color.WHITE \
			or impact_visual_scene == null or impact_visual_scene.resource_path != PEA_VISUAL_PATH:
		return false
	var pool: Node2D = game.bullets.get_node_or_null(^"NativePeaImpacts") as Node2D
	if not is_instance_valid(pool) or pool.is_queued_for_deletion():
		var script: Script = load(IMPACT_POOL_PATH)
		pool = script.for_native(game.bullets)
	if not is_instance_valid(pool):
		return false
	# 限于已有雪地环境的普通密集撞击；其他地图和角色命中保持旧表现。
	var snow_terrain: bool = terrain and is_instance_valid(game.background_manager) \
		and is_instance_valid(game.background_manager.snow_environment)
	pool.present_native(global_transform, bullet.z_index, is_boss_hit, snow_terrain)
	# 本体仍沿原命中退场；不为纯视觉额外重挂并启动两个计时协程。
	queue_free()
	return true
