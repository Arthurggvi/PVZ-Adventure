## 玻璃琴跳音独演。木琴是实物，台上演员以靴底为原点逐格换原画，目光和黑白键共享真实琴架坐标。
extends Node2D

## 主角已有的跳跃、急停和踩空原画。
const Cast := preload("res://scripts/adventure/carnival/performer.gd")
## 把原画架在键面上。
const Wood := preload("res://scripts/adventure/carnival/joinery.gd")
## 前四拍，压、跃、悬、伸脚。左右脚独立绘制。
const STRIDES := [
	[&"hops1",&"springs1",&"skips1",&"hops2",&"hops2",&"skips2",&"springs2"],
	[&"hops3",&"springs3",&"skips3",&"hops4",&"hops4",&"skips4",&"springs4"]
]
## 末尾三拍的三连音直接点足，最后退到正中央的假键上。
const STEPS := [4,3,2,1,0,-1,-2,-1,0,0]
## 只有八拍，不建常驻动画播放器。舞台世界与原生战斗完全分开。
var _set := SubViewport.new()
## 围绕承重键横摇的镜头。
var _lens := Camera3D.new()
## 前后排牙齿。
var _teeth := preload("res://scripts/adventure/carnival/ivory.gd").new()
## 双目底片，在整个实体键盘后面。
var _eyes := ShaderMaterial.new()
## 原先藏在琴架背后的目光，失守时撤下，后方直接看见敲门的演员。
var _back := ColorRect.new()
## 移动台架上的演员，材质和靴底对齐只在换姿时更新。
var _guest: MeshInstance3D
## 裁到单格原画的投影板。
var _cel := QuadMesh.new()
## 无光照角色墨版，保留原画配色。
var _ink := StandardMaterial3D.new()
## 原画的靴底到图像中心。
var _pivot := Vector3.ZERO
## 黑色的脚灯投影跟着台板而不随漫画里的膝盖离地。
var _shadow := MeshInstance3D.new()
## 上次用的曝光格。
var _pose: StringName
## 沿用舞台原画页序，换键时只按索引取图。
var _costume := Cast.take_sheets(Cast.COSTUME)

## 随剧院装台。第一格被幕布遮住时在后台给三维材料预热一次，战斗中停止渲染此视口。
func _ready() -> void:
	_set.size = Vector2i(1600,900)
	_set.transparent_bg = true
	_set.own_world_3d = true
	_set.gui_disable_input = true
	_set.msaa_3d = Viewport.MSAA_2X
	_set.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_set)
	_set.add_child(_lens)
	_lens.current = true
	_lens.near = 0.075
	_lens.far = 49.0
	_teeth.assemble(_set)
	_ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_ink.alpha_scissor_threshold = 0.391
	_ink.albedo_color = Color(1.12,1.04,1.09)
	_ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_guest = Wood.fit(_set,_cel,_ink)
	_fit_shadow()
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.size = Vector2(1600,900)
	_eyes.shader = preload("res://scripts/adventure/carnival/tease.gdshader")
	_eyes.set_shader_parameter(&"eyes",load("res://assets/adventure/carnival/rush/blackkey.webp") as Texture2D)
	_back.material = _eyes
	add_child(_back)
	var printout := Sprite2D.new() # 正交电影画幅，内层是真实透视相机。
	printout.centered = false
	printout.texture = _set.get_texture()
	add_child(printout)
	pose(0.0)
	hide()

## 脚下椭圆贴在局部弧面上。用一块透明色面保留琴键自身的分缝。
func _fit_shadow() -> void:
	var disc := CylinderMesh.new() # 键面上的接触投影。
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.008
	disc.radial_segments = 32
	var matte := StandardMaterial3D.new() # 光越硬，影子越接近勃艮第红。
	matte.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matte.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matte.albedo_color = Color("33082783")
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.material_override = matte
	_shadow.mesh = disc
	_set.add_child(_shadow)

## 即时收台。无论跳过、正常播完还是中途切镜，隐藏时都不让三维视口继续工作。
func close() -> void:
	if visible:
		hide()
		_set.render_target_update_mode = SubViewport.UPDATE_DISABLED

## [param key] 为当前原画。使用场内同一份脚点和身高，不需要模拟关节。
func _paper(key: StringName) -> void:
	if key==_pose:
		return
	_pose = key
	var mark: Array = Cast.Drawings.POSES[key] # 画格在图集内的位置和注册点。
	var sheet: Texture2D = _costume[mark[0]] # 一张原画同时只能指向一张贴图。
	var rect: Rect2 = mark[1] # 原画四边保留透明放量。
	var unit := 3.8/float(mark[3]) # 等身高度用琴键宽度表示。
	var center: Vector2 = (rect.size*0.5-mark[2])*unit # 靴底到图心的物理尺寸。
	_pivot = Vector3(center.x,-center.y,0)
	_cel.size = rect.size*unit
	_ink.albedo_texture = sheet
	_ink.uv1_scale = Vector3(rect.size.x/sheet.get_width(),rect.size.y/sheet.get_height(),1.0)
	_ink.uv1_offset = Vector3(rect.position.x/sheet.get_width(),rect.position.y/sheet.get_height(),0.0)

