## 贴着实际桥板向外掀起的炉灰。桥缝后的涡头卷起，贴地的一面拖出高速薄雾。
extends Node2D

## 与演出中的放电共用定容三角缓存，所有气流一次提交。
const TrianglePool=preload("triangle_pool.gd")
## 用体积场同一张密度图打散风缘。
const GaleShader=preload("deck_gale.gdshader")
## 世界透视、钢桥和材质的所有者。
var field:Node
## 各行实桥的左右端与高度。
var rails:Array[Vector3]=[]
## 本帧开闸、主爆、压力、气流中心与范围。
var state:Dictionary={}
## 爆心的实际落脚点。
var foot:Vector2
## 三角缓存及控制相位的材质。
var pool:=TrianglePool.new()
## 烟尘卷边的低频密度。
var ink:=ShaderMaterial.new()
## 每帧复用的属性数组，分别为位置、颜色、密度坐标与三角索引。
var points:=PackedVector2Array()
var shades:=PackedColorArray()
var coords:=PackedVector2Array()
var indices:=PackedInt32Array()

## [param spatial] 提供当前镜头的投影。[param rows] 是正式战场桥面区间，[param anchor] 为乔所在桥跨。
func bind(spatial:Node,rows:Array[Vector3],anchor:Vector2)->void:
	field=spatial;rails=rows;foot=anchor
	ink.shader=GaleShader;ink.set_shader_parameter("grain",spatial.atlas);material=ink
	hide()

## [param q] 提供两击和持续负载的同一演出时钟。
func sample(q:Dictionary)->void:
	state=q
	visible=float(q.launch_age)>=0. and float(q.age)<2.35
	if visible:
		ink.set_shader_parameter("clock",q.t)
		queue_redraw()

## 在 [param row_y] 的支撑面上投影 [param base]，并抬离桥面 [param lift] 个世界像素。
func _project(base:Vector2,row_y:float,lift:float)->Vector2:
	var pos:=base-Vector2(0.,lift) # 烟尘沿实际桥面纵深前进，高度独立。
	if not is_instance_valid(field.relief) or not field.relief.active:return pos
	var bend:Vector3=field.relief.geometry.deck_bend(base) # 灰锋在掀起的钢板上保持接地。
	var depth:float=field.projector.deck_depth(row_y)+bend.z
	return field.projector.point(pos+Vector2(bend.x,bend.y),depth)

