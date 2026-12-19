// 水黾的跗节贴住当前波峰，身体随胸部下方同一片水面倾斜。甲壳上保留一条树冠反光。
shader_type spatial;
render_mode world_vertex_coords, unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/adventure/sunlit_stream/current.gdshaderinc"
varying float sun; // 树缝的直射光。
varying float kind; // 躯干、细足与复眼的蜡质程度。

void vertex() {
	kind = UV2.x;
	vec2 hub = MODEL_MATRIX[3].xz; // 躯干围绕胸部浮动，六足按实际落点采样。
	vec2 t = kind>2.5 ? VERTEX.xz : hub;
	vec2 offset; // 和溪面相同的几何波。
	vec3 dh = river(t,offset); // 杆件首尾共用水面的切线。
	VERTEX.y += dh.z+dot(dh.xy,VERTEX.xz-t)+.021*ripples(t).z;
	sun = clearing(VERTEX);
}

void fragment() {
	vec3 n = normalize(NORMAL); // 甲壳上的亮纹。
	float diffuse = abs(dot(n,normalize(vec3(-.57,.63,.56)))); // 低角度侧光。
	float wet = abs(dot(n,normalize(vec3(.15,.57,.794)))); // 面向水光的一侧。
	float rim = pow(1.-clamp(abs(dot(n,VIEW)),.0,1.),3.); // 细足边缘银毫。
	float hard = pow(wet,kind>1.5?48.:22.); // 圆眼上的树隙。
	vec3 shell = COLOR.rgb*(.596+.354*diffuse+.414*sun); // 鞘翅与足上的深色底纹。
	shell += vec3(.316,.487,.499)*(.25*rim+.019*diffuse+hard*.291);
	if (kind>1.5 && kind<2.5) {
		shell += vec3(.711,.914,.882)*hard*1.59;
	} else if (kind>2.5) {
		shell *= .79+.173*UV.y;
	}
	ALBEDO = skylight(shell,sun);
}
