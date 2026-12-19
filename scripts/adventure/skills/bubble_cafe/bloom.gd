## 回响之灯的引爆表现。只绘制茶冠、奶花和星糖，命中仍归友方屏障宿主。
extends MingLanternUnderwaterBlast

## 统一的茶具调色和手绘茶冠。
const Art := preload("res://scripts/adventure/skills/bubble_cafe/service.gd")

## 用来代替原生水雾的局部拉花面片，与原生爆炸共用 [member extent]。
func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_field = Art.rosette(self, extent)

## [param delta] 为战斗秒，爆心散去后仅保留短暂的余光。
func _process(delta: float) -> void:
	_age += delta
	if _age >= 1.12:
		queue_free()
		return
	_field.set_shader_parameter(&"age", _age)
	queue_redraw()

## 茶花开后，星糖沿射线加速下落，气泡渐隐。
func _draw() -> void:
	var flash := 1.0 - smoothstep(0.03,0.29,_age) # 亮芯先于落回的奶沫散开。
	MingLanternArt.glow(self,Vector2.ZERO,extent*2.52,Color("ffdc77",0.85*flash))
	Art.crown(self,_age,extent.x*1.76,extent.y*1.12)
	Art.drops(self,Vector2.ZERO,extent,_age,23)
	Art.glint(self,Vector2(0,-9),minf(extent.x,extent.y)*0.71*flash,Art.CREAM,flash)
	for index: int in 6: # 余波沿花瓣交点留下短暂高光。
		var dir := Vector2.from_angle(float(index)*TAU/6.0) # 围绕爆心分布。
		var t := clampf((_age-index*0.022)/0.92,0.0,1.0) # 依次点亮。
		var point := dir*extent*(1.0-exp(-t*5.0)) # 与外圈传播方向相同。
		Art.glint(self,point,11.0,Art.GLASS if index%2 else Art.CREAM,sin(t*PI))

## [param lighting] 只投射一层暖色闪光和一层扩散的清透反光。
func draw_scene_light(lighting: MingLanternLighting) -> void:
	var radius := 1.0-exp(-7.7*_age) # 与贴地着色器的前沿对应。
	lighting.cast(self,Vector2.ZERO,extent*1.38,Art.HONEY,0.38*(1.0-smoothstep(0.013,0.43,_age)))
	lighting.cast(self,Vector2.ZERO,extent*(radius/0.72),Art.GLASS,0.20*(1.0-smoothstep(0.18,0.88,_age)),true)
