## 开场尾流的共享软蒙版。两种材质都以近景领机实绘姿态做逆向采样。
extends RefCounted

## 领机采图区域和实际绘制的机体矩形。
const Aircraft := preload("res://scripts/adventure/garden_airship/sky_duke/sky_duke_flyby_plane.gd")
## 保留原仲裁者涂色、告警和机翼材质；尾焰沿用同一尾缘。
const HULL := preload("res://shaders/adventure/arbiter_x_hull_warning.gdshader")
const EXHAUST := preload("res://shaders/adventure/wonderland/sky_duke_wake_exhaust.gdshader")
## Offline-baked R8 tail profile for fighter/idle.png, BODY_UV and the original radius-9 kernel.
## Regression test regenerates all bytes from the original artwork; no GPU readback at spawn.
const PROFILE_BASE64 := "jImGhISEhIWFhoaHiYqLjI2Njo+QkJGSk5OUlZaWl5eYmZmampubnJydnZ6en6CgoKGhoaKioqKioqKhoaGhoKCgn5+fnp6dnZycnZ+hpamts7nAx83S19vf4uTl5ufn6Ojo6enp6enp6eno6Ojo6Ofn5+bm5ubm5eXl5eXl5eXk5OTk5eXl5ebn5+jp6err6+zt7e7u7+/w8fLz9PX29/f4+Pj4+Pj4+Pj4+Pj4+Pf39/b29fX09PPz8/Pz8vLy8vLy8fHx8fDw8O/v7u7t7evq6Obk4d7b2NXS0M7MysnIx8fHxsbGxsbGxsbGxsXFxMTDwsLBwL+/vr69vLy7u7q6ubm4t7e2trW0tLOysrGwsK+vr6+vr6+wsbGys7S0tbW1tbSzsa+sqaWinZmWkpCOjIqJiYqL"

## 全队共用的机壳软蒙版材质。
var hull_material: ShaderMaterial
## 全队双尾焰共用的软蒙版材质。
var exhaust_material: ShaderMaterial


## Prepare shared materials from the original, offline-baked mask without reading back the GPU.
func prepare(body: Texture2D) -> bool:
	var crop := Rect2i(Aircraft.BODY_UV)
	if body == null or not Rect2i(Vector2i.ZERO, Vector2i(body.get_size())).encloses(crop):
		return false
	var texels: PackedByteArray = profile_data()
	if texels.size() != crop.size.y:
		return false
	var profile := ImageTexture.create_from_image(Image.create_from_data(texels.size(), 1, false, Image.FORMAT_R8, texels))
	hull_material = _make_material(HULL, profile)
	exhaust_material = _make_material(EXHAUST, profile)
	return true


## [param pose] 同帧绘制领机。[param view] 是它所在的逻辑视口，[param age] 为归一掠过时间。
func update(pose: Transform2D, view: Rect2, age: float) -> void:
	var bounds: Rect2 = Aircraft.BODY_RECT # 领机局部坐标换成纹理裁区内的 0 到 1 坐标。
	var normalized := Transform2D(Vector2.RIGHT / bounds.size.x, Vector2.DOWN / bounds.size.y,
		-bounds.position / bounds.size) # 保留机身的旋转、透视比例和尾缘偏移。
	var from_screen := Transform2D(Vector2.RIGHT * view.size.x, Vector2.DOWN * view.size.y,
		view.position) # 从材质 SCREEN_UV 投回同一领机画幅。
	var mapping: Transform2D = normalized * pose.affine_inverse() * from_screen # 屏幕像素到实绘机身。
	var row_x := Vector4(mapping.x.x, mapping.y.x, mapping.origin.x, age) # 末分量仅用于柔边内的尾流扰动。
	var row_y := Vector3(mapping.x.y, mapping.y.y, mapping.origin.y) # 每行找到原画真实机尾轮廓。
	for material: ShaderMaterial in [hull_material, exhaust_material]: # 两份公共材质，无需对单位逐个重画或换父节点。
		material.set_shader_parameter(&"opening_wake_x", row_x)
		material.set_shader_parameter(&"opening_wake_y", row_y)


## Stable byte representation used by the offline regression oracle.
static func profile_data() -> PackedByteArray:
	return Marshalls.base64_to_raw(PROFILE_BASE64)


## 用 [param shader] 和共享 [param profile] 制作仅在开场使用的原画材质。
static func _make_material(shader: Shader, profile: ImageTexture) -> ShaderMaterial:
	var material := ShaderMaterial.new() # 原场景的公共材质保持原本参数。
	material.shader = shader
	material.set_shader_parameter(&"opening_wake_enabled", true)
	material.set_shader_parameter(&"opening_wake_tail", profile)
	return material