## [param rail] 为真实栈道。[param travel] 是包头距乔的世界距离，[param seed] 固定每股风的形态。
## [param gain] 调制携尘量，[param size] 决定波包尺度，[param outward] 区分长距离主冲和另一侧短回流。
func _ribbon(rail:Vector3,travel:float,seed:float,gain:float,size:float,outward:float)->void:
	if gain<=.018 or travel<0.:return
	var front:float=foot.x+travel*outward # 波头高速离开爆心。
	var length_px:float=(198.+88.*sin(seed*3.7))*size # 前端卷起，后方拉出有速度感的低矮尾迹。
	var left:float=rail.x-106. # 两端保留一小段冲出桥头的飞灰。
	var right:float=rail.y+114.
	if maxf(front,front-outward*length_px)<left or minf(front,front-outward*length_px)>right:return
	var start:int=points.size() # 本股烟尘的一条背光面和一道狭窄迎风折面共棱。
	var lane_offset:float=sin(seed*5.3)*16. # 让几缕风贴在不同的铆钉线上。
	var height:float=(22.+11.*cos(seed*4.8))*size # 遇桥缝后有区别地卷起。
	var swirl:float=sin(travel*.009+seed*1.9) # 迎风头随行进翻卷，末梢落回板面。
	for j:int in range(15): # 足够形成窄钩形头部，又保持固定顶点上限。
		var u:float=float(j)/14. # 从残雾尾部到迎风尖端。
		var crest:float=smoothstep(.57,.87,u)*(1.-smoothstep(.88,1.,u)) # 上翻后向下扣回的涡头。
		var billow:float=pow(maxf(0.,sin(u*PI)),.73) # 两端自然削尖。
		var hook:float=smoothstep(.84,1.,u) # 涡尖越过桥缝后向上风侧反卷。
		var x:float=front-outward*(1.-u)*length_px+outward*(crest*.50-hook*.78)*height
		var drift:float=(rail.z-foot.y)*clampf(travel/1300.,0.,1.)*.095 # 爆心向外扇开的平面流场。
		var y:float=rail.z+lane_offset+drift+billow*(3.*sin(u*8.+seed)+4.*swirl)
		var veil:float=height*(.10*billow+crest*(.83+.24*swirl)+hook*(.53+.22*swirl)) # 尖端被带起后从涡心背面穿过。
		var width:float=height*billow*(.18+.35*crest)
		var along_deck:float=height*(.46*billow+.28*crest) # 风尾与桥面有真实接触宽度。
		var base:=Vector2(x,y) # 未投影的桥板采样位置。
		var alpha:float=gain*billow*smoothstep(left-10.,left+65.,x)*(1.-smoothstep(right-60.,right+15.,x))
		points.append(_project(base+Vector2(0.,along_deck),y+along_deck,maxf(0.,veil-width)))
		points.append(_project(base,y,veil+width*.67))
		points.append(_project(base-Vector2(0.,along_deck*.49),y-along_deck*.49,veil+width))
		shades.append(Color(.032,.055,.093,alpha*.24))
		shades.append(Color(.50,.70,.84,alpha*.86))
		shades.append(Color(.92,.97,1.,alpha*.98))
		for edge:int in range(3):coords.append(Vector2(u+seed,float(edge)*.5)) # 相邻烟带从不同图集区域取样。
		if j>0:
			var k:int=start+j*3 # 两段相连的烟幕剖面。
			indices.append_array(PackedInt32Array([k-3,k-2,k,k,k-2,k+1,k-2,k-1,k+1,k+1,k-1,k+2]))
	for flake:int in range(4): # 桥面的煤灰和钢屑被同一阵风抛起，从纹理上方掠过。
		var flight:float=fposmod(travel*(.0032+flake*.00026)+seed*.63+flake*.37,1.) # 一次抛起再落下的弧线。
		var x:float=front-outward*(.17+.115*flake)*length_px+outward*flight*41.
		if x<left or x>right:continue
		var lift:float=height*(.11+(.42+.14*flake)*sin(PI*flight))
		var position:=Vector2(x,rail.z+lane_offset+flake*3.1)
		var tip:Vector2=_project(position,position.y,lift)
		var tail:Vector2=_project(position-Vector2(outward*(4.+flake*2.1)*size,0.),position.y,lift+(flight-.5)*4.)
		var wing:Vector2=(tip-tail).orthogonal().normalized()*size*(.79+.26*flake)
		var id:int=points.size() # 迎风小切面在有限寿命内亮起。
		var opacity:float=sin(PI*flight)*gain*.88
		points.append_array(PackedVector2Array([tail,tip+wing,tip-wing]))
		shades.append_array(PackedColorArray([Color(.07,.13,.22,opacity*.27),Color(.77,.91,1.,opacity),Color(.22,.32,.47,opacity)]))
		coords.append_array(PackedVector2Array([Vector2(seed,.3),Vector2(seed+.15,.8),Vector2(seed+.15,.4)]))
		indices.append_array(PackedInt32Array([id,id+1,id+2]))

func _draw()->void:
	if state.is_empty() or not visible:return
	points.clear();shades.clear();coords.clear();indices.clear()
	var main_age:float=state.age # 两次主声起音之间的间隔保持与总谱一致。
	var age:float=main_age if main_age>=0. else float(state.launch_age)
	var span:float=1. if state.final else .66 # 局部版在更近的桥跨内衰减。
	var sustain:float=float(state.column)*(1.-float(state.hush)) # 爆发间隙有持续贴地的低风压。
	for row:int in range(rails.size()): # 每股风均依附一层实际桥板。
		var rail:Vector3=rails[row]
		var crossing:float=absf(rail.z-foot.y)*1.55 # 气流到达每层钢桥的不同传播距离。
		var force:float=(1. if state.final else .72)*(1.-smoothstep(160.*span,740.*span,crossing))
		var front:float=age*1260.-crossing # 桥面挠度和冲击风使用相同传播速度。
		for i:int in range(3): # 波头、延后剥离的厚风片、反方向的小股冲刷。
			var sign_x:float=1. if i==2 else -1.
			var seed:float=.31+row*1.37+i*.62
			_ribbon(rail,front-i*79.,seed,force*(1. if main_age>=0. else .77),span*(2. if main_age>=0. else 1.47),sign_x)
		if sustain>.015:
			for k:int in range(2): # 过载段的连续阵风，各栈道保有不同的经过时刻。
				var seed:float=row*1.27+k*.91+.76
				var phase:float=fposmod(age*(.65+.055*cos(seed))+seed*.73,1.)
				var travel:float=phase*(1080.*span)
				var strength:float=force*sustain*smoothstep(0.,.12,phase)*(1.-smoothstep(.81,1.,phase))
				if age*1260.>crossing+travel:_ribbon(rail,travel,seed,strength,span*(1.49+.47*sin(seed)),-1.)
	if not indices.is_empty():pool.submit(self,indices,points,shades,coords)
