// 兼容渲染器的局部接触阴影。深度差按米计算，反向成对采样抵消斜坡，深井边界不产生黑圈。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D depth_source : hint_depth_texture, repeat_disable, filter_nearest;
uniform bool carriage;

void vertex() {
	POSITION = vec4(VERTEX.xy,1.,1.);
}

float eye_distance(vec2 point, vec2 constants) {
	float z = textureLod(depth_source,point,0.).x;
	float clip = mix(CLIP_SPACE_FAR,1.,z);
	return 1./max(constants.x*clip+constants.y,.0001);
}

float horizon(vec2 point, vec2 ab, float base, float width, float depth) {
	float h = base - eye_distance(point,ab);
	float reach = 1. - smoothstep(depth*.31,depth,abs(h));
	return h*inversesqrt(h*h+width*width)*reach;
}

void fragment() {
	vec2 ab = vec2(INV_PROJECTION_MATRIX[2][3],INV_PROJECTION_MATRIX[3][3]);
	vec2 uv = SCREEN_UV;
	float eye = eye_distance(uv,ab);
	if (eye>=300.) { discard; }
	vec2 pixel = .5*vec2(PROJECTION_MATRIX[0][0],PROJECTION_MATRIX[1][1])/eye;
	float spacing = carriage ? .039 : .126;
	float extent = carriage ? 1.836 : 7.78;
	// 沿黄金角旋转固定图样，双侧深差相消后保留内凹面。
	vec2 dir = vec2(.9347,.3554);
	float occlusion = 0.;
	for (int i=0;i<8;i++) {
		float dist = spacing*(1.+.487*float(i*i));
		vec2 step_uv = pixel*dir*dist;
		float a = horizon(uv+step_uv,ab,eye,dist,extent);
		float b = horizon(uv-step_uv,ab,eye,dist,extent);
		occlusion += clamp(a+b-.068,0.,1.157);
		dir = mat2(vec2(-.737369,.67549),vec2(-.67549,-.737369))*dir;
	}
	ALBEDO = vec3(.011,.009,.031);
	ALPHA = min(.618,occlusion*(carriage?.106:.087));
}
