## Small dry-grass clumps built once from blade triangles. Roots never move.
extends MeshInstance2D

const GRASS_SHADER := preload("res://shaders/adventure/wonderland/badlands_grass.gdshader")

func configure(roots: PackedVector2Array, seed_value: int, scale_factor: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	for root: Vector2 in roots:
		for blade in range(15):
			var p := root + Vector2(rng.randf_range(-11, 11), rng.randf_range(-2, 2)) * scale_factor
			var h := rng.randf_range(12.0, 27.0) * scale_factor
			var lean := rng.randf_range(-17.0, 17.0) * scale_factor
			var w := rng.randf_range(0.6, 1.4) * scale_factor
			var phase := rng.randf()
			var base := Color(0.44, 0.25, 0.11)
			var mid := Color(0.72, 0.49, 0.22).lerp(Color(0.91, 0.72, 0.38), rng.randf())
			var tip := Color(0.88, 0.66, 0.35)
			var points := [p + Vector2(-w, 0), p + Vector2(w, 0),
				p + Vector2(lean * 0.35, -h * 0.55), p + Vector2(lean, -h)]
			for index in [0, 1, 2, 1, 3, 2]:
				vertices.append(Vector3(points[index].x, points[index].y, 0))
				colors.append([base, base, mid, tip][index])
				uvs.append(Vector2(phase, [0.0, 0.0, 0.55, 1.0][index]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var blade_mesh := ArrayMesh.new()
	blade_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = blade_mesh
	var mat := ShaderMaterial.new()
	mat.shader = GRASS_SHADER
	material = mat

func advance(clock: float, strength: float) -> void:
	var mat := material as ShaderMaterial
	mat.set_shader_parameter("clock", clock)
	mat.set_shader_parameter("strength", strength)
