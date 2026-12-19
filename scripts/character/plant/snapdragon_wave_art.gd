## 火浪表现直接读取同一爆心矩形；原画火舌从死亡点朝实际范围扩散。
extends Node2D

## 击杀火浪单独复用原生火舌素材；主喷火使用独立的卷焰图集。
const ATLAS: Texture2D = preload("res://assets/adventure/plants/snapdragon/atlas.png")
## 原生火浪使用三种交错的火舌与小面积火芯。
const TONGUES: Array[Rect2] = [Rect2(1,787,51,63), Rect2(107,787,44,67), Rect2(955,745,49,71)]
## 波及范围内的小面积高温火芯裁片。
const CORE := Rect2(54,787,51,63)
## 原生火浪的色板着色器。
const PALETTE_SHADER: Shader = preload("res://shaders/snapdragon_flame_palette.gdshader")
## 紫焰、暗焰、血炎和冥炎的原生火浪色调。
const TONES: Array = [
	[Color("#170627"), Color("#9429dc"), Color("#f4dcff")],
	[Color("#27050b"), Color("#851824"), Color("#e05b41")],
	[Color("#34000a"), Color("#f00b32"), Color("#ff9a9b")],
	[Color("#0b070b"), Color("#d2162d"), Color("#fffaf7")],
]
const LIFE: float = 0.56 ## 火浪余焰寿命，战斗秒。
var _shot: RepeaterShotContext ## 原战局身份。
var _bounds: Rect2 ## 真正用于本次区域物理查询的本地矩形。
var _patches: Array[Rect2] = [] ## 实际开放行的可见片段，不在封闭行着火。
var _age: float = 0.0 ## 与物理时钟同步。
var _palette: int ## 与造成击杀的主火焰相同。

## 用 [param palette] 创建原有火浪材质，零号色板直接绘制原生火舌。
static func _material_for(palette: int) -> ShaderMaterial:
	if palette <= 0 or palette > TONES.size():
		return null
	var result := ShaderMaterial.new() # 一道火浪共用一个原生材质。
	var tones: Array = TONES[palette - 1] # 火浪沿用对应原生色板。
	result.shader = PALETTE_SHADER
	result.set_shader_parameter("shadow_tone", tones[0])
	result.set_shader_parameter("middle_tone", tones[1])
	result.set_shader_parameter("core_tone", tones[2])
	return result


## [param footprint] 为伤害查询唯一世界矩形；[param lane] 限制有效行；[param palette] 为来源火色。
static func spawn(shot: RepeaterShotContext, footprint: Rect2, lane: int, palette: int) -> void:
	var visual = new() # 每波仍只实例化单个绘制节点。
	visual._shot = shot
	visual._palette = palette
	visual._bounds = Rect2(-footprint.size/2.0,footprint.size)
	var center: Vector2 = footprint.get_center() # 死亡受击点及物理查询中心。
	for row: int in range(lane-1,lane+2):
		if not shot.game.zombie_manager.is_lane_open(row):
			continue
		var cell: PlantCell = shot.board.nearest_cell(center,row) # 按真实棋盘行高裁剪区域。
		if cell==null:
			continue
		var rect: Rect2 = cell.get_global_rect()
		var clipped: Rect2 = footprint.intersection(Rect2(Vector2(footprint.position.x,rect.position.y),Vector2(footprint.size.x,rect.size.y)))
		if clipped.has_area():
			visual._patches.append(Rect2(clipped.position-center,clipped.size))
	visual.material=_material_for(palette)
	visual.z_index=(lane+1)*50+45
	shot.game.bullets.add_child(visual)
	visual.global_position=center

## [param delta] 是有效战斗时间。
func _physics_process(delta: float) -> void:
	if not _shot.is_active():
		queue_free()
		return
	_age+=delta
	if _age>=LIFE:
		queue_free()
		return
	queue_redraw()

## 先从爆心爆发，再在实际区域内生成不同相位的放射火舌；不绘制规则火墙或盘外火焰。
func _draw() -> void:
	var t: float = clampf(_age/LIFE,0.0,1.0) # 总体动画进度。
	var fade: float = 1.0-smoothstep(0.18,1.0,t)
	var cell_width: float = _bounds.size.x/3.0
	var cell_height: float = _bounds.size.y/3.0
	for patch: Rect2 in _patches:
		for i: int in range(5):
			var phase: float = i*2.13+patch.get_center().y*0.021
			var target: Vector2 = Vector2(patch.position.x+patch.size.x*(0.10+0.20*i),patch.get_center().y+patch.size.y*0.12*sin(phase))
			var distance: float = (target/_bounds.size).length()
			var advance: float = 0.58+0.42*(1.0-pow(1.0-minf(1.0,t*4.0),3.0))
			var point: Vector2 = target*advance # 由死亡中心向外扩散。
			point.y=clampf(point.y,patch.position.y+patch.size.y*0.12,patch.end.y-patch.size.y*0.12)
			var strength: float = fade*(0.65+0.35*sin(phase+t*6.5+distance))
			var size := Vector2(cell_width*0.49,cell_height*(0.48+0.40*sin(t*PI)))*(0.85+0.15*cos(phase))
			draw_set_transform(point,signf(target.x)*0.36+sin(phase)*0.19,Vector2.ONE)
			var region: Rect2 = TONGUES[posmod(i+int(patch.get_center().y),TONGUES.size())]
			if _palette==4:
				var rim: Vector2 = size*1.16
				draw_texture_rect_region(ATLAS,Rect2(-rim/2.0,rim),region,Color(0.03,0.02,0.03,strength))
			draw_texture_rect_region(ATLAS,Rect2(-size/2.0,size),region,Color(1,1,1,strength))
			if i%2==0:
				var core: Vector2 = size*0.44
				draw_texture_rect_region(ATLAS,Rect2(-core/2.0,core),CORE,Color(1,1,1,strength*0.7))
	draw_set_transform(Vector2.ZERO)
