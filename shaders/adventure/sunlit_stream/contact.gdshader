// 漂浮物的接触线与投影分离。R 暗边，G 斜向水下影，B 受光侧半月水线。
shader_type canvas_item;
render_mode unshaded, blend_add;
varying vec4 shape; // XY 为椭圆方向余弦，Z 是阴影浓度，W 控制水线。
void vertex() {
	shape = INSTANCE_CUSTOM;
}
void fragment() {
	vec2 p = (UV*2.-1.)*2.; // 以物体半径计。
	float r = length(p); // 当前水线到叶心距离。
	if(shape.w>1.5) {
		vec2 uv = vec2(p.x,-p.y); // QuadMesh 的纹理竖向和水面 Z 轴方向相反。
		vec2 axis = vec2(uv.x*shape.x-uv.y*shape.y,uv.x*shape.y+uv.y*shape.x); // 转回叶片生长的局部轴。
		axis.y /= .93;
		float angle = atan(axis.y,axis.x+.0001); // 切口在局部正 X 轴。
		float lobe = .026*sin(11.*angle+1.)+.015*cos(5.*angle)+.009*sin(19.*angle); // 与实际建模共用的叶缘起伏。
		r = length(axis)*.36/(.365+lobe+.025*cos(angle));
		float split = smoothstep(.015,.168,abs(angle)); // 真实缺口的半影较浅。
		float lip = 1.-smoothstep(.016,.09,abs(r-1.021)); // 贴水外沿的一条弯月面。
		float shine = .21+.42*max(.0,dot(p,vec2(.67,-.74))); // 靠近太阳的一侧更亮。
		float soft = 1.-smoothstep(.31,1.54,length(p-vec2(.19,.26))); // 下方水体中的半影。
		COLOR = vec4(vec3((1.-smoothstep(.716,1.14,r))*mix(.42,1.,split),soft,lip*shine*split)*shape.z,1.);
	} else {
	float contact = 1.-smoothstep(.7,1.23,r); // 浮叶紧贴水面时的遮光圈。
	float shade = 1.-smoothstep(.31,1.57,length(p-vec2(.26,.32))); // 背向太阳侧偏移的软影。
	float edge = clamp(1.-abs(r-1.015)*14.,0.,1.)*max(.0,dot(p,shape.xy)); // 靠近太阳的半圈。
	COLOR=vec4(vec3(contact,shade,edge*shape.w)*shape.z,1.);
	}
}
