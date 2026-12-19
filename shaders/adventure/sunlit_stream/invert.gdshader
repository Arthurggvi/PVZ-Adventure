// 角色倒影的源像保留透明度与预乘色，按每一个脚点的高度翻转。
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
uniform sampler2D figures : filter_linear, repeat_disable; // 仅原生角色。
varying vec4 area; // 水线的屏幕坐标与对应身体取样范围。

void vertex() {
	area = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 local = vec2(UV.x-.5,UV.y-1.); // 静止水线下的一段。
	vec2 uv = area.xy+local*area.zw; // 同一姿态的上半部分。
	vec4 sprite = texture(figures,uv); // 透明位置不遮掉树梢。
	float edge = 1.-smoothstep(.28,.5,abs(local.x)); // 不带入相邻地块。
	float fade = (1.-smoothstep(.36,.97,-local.y))*step(.0,uv.x)*step(uv.x,1.); // 远端渐隐。
	COLOR = sprite*(edge*fade);
}
