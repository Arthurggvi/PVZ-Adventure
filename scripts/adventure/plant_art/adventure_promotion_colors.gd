## 一至四转共用的金、蓝、紫、黑色表，各部件根据自身贴图保留原有明暗。
extends RefCounted

## 依转职次数排列的暗部、主体和高光颜色。
const PALETTES: Array[Dictionary] = [
	{"shade": Color("46250b"), "body": Color("dba22f"), "light": Color("ffe69a")},
	{"shade": Color("11264b"), "body": Color("337cda"), "light": Color("b0ddff")},
	{"shade": Color("2b1643"), "body": Color("874bbf"), "light": Color("e0b4ff")},
	{"shade": Color("08090d"), "body": Color("272c33"), "light": Color("7a8795")},
]

## 爆炸颜色在首次出现对应转职的爆炸后才加载。
const BLAST_SHADER_PATH: String = "res://shaders/promotion_blast_palette.gdshader"

## 一档爆炸共用一份只读材质，连锁爆炸与同阶各格火焰不复制材质。
static var _blast_materials: Dictionary[int, ShaderMaterial] = {}


## 返回 [param rank] 转的爆炸材质，0 为原色，越界或资源缺失时返回空。
static func blast_material(rank: int) -> ShaderMaterial:
	if rank <= 0 or rank > PALETTES.size():
		return null
	var material: ShaderMaterial = _blast_materials.get(rank) # 已初始化的色阶直接复用。
	if material != null:
		return material
	var shader := load(BLAST_SHADER_PATH) as Shader # 未转职的爆炸无需加载此资源。
	if shader == null:
		return null
	var palette: Dictionary = PALETTES[rank - 1] # 暗部、主体与爆心沿用本体的同阶色表。
	material = ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter(&"shade_tone", palette["shade"])
	material.set_shader_parameter(&"body_tone", palette["body"])
	material.set_shader_parameter(&"light_tone", palette["light"])
	material.set_meta(&"shared_static_surface", true)
	_blast_materials[rank] = material
	return material
