extends Node
class_name JacksonManager


@onready var animation_player: AnimationPlayer = $AnimationPlayer

## 当前管理器持有僵尸
var curr_master_id := -1
## 初始动画
var current_animation = "armraise"
## 动画的次数，前4次举手，后两次walk，6次一循环
var time_anim :int = 0
## 当前朝向
var curr_scale = Vector2(1, 1)
## 当前管理器的僵尸-1为舞王
var zombie_dancers: Dictionary = {
	-1:null,
	0:null,
	1:null,
	2:null,
	3:null
}
## 是否为正常norm状态（walk、raise）,决定僵尸能否移动
var zombie_dancers_is_norm: Dictionary = {-1:true, 0:true, 1:true, 2:true, 3:true}
## 速度系数
var zombie_dancers_speed_factor_product: Dictionary[int, float]
## 原始动画播放速度
var animation_origin_speed :float
## 初始化随机速度
var init_random_speed :float
## 当前动画播放速度
var animation_curr_speed :float

## 自上次召唤计数清零后，遇到召唤机会的舞步循环次数。
var time_need_call_zombie := 0
## 是否被魅惑，若被魅惑，舞王召唤魅惑伴舞
var is_hypnotized := false
## 至少成功召唤一名援军后发出，供首召前减伤等能力监听。
signal reinforcements_called()
## Ability-specific spawn policy; no tier identifiers or species rules in manager.
var summon_policy: Dictionary = {}
var _summon_needed: Callable
var _summon_release: Callable

func configure_summon_callbacks(needed: Callable, release: Callable) -> void:
	_summon_needed = needed
	_summon_release = release

func configure_summon_policy(rule: Dictionary) -> void:
	summon_policy = rule.duplicate(true)


func _ready() -> void:
	animation_player.set_blend_time('armraise', 'walk', 0.2)

## 开始动画
func start_anim() -> void:
	animation_player.play(current_animation)

## 动画播放速度,舞王初始化
func init_anim_speed(curr_animation_origin_speed, curr_init_random_speed:float):
	# 获取动画初始速度
	self.animation_origin_speed = curr_animation_origin_speed
	self.init_random_speed = curr_init_random_speed
	animation_player.speed_scale = animation_origin_speed * init_random_speed
	animation_curr_speed = animation_origin_speed * init_random_speed
	for i in range(-1, 4):
		zombie_dancers_speed_factor_product[i] = init_random_speed

## 更新舞王和伴舞是否为正常状态（移动） (-1为舞王)
func change_move(dancer_id:=-1, is_norm:=true):
	zombie_dancers_is_norm[dancer_id] = is_norm
	update_all_walk()

func update_all_walk():
	## 是否全为true,即是否全为移动
	if zombie_dancers_is_norm.values().all(func(v): return v == true):
		for i in zombie_dancers:
			if zombie_dancers[i] is Zombie009Jackson:
				zombie_dancers[i].update_move(true)
	else:
		for i in zombie_dancers:
			if zombie_dancers[i] is Zombie009Jackson:
				zombie_dancers[i].update_move(false)

## 更新舞王和伴舞动画速度是否正常 (-1为舞王),僵尸调用
func change_speed_factor_product(dancer_id:=-1, speed_factor_product:float=1):
	zombie_dancers_speed_factor_product[dancer_id] = speed_factor_product
	update_all_zombie_speed_factor_product()

## 保持舞团原有的步伐协调，同时将独立行动倍率分别交给成员和演出节拍器。
func update_all_zombie_speed_factor_product() -> void:
	if zombie_dancers_speed_factor_product.is_empty():
		return
	var shared_speed: float = zombie_dancers_speed_factor_product.values().min() # 原有舞团速度，供后续加入的伴舞使用。
	var slowest_action_rate := 1.0 # 公共舞步在最慢的存活成员完成前不切换。
	for dancer: Variant in zombie_dancers.values(): # 未召唤或已离队的位置为空。
		if is_instance_valid(dancer) and dancer is Zombie009Jackson:
			slowest_action_rate = minf(slowest_action_rate, dancer.action_rate())
			dancer.manager_update_anim_speed(shared_speed)
	animation_curr_speed = animation_origin_speed * shared_speed
	animation_player.speed_scale = animation_curr_speed * slowest_action_rate

