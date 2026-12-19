// 木纹与经纬布纹固定于柜体局部表面，物料与照明沿用房间的真实三维深度。
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 木槽本色或衬绒靛色。
uniform vec4 dye : source_color = vec4(0.2,0.16,0.12,1);
// 木条与衬绒采用不同的纤维方向。
uniform bool fabric = false;
// 当前槽面的半宽、半高，用于凹槽暗角。
uniform vec2 extent = vec2(1);
// 顶点在自身材料上的固定坐标。
varying vec2 position_on_face;

// 从局部顶点取得铺排坐标。
void vertex() {
	position_on_face = VERTEX.xy;
}

// 从微格坐标产生静止的斑纹颗粒。
float dust(vec2 cell) {
	return fract(sin(dot(cell,vec2(41.7,127.1)))*952.317);
}

// 比较边缘距离和纤维密度，不使用驱动亮度扫动的时间。
void fragment() {
	vec2 p = position_on_face;
	vec2 edge = max(extent - abs(p), vec2(0.0));
	float rim = smoothstep(0.0,0.095,min(edge.x, edge.y));
	float fleck = dust(floor(p * 115.0));
	float shade;
	if (fabric){
		float warp = sin((p.x+p.y*.15)*244.0)*sin((p.y-p.x*.09)*192.0);
		shade = mix(0.48,1.05,rim) * (0.91+0.095*warp+0.12*fleck);
	} else {
		float knot = p.y * 80.0 + 3.2*sin(p.x*1.9+0.6*sin(p.y*10.0)) + sin(p.y*32.0+p.x*1.2);
		shade = (0.84 + .15*sin(knot) + .056*sin(knot*2.82) + .071*fleck)*mix(.76,1.08,rim);
	}
	ALBEDO = dye.rgb * shade;
	ROUGHNESS = fabric ? .92 : .66;
	SPECULAR = fabric ? .17 : .34;
}
