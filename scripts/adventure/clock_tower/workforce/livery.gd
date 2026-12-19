## 钟楼的原生关节服装、随身表和手部动作。头、下颌、手足与躯干由同一份 Reanim 变换驱动。
extends Node2D

## 可读的背钟、手表和发条。
const Dial := preload("res://scripts/adventure/clock_tower/workforce/dial.gd")
## 独立关节动作混入原有动画树。
const Arm := preload("res://scripts/adventure/clock_tower/workforce/gesture.gd")
## 当前角色的存活期。
var subject: Zombie000Base
## 归属原生分件的表芯。
var dial: Dial
## 嵌入旧肩轴的投掷或砸钟轨。
var arm: Arm
## 随步态时速转动的分针。
var time := .0
## 旧盒定位节点，保留啃食、移动和死亡原轨。
var box: Sprite2D

## 给 [param actor] 的静态与活动头骨各挂一套同色随身物，[param elder] 指定表镜还是礼帽。
func tailor(actor: Zombie000Base,elder: bool) -> void:
	var body := actor.body.get_node(^"BodyCorrect") as Node2D # 发型和领带不再由原版的随机初始外观切换。
	body.get_node(^"Anim_hair").hide()
	body.get_node(^"Anim_tongue").hide()
	body.get_node(^"Zombie_tie").show()
	var drop := actor.body.get_node(^"NodeDrop/Node2D_Head_Drop/Head_Drop") as Node2D # 头部失去关节后也保留配件。
	drop.get_node(^"Anim_hair").hide()
	var file := "restorer/temples" if elder else "regulator/bonnet" # 单个头饰分件，在动作树上追随颅骨。
	var texture := load("res://assets/adventure/zombies/clock_tower/"+file+".svg") as Texture2D # 图鉴与战斗各创建自己的挂点。
	for skull: Sprite2D in [body.get_node(^"Anim_head/Anim_head1"),drop.get_node(^"Anim_head1")]: # 掉落头部使用偏置后的轴心。
		var item := Sprite2D.new() # 眼窝、表镜、下颌和皮肤分别保留在对应的原动作分件。
		item.centered = false
		item.texture = texture
		item.position = skull.offset+Vector2(-6.,-3. if elder else -26.)
		skull.add_child(item)
	if not actor.is_show:
		arm = Arm.new()
		arm.attach(actor,elder)

## 给 [param actor] 原动作树中的两套头骨各装一件 [param file]，锚点 [param at] 与头颅贴图同坐标。
## [param worn] 是行走时的头部，[param fallen] 在原生断头轨里接棒。
func _headdress(actor: Zombie000Base,file: String,at: Vector2,worn: NodePath,fallen: NodePath) -> void:
	var texture := load("res://assets/adventure/zombies/clock_tower/"+file+".svg") as Texture2D # 一份专用头饰，两次挂接。
	for skull: Sprite2D in [actor.body.get_node(worn),actor.body.get_node(fallen)]: # 分件锚定颅骨，沿用原骨骼的摇头与失衡。
		var item := Sprite2D.new() # 不修改同原型的其他角色。
		item.centered = false
		item.texture = texture
		item.position = skull.offset+at
		skull.add_child(item)

