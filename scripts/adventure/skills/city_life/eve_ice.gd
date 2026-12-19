## 北极星落地后，反光斑马线随真实冰面格网一起生成和融化，短暂的雪花沿原生落点喷出。
extends "res://scripts/adventure/skills/eve_star_ice.gd"

## 雪花与交通冰晶。
const Patrol := preload("res://scripts/adventure/skills/city_life/eve_patrol.gd")
## 分件与光晕。
const Fx := preload("res://scripts/adventure/skills/city_life/field.gd")

## 传递 [param center]、[param cells]、[param anchor]、[param incoming]、[param visual_seed] 与 [param spark_z]。
## 在完成实格裁切与接缝处理后，只给当前材质开启路面纹理。
func configure(center: PlantCell, cells: Array[PlantCell], anchor: Vector2,
		incoming: Vector2, visual_seed: int, spark_z: int) -> void:
	super(center, cells, anchor, incoming, visual_seed, spark_z)
	_ice_material.set_shader_parameter(&"patrol_lanes", true)
	_sparks.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

## 父画布单位是一整格。保留细小的原生星屑，另在贴地处压出喷雪和一枚金芯星徽。
func _draw_sparks() -> void:
	if _spark_age >= SPARK_SECONDS:
		return
	var u := _spark_age / SPARK_SECONDS # 每发在原来冰花的时间内收束。
	var a := Fx.gate(u, -0.03, 0.13, 0.46, 1.0) # 露出下方冻结范围。
	var burst := 1.0 - pow(1.0 - u, 3.0) # 结晶外推。
	Fx.glow(_sparks, Vector2.ZERO, Vector2(2.63, 1.92), Color(Patrol.BLUE, 0.88 * a))
	Fx.stamp(_sparks, Patrol.SHEET, 5, Vector2(0, 0.18), (0.73 + 1.12 * burst), 0.0, Color(Color.WHITE, a * 0.94),
		Vector2(1, 0.69 - 0.21 * u), Vector2(255, 437))
	Fx.stamp(_sparks, Patrol.SHEET, 4, Vector2(0, -0.34 * burst), 0.82 - 0.41 * u, -0.54 + 1.89 * burst, Color(Color.WHITE, a), Vector2(1.0, 0.84))
	super()