## 动画结束回调函数
func _on_animation_player_animation_finished(anim_name:StringName):
	# 切换到另一个动画
	# 如果举手的次数小于4次，继续举手
	if time_anim < 4:
		# 每轮首次抬手时检查召唤机会；入场首召由舞王状态机直接发起。
		if time_anim == 0 and judge_need_call_dance():
			var leader: Zombie009Jackson = zombie_dancers[-1] # 已通过存活和召唤资格检查的舞王。
			var required_cycles := 2 # 原有召唤间隔，单位为舞步循环。
			if leader.has_summoned_reinforcements:
				required_cycles *= int(summon_policy.get("repeat_summon_interval_multiplier", 1))
			time_need_call_zombie += 1
			if time_need_call_zombie >= required_cycles:
				time_need_call_zombie = 0
				leader.anim_play("point", curr_scale, 0, 1)

		time_anim += 1
		current_animation = "armraise"
		curr_scale = curr_scale * Vector2(-1, 1)
		if time_anim == 4:
			animation_player.play("armraise_end")
		else:
			animation_player.play(current_animation)

	elif time_anim < 6:

		time_anim += 1
		current_animation = "walk"
		animation_player.play(current_animation)

	else:
		time_anim = 0
		_on_animation_player_animation_finished(anim_name)
		return
	for i in zombie_dancers:
		if is_instance_valid(zombie_dancers[i]) and zombie_dancers[i] is Zombie009Jackson:
			zombie_dancers[i].anim_play(current_animation, curr_scale, 0, 1)

## 是否需要召唤伴舞
func judge_need_call_dance():
	var leader: Zombie009Jackson = zombie_dancers.get(-1) as Zombie009Jackson
	if not is_instance_valid(leader) or leader.is_death:
		return false
	if _summon_needed.is_valid():
		return bool(_summon_needed.call())
	if bool(summon_policy.get("repeat_summon", false)):
		return true
	for i in zombie_dancers:
		if not zombie_dancers[i]:
			return true
	return false

# 获取当前播放动画的完整信息（名称、时间、速度等）
func get_current_animation_info():
	if animation_player.is_playing():
		# 1. 获取当前动画名称
		var anim_name = animation_player.current_animation
		# 2. 获取当前已播放时间（秒）
		var current_time = animation_player.get_current_animation_position()
		# 3. 获取当前动画总时长（秒）
		var total_time = animation_player.get_current_animation_length()
		# 4. 获取当前播放速度（1.0 为正常速度）
		var speed = animation_player.speed_scale

		# 返回整合后的信息字典
		return {
			"name": anim_name,
			"curr_scale": curr_scale,
			"current_time": current_time,
			"total_time": total_time,
			"speed": speed,
			"progress": current_time / total_time if total_time > 0 else 0.0
		}
	else:
		print("无动画播放")
		return {
			"name": 'armraise',
			"curr_scale": curr_scale,
			"current_time": 0,
			"total_time": 1,
			"speed": animation_origin_speed,
			"progress": 0
		}

