## 原图分区、骨段旋转和脚底IK驱动的死亡身体；固定节点池，无整图缩放退场。
extends Node2D
const BodyShader=preload("body.gdshader") # 裸动作与独立预览默认表面。
const Score=preload("../score.gd") # 唯一时序。
const Skeleton=preload("skeleton.gd") # 连续骨架。
const Underbody=preload("underbody.gd") # 已有开放胸腹姿态提供遮挡清理底板。
const Arms=preload("parts.gd") # 机械臂、腿甲和靴分段刚性，不拉扯躯干与衣料。
const Parts=preload("skin.gd") # 区域网格池。
var poses:Array=[] # 已解码源姿态和源图。
var materials:Array[ShaderMaterial]=[] # 环境接收器共享这一组表面。
var anchors:Dictionary={} # 当前真实世界锚点。
var state:Dictionary={} # 特效和碎片读取的帧快照。
var plain:bool=false # 裸动作检查开关。
var destroyed:bool=false # 本体是否完成瓦解。
var render_shader:Shader # 正式舞台可注入原生环境材质。
var skeleton=Skeleton.new() # 唯一骨架解算器。
var arms=Arms.new() # 刚性机械肢体分层。
var parts=Parts.new() # 固定网格绘制池。
var underbody:Node2D # 仅胸腹清理底板。
var previous_root:Vector2 # 计算真实根部速度。
var previous_time:float=-1. # 上次采样时刻。
## [param debug_plain]关闭内部光和毁伤，便于直接审动作。
func bind(debug_plain:bool=false)->void:
	plain=debug_plain
	var root:String=get_script().resource_path.get_base_dir().path_join("../assets/") # 同目录资产根。
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(root+"pose_meshes.json")) # 骨段数据。
	var hinges:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(root+"rig_hinges.json")) # 可见机械铰接点。
	for row:Dictionary in data.poses:
		var points:Dictionary={} # 源姿态本地锚点。
		for key:String in row.anchors:points[key]=Vector2(row.anchors[key][0],row.anchors[key][1])
		for key:String in hinges.get(str(int(row.id)),{}):
			var point:Array=hinges[str(int(row.id))][key]
			points[key]=Vector2(point[0],point[1])
		var region_image:Image=Image.load_from_file(root+"render_regions_%02d.png"%int(row.id)) # 原像素机械部件精确标签。
		poses.append({"texture":load(root+String(row.file)),"mask":ImageTexture.create_from_image(region_image),"anchors":points})
	parts.bind(self,data,render_shader if render_shader!=null else BodyShader,poses)
	materials=parts.materials
	arms.bind(self,data,render_shader if render_shader!=null else BodyShader);materials.append_array(arms.materials)
	underbody=Underbody.new();add_child(underbody)
	underbody.bind(root,poses,render_shader if render_shader!=null else BodyShader);materials.append(underbody.mat)
	var mask:Texture2D=load(root+"../fragments/total_delete_mask.png") if ResourceLoader.exists(root+"../fragments/total_delete_mask.png") else null # 精确拆壳遮罩。
	if mask!=null:
		for mat:ShaderMaterial in materials:mat.set_shader_parameter("detach_mask",mask)
	sample(0.,true)
## [param time]实际秒；[param final]决定时长，尾声按真实秒积分。
func sample(time:float,final:bool)->void:
	var clock:float=Score.clock(time,final) # 统一动作时钟。
	var phase:Dictionary=Score.pose(clock) # 统一姿态区间。
	var age:float=time-Score.main_time(final) # 主爆后不改变物理秒长。
	var local:Dictionary=skeleton.solve(poses,phase,clock,age) # 实际分段骨架。
	anchors.clear()
	for key:String in local:anchors[key]=to_global(local[key])
	_aliases()
	var root:Vector2=anchors.pelvis # 当前根部世界位置。
	var velocity:Vector2=(root-previous_root)/maxf(time-previous_time,.001) if previous_time>=0. and time>previous_time else Vector2.ZERO # 根部速度。
	previous_root=root;previous_time=time
	state={"world":anchors,"energy":Score.load_power(time) if age<0. else exp(-age*2.6),"damage":smoothstep(2.2,5.6,clock),"root_velocity":velocity,"clock":clock,"effect_height":270.}
	parts.update(phase,poses,local,anchors,age,plain,float(state.energy))
	arms.update(phase,poses,local,anchors,age,plain,float(state.energy))
	underbody.sample(local,anchors,age,plain);underbody.mat.set_shader_parameter("heat",float(state.energy))
	destroyed=not plain and age>=1.40
	queue_redraw()
## 桥面与支撑分别保留，悬空鞋不提供接地光源。
func _aliases()->void:
	anchors.chest=anchors.chest_core;anchors.deck=global_position
	var near:Vector2=anchors.near_sole_contact # 近侧鞋底。
	var far:Vector2=anchors.far_sole_contact # 远侧鞋底。
	var nw:float=1.-smoothstep(2.,14.,maxf(0.,-to_local(near).y)) # 近脚承重权重。
	var fw:float=1.-smoothstep(2.,14.,maxf(0.,-to_local(far).y)) # 远脚承重权重。
	anchors.feet=(near*nw+far*fw)/maxf(nw+fw,.001) if nw+fw>.001 else (near if near.y>far.y else far)
	anchors.left_hand=anchors.far_palm;anchors.right_hand=anchors.near_palm
	anchors.left_shoulder=anchors.far_shoulder;anchors.right_shoulder=anchors.near_shoulder
	anchors.left_elbow=anchors.far_elbow;anchors.right_elbow=anchors.near_elbow
## 两脚接地阴影依据实际鞋底高度，保持落脚证据。
func _draw()->void:
	if anchors.is_empty():return
	var strength:float=1. if plain else 1.-smoothstep(.7,1.,float(state.get("damage",0.))) # 本体消散后收掉旧阴影。
	for key:String in ["near_sole_contact","far_sole_contact"]:
		var point:Vector2=to_local(anchors[key]) # 当前鞋底。
		var height:float=maxf(0.,-point.y) # 离地高度。
		draw_set_transform(Vector2(point.x,0.),0.,Vector2(1.+height*.018,.19))
		draw_circle(Vector2.ZERO,20.,Color(.015,.01,.025,.23*strength*(1.-smoothstep(2.,18.,height))))
	draw_set_transform(Vector2.ZERO)
