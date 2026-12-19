extends Node
## 暂时僵尸节点
class_name ZombieShowInStart

@onready var zombie_manager: ZombieManager = %ZombieManager

@export_group("准备阶段展示僵尸")
## 按y轴顺序渲染
@onready var show_zombie_panel: Panel = %ShowZombiePanel
## 不按y轴顺序渲染
@onready var show_zombie_panel_2: Panel = %ShowZombiePanel2

## #关卡前展示僵尸生成默认数量范围
@export var default_show_zombie_num_range:Vector2i = Vector2i(1,4)
## 关卡前展示僵尸生成数量范围(默认不生成旗帜僵尸)
@export var special_show_zombie_num_range: Dictionary[CharacterRegistry.ZombieType, Vector2i] = {
	CharacterRegistry.ZombieType.Z002Flag : Vector2i(0,0)
}
var show_zombies_array :Array[Zombie000Base]


#region 生成关卡前展示僵尸
## 生成一个展示僵尸
func create_show_zombie(zombie_type:CharacterRegistry.ZombieType, parent_node:Panel) -> Zombie000Base:
	var zombie_pos :=Vector2(randf_range(0, parent_node.size.x), randf_range(0, parent_node.size.y))
	var zombie:Zombie000Base = Global.character_registry.get_zombie_info(zombie_type, CharacterRegistry.ZombieInfoAttribute.ZombieScenes).instantiate()
	var zombie_init_para:Dictionary = {
		Zombie000Base.E_ZInitAttr.CharacterInitType:Character000Base.E_CharacterInitType.IsShow,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType:CharacterRegistry.ZombieRowType.Land,
		Zombie000Base.E_ZInitAttr.IsMiniZombie: zombie_manager.game_para.is_mini_zombie
	}
	zombie.init_zombie(zombie_init_para)
	parent_node.add_child(zombie)
	zombie.position = zombie_pos
	return zombie

## 生成关卡前展示僵尸；冒险首屏按 4ms 构造预算让出帧，调用方等待全部完成再开始镜头。
func create_prepare_show_zombies() -> void:
	var budget_start: int = Time.get_ticks_usec() # 当前批次主线程构造的计时起点。
	var stagger: bool = AdventureCombatAccess.owns_combat(zombie_manager.game_para) # 原版入口保持原有同步行为。
	var profile: WaveProfile = AdventureSession.get_active_wave_profile(zombie_manager.game_para)
	for zombie_type: int in zombie_manager.zombie_refresh_types: # 本关真实预览名单。
		if should_conceal_species(profile, zombie_type):
			continue
		if zombie_type == CharacterRegistry.ZombieType.Z021Bungi:
			# 冒险事件名单也应展示原版特殊层上的蹦极，而非混入行走僵尸群。
			if not zombie_manager.is_bungi:
				show_zombies_array.append(create_show_zombie(zombie_type, show_zombie_panel_2))
			continue
		var zombie_num_range: Vector2i = special_show_zombie_num_range.get(zombie_type, default_show_zombie_num_range) # 原随机数量范围。
		var zombie_num: int = randi_range(zombie_num_range.x, zombie_num_range.y) # 每种物种只抽取一次数量。
		for _index: int in range(zombie_num): # 每次只构造一个完整展示实体。
			if stagger and Time.get_ticks_usec() - budget_start >= 4000:
				await get_tree().process_frame
				if not is_inside_tree():
					return
				budget_start = Time.get_ticks_usec()
			var zombie: Zombie000Base = create_show_zombie(zombie_type, show_zombie_panel) # 后台已准备的资源在主线程实例化。
			show_zombies_array.append(zombie)
	if zombie_manager.is_bungi:
		var bungee: Zombie000Base = create_show_zombie(CharacterRegistry.ZombieType.Z021Bungi, show_zombie_panel_2) # 特殊层的蹦极展示实体。
		show_zombies_array.append(bungee)

## 仅开场镜头保密；读真实发现记录，已遇见后恢复正常展示。
static func should_conceal_species(profile: WaveProfile, species: int) -> bool:
	if profile == null or not profile.conceal_until_encountered.has(species):
		return false
	if Global.global_game_state == null or Global.global_game_state.adventure_state == null:
		return true
	return not Global.global_game_state.adventure_state.almanac_discoveries.has("zombie:%d" % species)


## 删除关卡前展示僵尸。冒险棋盘保留原消失帧，纯展示实例随后分批析构，不改变正式敌群。
func delete_prepare_show_zombies() -> void:
	if not AdventureCombatAccess.owns_combat(zombie_manager.game_para):
		for zombie: Zombie000Base in show_zombies_array: # 经典模式沿用原有队列。
			zombie.queue_free()
		show_zombies_array.clear()
		return
	var retired: Array[Zombie000Base] = show_zombies_array.duplicate() # 只处理本次预览，不引用之后重选时的数组。
	show_zombies_array.clear()
	for zombie: Zombie000Base in retired: # 所有展示动画在原来的同一帧停止显示和处理。
		if is_instance_valid(zombie):
			zombie.hide()
			zombie.process_mode = Node.PROCESS_MODE_DISABLED
	_retire_preview(retired)

## [param retired] 仍归当前战场持有。每帧最多释放一棵完整的预览角色树，切场交还原父节点。
func _retire_preview(retired: Array[Zombie000Base]) -> void:
	for zombie: Zombie000Base in retired: # 使用原顺序，仅延后析构。
		if not is_instance_valid(zombie) or zombie.is_queued_for_deletion():
			continue
		zombie.queue_free()
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion():
			return
#endregion