## [param t] 从零到八。一、二、三、四拍各跳两键，随后三连音收步，最后一拍整座琴架反咬。
func pose(t: float) -> void:
	if not visible:
		show()
		_set.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_back.show()
	_shadow.show()
	var time := clampf(t,0.0,7.999) # 终点前最后一格。
	var triplet := time>=4.0 # 内部轮指不催促身体。
	var loc := (time-4.0)*3.0 if triplet else time # 拍号。
	var step := floori(loc) # 一次压键到下一次。
	var phase := loc-step # 这一跳的进度。
	var hit := 1.0-smoothstep(0.06,0.85 if triplet else 0.48,phase) # 足底落点。
	var key: int = STEPS[mini(step,9)] if triplet else -4+2*step # 这只脚蹬离的位置。
	var next: int = STEPS[mini(step+1,9)] if triplet else key+2 # 下一只脚落到的键面。
	var air := clampf((phase-0.126)/0.874,0,1) # 离地后的时间。
	var x := lerpf(key,next,air) # 按键间距匀速飞行，着陆压腿。
	var foot := _teeth.hinge(x) # 靴底不能脱离实际键面。
	var grab := smoothstep(7.04,7.38,time) # 滑音的第一百多毫秒内突然咬合。
	var rebound := sin(PI*smoothstep(7.38,7.86,time)) # 撞齿后回弹。
	var close_jaw := grab-0.077*rebound # 回弹时只能透过一线红光。
	var blank := maxf(0.0,time-6.89) # 最后一级陷下去。
	_teeth.play(time,key,close_jaw)
	foot.z += 0.818
	var reach := sin(PI*air) if not triplet else 0.0 # 腾空时投影略宽、略平。
	_shadow.visible = time<6.84
	_shadow.position = foot+Vector3(0,0.03-0.344*hit,0.013)
	_shadow.rotation.z = atan(x*0.058)
	_shadow.scale = Vector3(0.83+0.21*reach,1,0.36-0.12*reach)
	foot.y += 4.0*air*(1.0-air)*(0.245 if triplet else 1.13)-0.344*hit
	if time>=6.84:
		_paper(&"shock")
		foot.y -= blank*blank*29.0
		foot.z -= blank*6.4
	elif triplet:
		var figure := [&"skips3",&"skips2",&"sweep3",&"swing_a",&"walk4",&"dip1",&"springs2",&"stamp",&"lift"] # 快踏后跟失去支承，抬头。
		_paper(figure[mini(step,8)])
	else:
		_paper(STRIDES[step%2][mini(6,floori(phase*7.0))])
	_guest.visible = time<7.32
	_guest.position = foot+_pivot
	_fly(time,foot,close_jaw)
	var blink := sin(PI*smoothstep(3.665,3.973,time)) # 第四拍下方滚奏中快速眨眼。
	_eyes.set_shader_parameter(&"gaze",Vector4(x*0.273,hit,blink,close_jaw))

## 失守时前排观众坐到了琴的嘴里。撤掉替身、背景与脚下投影，让真实棋盘从键隙透出。
## [param t] 为咬合进度，越过一半时两排琴键接触，最后连同镜头一起吞掉。
func swallow(t: float) -> void:
	if not visible:
		show()
		_set.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_guest.hide()
	_back.hide()
	_shadow.hide()
	var snap := smoothstep(0.19,0.48,t) # 先张一格，突然闭合。
	var spring := sin(PI*smoothstep(0.48,0.73,t)) # 接触以后齿间再闪一次。
	var gulp := smoothstep(0.65,1.0,t) # 机位越过上排犬齿。
	var force := (1.0-smoothstep(0.48,0.83,t))*smoothstep(0.42,0.48,t) # 咬到时传给机身。
	_teeth.play(7.81,0,snap-spring*0.092)
	_lens.position = Vector3(-0.56+snap*0.86,1.61-snap*0.72,7.94+2.14*smoothstep(0.0,0.25,t)-0.94*snap-5.43*gulp)
	_lens.fov = 48.0+snap*6.0+spring*3.8
	_lens.look_at(Vector3(-0.23+0.31*snap,0.99*(1.0-snap)+0.21*force*sin(t*69.0),0))
	_lens.rotate_object_local(Vector3.BACK,0.064-0.119*snap+0.057*force*cos(t*67.0))

## [param t] 驱动外轨、[param foot] 是镜头注视的实物落点。[param bite] 把摄影机挤到上下牙缝间。
func _fly(t: float, foot: Vector3, bite: float) -> void:
	var opening := 1.0-smoothstep(0.0,1.74,t) # 从偏侧的琴键飞回中轴。
	var lift := smoothstep(3.41,4.05,t) # 三连音时从略高位置向下拍。
	var pull := 1.0-smoothstep(5.8,6.89,t) # 最后猛拉到正面。
	var spin := sin(PI*t/4.0)*pull # 反向摇摄。
	var nudge := sin(t*113.0)*sin(PI*smoothstep(7.37,7.94,t)) # 压扁时机身弹了一下。
	_lens.position = Vector3(-2.81*opening+1.89*spin,2.68+lift*pull*2.75,11.76-opening*2.62-1.05*lift*pull-2.67*bite-5.78*smoothstep(7.52,7.96,t))
	_lens.fov = 54.0+2.1*spin-1.65*opening+3.4*bite
	_lens.look_at(Vector3(foot.x*(0.23+0.475*opening),-0.21-0.47*lift*pull+0.046*nudge,0.0))
	_lens.rotate_object_local(Vector3.BACK,deg_to_rad(6.2*opening-4.5*spin+1.8*nudge))
