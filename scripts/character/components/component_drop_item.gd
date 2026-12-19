## 僵尸常规死亡掉落组件，生成银币、金币、钻石；冒险战斗中额外生成材料。
extends ComponentNormBase
class_name DropItemComponent

## 掉落层的空间转换独立于僵尸和相机的坐标系。
const DropGeometry = preload("res://scripts/battle/drops/battle_drop_geometry.gd")

@export_group("掉落相关")
## 死亡时抽取一次钱币掉落的概率。
@export var drop_coin_rate := 0.3
## 掉落银币、金币、钻石的比例（要求和为1）
@export var drop_coin_silver_glod_diamond_rate := [0.5,0.4,0.1]
## 掉落生产的偏移y值
@export var correct_y:float=100
## 金币移动的目标位置与初始位置的y的范围
@export var target_move_y_range:Vector2 = Vector2(80, 90)

## 真实死亡信号先于角色退场动画；冻结源头几何，不读取死亡后已隐藏或移动的受击框。
var _death_visible: bool = false
var _death_world: Vector2
var _death_origin: Vector2
var _death_canvas: Transform2D

func capture_death_geometry(_cause: CombatHitScope.DeathCause) -> void:
	var zombie := get_parent() as Zombie000Base
	if zombie == null:
		return
	_death_world = zombie.global_position
	_death_origin = global_position - Vector2(0, correct_y)
	_death_canvas = zombie.get_canvas_transform()
	var view: Rect2 = zombie.get_viewport_rect()
	_death_visible = view.has_point(_death_canvas * _death_world) \
		or (is_instance_valid(zombie.hurt_box_component) and zombie.hurt_box_component.is_in_battle_view())

#region 僵尸掉落
## 掉落金银钻；冒险战斗中同时按阶段材料池尝试掉落材料。
func drop_coin():
	if not is_enabling:
		return
	var battle: MainGameManager = Global.main_game # 预览中的击杀不产生可写入玩家档案的掉落。
	if not is_instance_valid(battle) or not battle.is_ancestor_of(self) \
			or not battle.preview_return_scene.is_empty() or not battle.allows_profile_battle_rewards():
		return
	var zombie := get_parent() as Zombie000Base # 脑子模式也复用本组件，只有僵尸需要来源与退场资格校验。
	if zombie != null and (not zombie.allows_loot_drops or zombie.retiring_from_battle):
		return
	var view: Rect2 = get_viewport_rect() # 真实视口与战场活动范围，不把屏幕像素误作世界坐标。
	var source_canvas: Transform2D = get_canvas_transform()
	var source: Vector2 = global_position - Vector2(0, correct_y)
	if zombie != null:
		var active_x: Vector2 = battle.zombie_manager.zombie_range_pos_x
		if not DropGeometry.accepts_zombie(_death_world, active_x, _death_visible):
			return
		source = _death_origin
		source_canvas = _death_canvas
	elif not view.has_point(source_canvas * global_position):
		return
	if not is_instance_valid(battle.drop_item_manager) or not is_instance_valid(battle.drop_item_manager.dim_coin):
		return
	var parent: Node2D = battle.drop_item_manager.dim_coin.all_drop_coin_parent
	if not is_instance_valid(parent):
		return
	var drop_position: Vector2 = DropGeometry.origin(source, source_canvas, parent.get_canvas_transform(), view)
	var coin_chance: float = drop_coin_rate # 原版战斗使用组件配置的概率。
	# 材料与金币各自独立判定，互不影响。
	if AdventureSession.owns_battle(battle.game_para):
		var materials: DIM_BattleDrop = battle.drop_item_manager.dim_battle_drop
		if is_instance_valid(materials) and is_instance_valid(materials.all_drop_parent):
			var material_origin: Vector2 = DropGeometry.origin(source, source_canvas, materials.all_drop_parent.get_canvas_transform(), view)
			materials.create_material_drop(material_origin)
		var effects: PlayerEffects = AdventureSession.player_effects_for(battle.game_para) # 使用出战时的装备快照。
		coin_chance = minf(1.0, coin_chance * effects.coin_drop_chance_multiplier)

	if randf() < coin_chance or coin_chance >= 1.0:

		battle.drop_item_manager.dim_coin.create_coin(drop_coin_silver_glod_diamond_rate, drop_position,
			Vector2(randf_range(-50, 50), randf_range(target_move_y_range.x, target_move_y_range.y)))

#endregion

