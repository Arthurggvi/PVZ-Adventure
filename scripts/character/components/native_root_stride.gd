## 从原生移动动画的脚点轨道取得平均步幅。迷雾只使用此只读速度来源，不再用 Ground 模式的默认 ori_speed。
## 编译动画图一次，状态/局部 TimeScale 实时读取；不播放副本、不执行动画方法轨。
extends RefCounted

class Stride:
	var clip: StringName
	var units_per_second: float
	var states: Dictionary[String, StringName] = {}
	var scales: PackedStringArray = []

var _tree: AnimationTree
var _player: AnimationPlayer
var _ground: Node2D
var _anim: AnimComponentBase
var _ground_path: NodePath
var _move_path: NodePath
var _profiles: Array[Stride] = []
var _playbacks: Dictionary[String, AnimationNodeStateMachinePlayback] = {}
var _last: Stride

func configure(actor: Zombie000Base, ground: Node2D, move: Node) -> void:
	_ground = ground
	_anim = actor.anim_component
	if not is_instance_valid(ground) or not is_instance_valid(_anim):
		return
	_ground_path = NodePath(str(actor.get_path_to(ground)) + ":position")
	_move_path = actor.get_path_to(move)
	if _anim is AnimComponentNorm:
		_tree = _anim.animation_tree
		_player = _tree.get_node_or_null(_tree.anim_player) as AnimationPlayer
	elif _anim is AnimComponentPlayer:
		_player = _anim.animation_player
	if not is_instance_valid(_player):
		return
	if is_instance_valid(_tree):
		_compile(_tree.tree_root, "parameters/", {}, PackedStringArray())
	else:
		# 自定义 AnimationPlayer 状态机的 walk 由原生状态机显式驱动，不依赖方法轨。
		for clip: StringName in _player.get_animation_list():
			_add(clip, {}, PackedStringArray(), clip == &"walk")
	_last = _profiles[0] if not _profiles.is_empty() else null

## 状态机优先遍历 Start 的原生目标，生成时尚未播放行走帧也能选到原有默认姿态。
func _compile(node: AnimationNode, path: String, states: Dictionary[String, StringName], scales: PackedStringArray) -> void:
	if node is AnimationNodeAnimation:
		_add(node.animation, states, scales)
	elif node is AnimationNodeStateMachine:
		var names: Array[StringName] = []
		for i: int in range(node.get_transition_count()):
			if node.get_transition_from(i) == &"Start":
				var next: StringName = node.get_transition_to(i)
				if not names.has(next):
					names.append(next)
		for name: StringName in node.get_node_list():
			if not names.has(name):
				names.append(name)
		for name: StringName in names:
			if name == &"Start" or name == &"End":
				continue
			var conditions: Dictionary[String, StringName] = states.duplicate()
			conditions[path + "playback"] = name
			_compile(node.get_node(name), path + str(name) + "/", conditions, scales)
	elif node is AnimationNodeBlendTree:
		_walk_blend(node, &"output", path, states, scales)

## 只沿实际输出连接遍历，不把吃食/其他分支的 TimeScale 混进走路。
func _walk_blend(graph: AnimationNodeBlendTree, name: StringName, path: String,
		states: Dictionary[String, StringName], scales: PackedStringArray) -> void:
	var child: AnimationNode = graph.get_node(name)
	var rates: PackedStringArray = scales.duplicate()
	if child is AnimationNodeTimeScale:
		var parameter: String = path + str(name) + "/scale"
		# 外层倍率由动画组件的原始倍率和角色速度统一合成，禁止再乘当前 TimeScale。
		if parameter != "parameters/TimeScale/scale":
			rates.append(parameter)
	elif not child is AnimationNodeOutput:
		_compile(child, path + str(name) + "/", states, rates)
	var links: Array = graph.get("node_connections")
	for i: int in range(0, links.size(), 3):
		if links[i] == name:
			_walk_blend(graph, StringName(links[i + 2]), path, states, rates)

func _add(clip: StringName, states: Dictionary[String, StringName], scales: PackedStringArray, explicit_walk: bool = false) -> void:
	if not _player.has_animation(clip):
		return
	var animation: Animation = _player.get_animation(clip)
	if animation.length <= 0.0:
		return
	var track: int = animation.find_track(_ground_path, Animation.TYPE_VALUE)
	if track < 0 or animation.track_get_key_count(track) < 2:
		return
	var first: Variant = animation.track_get_key_value(track, 0)
	var last: Variant = animation.track_get_key_value(track, animation.track_get_key_count(track) - 1)
	if not first is Vector2 or not last is Vector2:
		return
	var distance: float = last.x - first.x
	# 原生走路方法轨声明实际移动，死亡轨道不能成为自由步速来源。
	var method_track: int = animation.find_track(_move_path, Animation.TYPE_METHOD)
	var walking: bool = explicit_walk
	if method_track >= 0:
		for i: int in range(animation.track_get_key_count(method_track)):
			if animation.method_track_get_name(method_track, i) == &"_walking_start":
				walking = true
				break
	if not walking or is_zero_approx(distance) or (distance < 0.0 and is_instance_valid(_tree)):
		return
	var profile := Stride.new()
	profile.clip = clip
	profile.units_per_second = absf(distance) / animation.length
	profile.states = states
	profile.scales = scales
	_profiles.append(profile)

## 非行进动作（吃食、跳跃、怒吼）不把直行速度清零，沿用最后的有效原生行进姿态。
func refresh() -> void:
	if not is_instance_valid(_player):
		return
	for profile: Stride in _profiles:
		if not is_instance_valid(_tree):
			if _player.assigned_animation != profile.clip:
				continue
		else:
			var matched: bool = true
			for path: String in profile.states:
				var playback: AnimationNodeStateMachinePlayback = _playbacks.get(path)
				if playback == null:
					playback = _tree.get(path) as AnimationNodeStateMachinePlayback
					if playback != null:
						_playbacks[path] = playback
				if playback == null or playback.get_current_node() != profile.states[path]:
					matched = false
					break
			if not matched:
				continue
		_last = profile
		return

## 复用原动画步幅的世界空间投影、根播放倍率与嵌套倍率；不使用当前受控动画速度。
func base_speed() -> float:
	refresh()
	if _last == null or not is_instance_valid(_ground):
		return 0.0
	var basis: Transform2D = (_ground.get_parent() as Node2D).global_transform
	var speed: float = absf(basis.basis_xform(Vector2(_last.units_per_second, 0.0)).x)
	speed *= maxf(0.0, _anim.get_animation_origin_speed())
	if is_instance_valid(_tree):
		for path: String in _last.scales:
			speed *= absf(float(_tree.get(path)))
	return speed

func selected_clip() -> StringName:
	return _last.clip if _last != null else &""
