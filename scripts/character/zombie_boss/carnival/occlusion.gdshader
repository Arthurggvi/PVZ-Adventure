// 台口机房画在二维前景。用备用屏底框的两个投影点裁掉被实物盖住的部分。
shader_type canvas_item;
render_mode unshaded;

uniform vec3 edge = vec3(0.0, 0.0, 1.0); // 机房局部坐标里的有向直线。正值在屏下，默认全显。
varying float below; // 当前绘制顶点到屏底的有向距离。

void vertex() {
	below = dot(vec3(VERTEX, 1.0), edge);
}

void fragment() {
	if (below < 0.0) {
		discard;
	}
}