## 为 [param actor] 挂接设备。物种的 19 张独立肢体贴图由变种美术映射和原生装配器管理。
func install(actor: Zombie000Base) -> void:
	subject = actor
	actor.body.add_child(self)
	var key := int(actor.zombie_type) # 实体身份决定当前分件。
	var body := actor.body.get_node(^"BodyCorrect") as Node2D # 仅机械没有人形外壳。
	if key==65 or key==66:
		body.hide()
		actor.body.get_node(^"NodeDrop").hide()
	if key==63 or key==64:
		tailor(actor,key==63)
	if key==65:
		return
	dial = Dial.new()
	dial.kind = key
	match key:
		59:
			var bell := body.get_node(^"Anim_bucket/Anim_bucket") as Sprite2D # 承接铁器骨骼的旋转和掉落动画。
			var magnet := body.get_node(^"IronNode/Anim_bucket") as Sprite2D # 磁吸时保持同一只钟的重心。
			var worn := actor.body.get_node(^"NodeDrop/Node2D_Arm1_Drop/Node2D/Anim_bucket") as Sprite2D # 砸烂后飞出的残片。
			for shell: Sprite2D in [bell,magnet,worn]: # 吊耳与断绳占据旧轴心上方的额外留白。
				shell.offset = Vector2(-5.,-29.)
			bell.add_child(dial)
			dial.position = bell.offset+Vector2(19.,38.)
		60:
			var gear := body.get_node(^"Anim_screendoor/Anim_screendoor") as Sprite2D # 门框静止，内侧擒纵锤独立活动。
			gear.add_child(dial)
			dial.position = Vector2(29.,29.)
		61:
			_headdress(actor,"winder/lenses",Vector2(-3.,-13.),^"BodyCorrect/Head/Anim_head1",^"NodeDrop/Node2D_Head_Drop/Head_Drop/Anim_head4")
			var jacket := body.get_node(^"Zombie_ladder_body") as Sprite2D # 发条轴伸出背带。
			jacket.add_child(dial)
			dial.position = Vector2(56.,.0)
		62:
			_headdress(actor,"watchman/nightcap",Vector2(-12.,-27.),^"BodyCorrect/Anim_head1",^"NodeDrop/Node2D_Head_Drop/Head_Drop/Anim_head1")
			box = body.get_node(^"Zombie_jackbox_box") as Sprite2D
			# 保留盒子的动画定位点，把三个独立箱片和弹出人偶从步态、啃食和死亡动画中持续移除。
			box.texture = null
			for name_part: String in ["box2","handle","clownneck1","clownneck2","clownneck3","clownhead"]: # 各自具有独立的显隐轨。
				var item := body.get_node_or_null(NodePath("Zombie_jackbox_"+name_part)) as CanvasItem # 个别动作没有全部箱片。
				if item!=null:
					item.modulate.a = .0
			box.add_child(dial)
			dial.position = Vector2(25.,29.)
			dial.scale = Vector2.ONE*1.34
		63:
			var coat := body.get_node(^"Zombie_body") as Sprite2D # 躯干上的肩带不会跟帽檐或下颌晃动。
			coat.add_child(dial)
			dial.show_behind_parent = true
			dial.scale = Vector2(1.152,1.299)
			dial.position = Vector2(66.,-4.)
			dial.rotation = -.14
		64:
			var glove := body.get_node(^"Zombie_outerarm_hand/Zombie_outerarm_hand") as Sprite2D # 真实手腕，挂表直到离手帧。
			glove.add_child(dial)
			dial.position = Vector2(8.,34.)
			dial.scale = Vector2.ONE*.61
		66:
			add_child(dial)
			dial.position = Vector2(.0,-49.)

## 投表从真实手腕分件移交，而非依据假定的人形高度出发。
func release_point() -> Vector2:
	if is_instance_valid(dial) and dial.is_inside_tree() and is_instance_valid(arm) and arm.wrist.is_visible_in_tree():
		return dial.global_position
	return subject.body.get_node(^"BodyCorrect/Anim_innerarm/Anim_innerarm3").global_position

## [param delta] 只采样附件本身的转动；所有肢体的预备、行进、受击和收势留给原生状态机。
## [param left] [param period] 控制读数，[param sprint] 驱动发条，[param teeth] 记录铁桶已加速次数，
## [param spent] 标记钟已离手，[param gesture] 为刚投掷后的战斗秒，[param secured] 在卸甲后立即隐藏表壳。
func pose(delta: float,left: float,period: float,sprint: float,teeth: int,spent: bool,gesture: float,secured: bool) -> void:
	var key := int(subject.zombie_type) # 角色类型在一次出生内保持不变。
	if key==65 or not is_instance_valid(dial):
		return
	if subject.is_show and key in [62,63,66]:
		time += delta
		dial.read(TAU*fposmod(time/(12. if key==62 else 2.),1.))
		return
	var rate := 1. if subject.is_show else subject.speed_factor_product() # 图鉴不读战场时间。
	time += delta*rate
	if subject.is_death:
		dial.hide()
		return
	match key:
		59,60:
			dial.visible = secured or subject.is_show
			dial.read((time if subject.is_show else teeth+left)*PI if key==59 else time*PI)
		61:
			var wound := fmod(time*.2,1.) if subject.is_show else 1.-left/maxf(period,.01) # 簧片上弦量。
			var free := clampf(sprint*.5,.0,1.) # 另一个方向释放四圈，首尾恰好回到初始齿位。
			dial.read((wound*2.+free*4.)*TAU,wound,sprint>.0)
		62:
			dial.visible = not spent
			dial.read(TAU*(1.-left/maxf(period,.1)),.0,left<3.)
		63:
			dial.visible = not spent
			dial.read(TAU*(1.-left/2.),maxf(.0,1.-(2.-left)*4.))
		64:
			dial.visible = gesture>.912
			dial.rotation = sin(time*5.381)*.29
			dial.read(time*3.47)
		66:
			dial.read(TAU*(1.-left/2.),maxf(.0,1.-(2.-left)*4.))
