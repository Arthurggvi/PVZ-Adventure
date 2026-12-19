// 滑桥保留真实攻防和角色的连续动画。与轨面作深度比较，原画透明边缘不遮住相邻的身体。
shader_type spatial;
render_mode unshaded, blend_mix, depth_prepass_alpha, cull_back, fog_disabled, shadows_disabled;
uniform sampler2D portraits : filter_linear, repeat_disable;
uniform vec2 division=vec2(7.,7.); // 托盘按七列七行分格，行进单元占整行。
varying vec2 offset;

void vertex() {
	offset = floor(INSTANCE_CUSTOM.xy*division);
}

void fragment() {
	vec2 inset = .75*division/vec2(textureSize(portraits,0));
	vec4 ink = texture(portraits,(offset+clamp(UV,inset,1.-inset))/division);
	if (ink.a<.041) { discard; }
	ALBEDO = min(vec3(1.),ink.rgb/max(.01,ink.a));
	ALPHA = ink.a;
}
