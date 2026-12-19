## One batched flow visualization, sampled from the SAME moving armour paths.
## Speed-dependent wake, field-aligned filaments, independently masked history.
extends Node2D
const Motion=preload("res://scripts/character/zombie_boss/john/death/capture_motion.gd")
const Depth=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/depth_projection.gd")
const FlowShader=preload("res://scripts/character/zombie_boss/john/death/capture_stream.gdshader")
var _board:Sprite2D
var _shader:ShaderMaterial
var _parts:Array[Dictionary]=[]
var _age:float=0.
var _phase_two:bool=false
var _live:bool=false
func setup(board:Sprite2D,disk:Texture2D,parts:Array[Dictionary],p2:bool)->void:
	_board=board;_parts=parts;_phase_two=p2
	_shader=ShaderMaterial.new();_shader.shader=FlowShader;material=_shader
	_shader.set_shader_parameter("platform_tex",board.get("platform_texture"))
	_shader.set_shader_parameter("disk_tex",disk);_live=true
func advance(age:float)->void:
	_age=age
	var inv:Transform2D=_board.global_transform.affine_inverse()
	_shader.set_shader_parameter("board_x",inv.x);_shader.set_shader_parameter("board_y",inv.y)
	_shader.set_shader_parameter("board_origin",inv.origin);_shader.set_shader_parameter("clock",age)
	queue_redraw()
func _draw()->void:
	if not _live:return
	var vertices:=PackedVector2Array();var uv:=PackedVector2Array();var colors:=PackedColorArray();var indices:=PackedInt32Array()
	var count:int=21
	for rec:Dictionary in _parts:
		var motion:Motion=rec.motion
		var t:float=_age-float(rec.delay)
		if t<=.16 or t>motion.life+.49:continue
		var head:float=minf(t,motion.life)
		var eject:float=smoothstep(.07,.17,t)*(1.-smoothstep(motion.join-.21,motion.join+.14,t)) # 初速留下短薄切风线，先明确六块甲片各自的外抛方向。
		var strength:float=maxf(eject*.63,smoothstep(motion.join-.08,motion.join+.50,t)) # 逆吸后的原有流线继续延长。
		var remain:float=1.-smoothstep(motion.life,motion.life+.48,t)
		if strength*remain<.005:continue
		var width:float=(12. if int(rec.id)<2 else 8.)*(1.13 if _phase_two else 1.)*(1.-.66*eject) # 外抛的细迹保留正面图案和翻边。
		# The main plume stretches as inward velocity increases; unlike the
		# original short glow it remains legible until the horizon.
		var history:float=lerpf(.30-.13*eject,.78,smoothstep(motion.join,motion.gate_time,t)) # 开头只绘制刚飞过的分段，形成近短远长的尾迹。
		for k:int in range(count): # 同一历史点的位置、速度和深度只采一次，三股羽流复用。
			var f:float=float(k)/float(count-1) # 轨迹从甲片向尾端的归一化位置。
			var sample_t:float=clampf(head-f*history,0.,motion.life) # 实际拋射或捕获时钟。
			var state:Dictionary=motion.sample(sample_t) # 包含该时刻的真平台深度与透明度。
			var point:Vector2=state.pos # 三条丝束共用的原始轨迹。
			var velocity:Vector2=motion.velocity(sample_t) # 同时用于求方向和展宽。
			var direction:Vector2=velocity.normalized() # 历史点处的局部切线。
			if direction.length_squared()<.001:direction=(Depth.HOLE-point).normalized()
			if direction.length_squared()<.001:direction=Vector2.LEFT
			var normal:Vector2=direction.orthogonal() # 展开羽流横截面。
			var gain:float=smoothstep(45.,290.,velocity.length()) # 高速端的亮度和展宽。
			var taper:float=pow(maxf(.0,1.-f),.76) # 尾部自然收细。
			var radius:float=width*lerpf(.6,1.35,gain)*lerpf(1.,.34,float(state.sink))*taper # 受真实入盘深度压缩。
			var heat:float=smoothstep(motion.gate_time-.58,motion.gate_time+.18,sample_t) # 入口余热。
			var opacity:float=strength*remain*taper*float(state.alpha)*smoothstep(.02,.20,sample_t) # 历史点的可见性。
			for lane:int in range(3): # 中央主丝和两股次丝按横截面交错排布。
				var offset:float=float(lane-1) # 左、中、右分支。
				var wave:float=sin(f*8.+sample_t*6.+float(rec.id)*1.7+offset)*radius*.30 # 丝束微扰。
				var centre:Vector2=point+normal*(offset*radius*.78+wave) # 当前分支的中心点。
				var span:Vector2=normal*maxf(.35,radius*(.78 if lane!=1 else 1.)) # 半截面宽度。
				var c:=Color(.67+.33*gain,heat,clampf(float(state.depth)/4.6,0.,1.),opacity*(.65 if lane==1 else .29)) # 传送各丝束的光色与遮挡数据。
				var b:int=vertices.size() # 当前分支的第一枚顶点，上一截面同分支位于六个顶点前。
				vertices.append(centre+span);vertices.append(centre-span)
				uv.append(Vector2(f,0.));uv.append(Vector2(f,1.))
				colors.append(c);colors.append(c)
				if k>0:
					var a:int=b-6 # 接回同一股丝束的前一截面。
					indices.append_array(PackedInt32Array([a,a+1,b+1,a,b+1,b]))
	if not indices.is_empty():RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),indices,vertices,colors,uv,PackedInt32Array(),PackedFloat32Array())

