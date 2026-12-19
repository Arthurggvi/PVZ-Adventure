## 路线牌的四边形固定拓扑。仅在真实二维面积存在时提交索引三角形。
## 纹理 UV 与角点顺序不变；不交由通用凹多边形剖分器猜测近侧视角拓扑。
extends RefCounted

const INDICES: Array[int]=[0,1,2,0,2,3]

static func visible(points: PackedVector2Array)->bool:
	if points.size()!=4:
		return false
	for point: Vector2 in points:
		if not point.is_finite():
			return false
	var first: float=(points[1]-points[0]).cross(points[2]-points[0])
	var second: float=(points[2]-points[0]).cross(points[3]-points[0])
	# 同一凸平面上的两三角形应当同向；翻面允许绕序整体反转。
	return absf(first)>.01 and absf(second)>.01 and signf(first)==signf(second)

static func draw(canvas: RID,points: PackedVector2Array,tint: Color,uvs: PackedVector2Array=PackedVector2Array(),texture: RID=RID())->void:
	if visible(points):
		RenderingServer.canvas_item_add_triangle_array(canvas,PackedInt32Array(INDICES),points,PackedColorArray([tint]),uvs,PackedInt32Array(),PackedFloat32Array(),texture)
