// 沿跗节铺开的弯月面。狭长下凹的梯度参与反射、折射和高光，不绘制独立的水印。
shader_type canvas_item;
render_mode unshaded, blend_add;
varying vec4 axis; // 跗节方向、下压能量与长短轴之比。

void vertex() {
	axis = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 p = vec2(2.*UV.x-1.,1.-2.*UV.y); // 四边形短轴朝向局部正 Y。
	float r2 = dot(p,p); // 径向衰减。
	vec2 dir = axis.xy; // 长边的水平方向。
	vec2 slope = (dir*axis.w*p.x+vec2(-dir.y,dir.x)*p.y)*axis.z*exp(-4.1*r2)*(1.-smoothstep(.64,1.,r2));
	float base = max(abs(slope.x),abs(slope.y)); // 沿用水波的三通道非负编码。
	COLOR = vec4(slope+base,base,1.);
}
