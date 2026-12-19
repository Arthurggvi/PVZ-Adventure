## 在原生陆行 AnimationTree 上给砸钟、掷表接入一次独立的手臂混合。步幅、下巴、死亡和事件轨始终留在原状态机。
extends RefCounted

## 原版 Reanim 的外臂三处挂点，顺序为肩、肘、腕。内臂保持原生握持动作。
const PARTS := ["Zombie_outerarm_upper","Zombie_outerarm_lower","Zombie_outerarm_hand"]
## 掷表前摇时长。引信到此值时启动外臂轨，归零时表从腕部飞出。
const TOSS := .639
## 实例的动画树，播放请求不会写入其他相同物种。
var tree: AnimationTree
## 手臂分件从属于身体。普通死亡时靠原生换图和断肢事件隐去。
var wrist: Sprite2D

## [param z] 只在第一次安装时接入动作树，[param elder] 决定砸钟或投掷。保留状态机名称及原速率参数路径。
func attach(z: Zombie000Base,elder: bool) -> void:
	tree = z.get_node(^"AnimationTree")
	wrist = z.get_node(^"Body/BodyCorrect/Zombie_outerarm_hand/Zombie_outerarm_hand")
	var player := z.get_node(^"AnimationPlayer") as AnimationPlayer # 每个角色本来就有独立播放器。
	var limb := AnimationNodeAnimation.new() # 只混入左向投掷的一条分支。
	limb.animation = &"Escapement/Heave"
	var clip := Animation.new() # 按本物种的关节轴心写入原生位置和角度。
	clip.length = .879 if elder else 1.194
	var stroke := AnimationNodeOneShot.new() # 本地一次性请求，死亡与啃食无需额外状态。
	stroke.fadein_time = .1
	stroke.fadeout_time = .191
	stroke.filter_enabled = true
	for i: int in range(PARTS.size()): # 以原动画轨道路径过滤，其他姿态完整透传。
		for field: String in ["position","rotation"]: # 不接管可见性、斜切、换皮或事件。
			var path := NodePath("Body/BodyCorrect/%s/%s:%s"%[PARTS[i],PARTS[i],field]) # 与原始手臂的同一条目标路径。
			var track := clip.add_track(Animation.TYPE_VALUE) # 仅关节位置有线性插值。
			clip.track_set_path(track,path)
			stroke.set_filter_path(path,true)
	if elder:
		_key(clip,.0,.36,.569,.39)
		_key(clip,.113,-1.731,-2.301,-2.94)
		_key(clip,.219,-2.75,-3.281,-3.47)
		_key(clip,.271,3.115-TAU,2.269-TAU,2.143-TAU)
		_key(clip,.408,1.724-TAU,1.057-TAU,.766-TAU)
		_key(clip,.466,.881-TAU,.771-TAU,.654-TAU)
		_key(clip,.532,.781-TAU,.649-TAU,.416-TAU)
		_key(clip,.682,.419-TAU,.482-TAU,.518-TAU)
	else:
		_key(clip,.0,.047,.376,.265)
		_key(clip,.174,.728,1.296,.69)
		_key(clip,.327,-.367,.091,.0)
		_key(clip,.477,-1.32,-2.143,-1.937)
		_key(clip,.519,-1.987,-2.63,-2.322)
		_key(clip,.561,3.661-TAU,3.471-TAU,3.14-TAU)
		_key(clip,TOSS,1.867-TAU,1.839-TAU,1.114-TAU)
		_key(clip,.734,1.459-TAU,1.354-TAU,.687-TAU)
		_key(clip,.912,.595-TAU,.821-TAU,.29-TAU)
		_key(clip,1.092,.044-TAU,.333-TAU,.159-TAU)
	var library := AnimationLibrary.new() # 附加库不触碰原版的共享行走资源。
	library.add_animation(&"Heave",clip)
	player.add_animation_library(&"Escapement",library)
	var graph := tree.tree_root.duplicate() as AnimationNodeBlendTree # 复用原生状态机和 TimeScale，拓扑只改实例副本。
	graph.disconnect_node(&"output",0)
	graph.add_node(&"Brace",limb,Vector2(528,316))
	graph.add_node(&"Wrist",stroke,Vector2(747,156))
	graph.connect_node(&"Wrist",0,&"TimeScale")
	graph.connect_node(&"Wrist",1,&"Brace")
	graph.connect_node(&"output",0,&"Wrist")
	tree.tree_root = graph
	z.signal_character_death.connect(stop)

## 在 [param clip] 的 [param t] 秒登记肩肘腕角 [param a] [param b] [param c]，三个旋转均以各自关节为轴，分件无共同图层。
func _key(clip: Animation,t: float,a: float,b: float,c: float) -> void:
	var shoulder := Vector2(55.,46.) # 原版正面肩窝。
	var hinge := shoulder+Vector2.DOWN.rotated(a)*20.52 # 取两块贴图之间的交叠处。
	var hand := hinge+Vector2.DOWN.rotated(b)*15.97 # 让腕口和真实的手掌咬合。
	var poses := [shoulder-Vector2(6.,4.).rotated(a),hinge-Vector2(9.,3.).rotated(b),hand-Vector2(10.,3.).rotated(c)] # 左上原点偏置。
	for i: int in range(3): # 原动作中的偏心坐标需要绝对位置。
		clip.track_insert_key(2*i,t,poses[i])
		clip.track_insert_key(2*i+1,t,[a,b,c][i])

## 拉动对应分件。无臂时由另一侧手掌继续完成定时任务。
func raise_arm() -> void:
	if is_instance_valid(tree):
		tree.set("parameters/Wrist/request",AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

## 原版死亡混合接管所有可见分件。
func stop() -> void:
	if is_instance_valid(tree):
		tree.set("parameters/Wrist/request",AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