## 首次成功召唤可按配置替换为独立援军，后续使用原有伴舞规则。
func call_zombie_dancer():
	var leader: Zombie009Jackson = zombie_dancers.get(-1) as Zombie009Jackson # 召唤记录跟随舞王实例，魅惑换团也不会重置。
	if not is_instance_valid(leader) or leader.is_death:
		return
	if _summon_release.is_valid():
		if bool(_summon_release.call()):
			leader.has_summoned_reinforcements = true
			time_need_call_zombie = 0
			reinforcements_called.emit()
		update_all_walk()
		return
	var repeated: bool = bool(summon_policy.get("repeat_summon", false)) # 伴舞满员后仍可召唤独立援军。
	var kind: CharacterRegistry.ZombieType = CharacterRegistry.ZombieType.Z010Dancer # 默认召唤伴舞。
	var replacement_tier: StringName = &"" # 空值沿用舞王等阶；首召替换时使用配置的子代等阶。
	if not leader.has_summoned_reinforcements and summon_policy.has("replacement_type"):
		kind = int(summon_policy["replacement_type"]) as CharacterRegistry.ZombieType
		replacement_tier = summon_policy.get("replacement_tier", &"")
	var summoned_any := false
	for i in range(4):
		var slot_free: bool = not zombie_dancers[i]
		if not repeated and not slot_free:
			continue
		var location = get_new_zombie_dancer_lane_and_glo_pos(i, leader.lane, leader.global_position)
		if not location:
			if slot_free:
				zombie_dancers[i] = true
			continue
		# Explicit replacement tier is the nonrecursive child policy.
		var modifier: ZombieSpawnModifier = (
			AdventureZombieTierBinding.new(replacement_tier)
			if replacement_tier != &"" else leader.inherited_child_modifier())
		var callback := Callable()
		if kind == CharacterRegistry.ZombieType.Z010Dancer:
			callback = call_dancer_init.bind(i) if slot_free else mark_independent_dancer
		var attrs: Dictionary = {
			Zombie000Base.E_ZInitAttr.CharacterInitType: Character000Base.E_CharacterInitType.IsNorm,
			Zombie000Base.E_ZInitAttr.Lane: location["lane"],
			Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: leader.participates_natural_refresh,
			Zombie000Base.E_ZInitAttr.AllowsLootDrops: leader.allows_loot_drops,
			Zombie000Base.E_ZInitAttr.StartsHypnotized: leader.is_hypno,
		}
		var child: Zombie000Base = Global.main_game.zombie_manager.create_norm_zombie(
			kind, Global.main_game.zombie_manager.all_zombie_rows[location["lane"]],
			attrs, location["pos"], callback, modifier)
		if not is_instance_valid(child):
			continue
		summoned_any = true
	if summoned_any:
		leader.has_summoned_reinforcements = true
		if summon_policy.has("repeat_summon_interval_multiplier"):
			# 舞步可能在首召动画结束前开始，后续间隔从实际出怪重新计数。
			time_need_call_zombie = 0
		reinforcements_called.emit()
	update_all_walk()

func mark_independent_dancer(z: Zombie010Dancer) -> void:
	z.init_independent_reinforcement()

func call_dancer_init(z:Zombie010Dancer, dancer_i:int):
	z.init_dancer_be_call(
		dancer_i, animation_origin_speed, animation_curr_speed,
		init_random_speed, self, is_hypnotized
	)
	zombie_dancers[dancer_i] = z

func get_new_zombie_dancer_lane_and_glo_pos(i:int, lane_Jackson:int, global_postion_jackson:Vector2):
	## 上下左右顺序
	if i == 0:
		## 舞王在第一行，或者召唤行为泳池行
		if lane_Jackson == 0 or Global.main_game.zombie_manager.all_zombie_rows[lane_Jackson - 1].zombie_row_type == CharacterRegistry.ZombieRowType.Pool:
			return false
		var global_pos = Vector2(global_postion_jackson.x, Global.main_game.zombie_manager.all_zombie_rows[lane_Jackson - 1].zombie_create_position.global_position.y)

		return {
			"lane":lane_Jackson - 1,
			"pos": global_pos
		}
	elif i == 1:
		if lane_Jackson == Global.main_game.zombie_manager.all_zombie_rows.size() - 1 or Global.main_game.zombie_manager.all_zombie_rows[lane_Jackson + 1].zombie_row_type == CharacterRegistry.ZombieRowType.Pool:
			return false
		var global_pos = Vector2(global_postion_jackson.x, Global.main_game.zombie_manager.all_zombie_rows[lane_Jackson + 1].zombie_create_position.global_position.y)

		return {
			"lane":lane_Jackson + 1,
			"pos": global_pos
		}
	elif i == 2:
		var global_pos = Vector2(global_postion_jackson.x - 100, global_postion_jackson.y)
		return {
			"lane":lane_Jackson,
			"pos":global_pos
		}
	elif i == 3:
		var global_pos = Vector2(global_postion_jackson.x + 100, global_postion_jackson.y)
		return {
			"lane":lane_Jackson,
			"pos":global_pos
		}

## 或当前持有舞王管理器的伴舞死后，转移父节点
func change_manager_parent():
	for i in zombie_dancers:
		## 死亡的僵尸已经置为null
		if zombie_dancers[i] is Zombie009Jackson:
			curr_master_id = i
			get_parent().remove_child(self)
			zombie_dancers[i].add_child(self)
