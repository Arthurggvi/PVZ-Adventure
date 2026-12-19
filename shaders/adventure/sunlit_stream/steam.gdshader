// 水汽薄片拥有独立起点、扩散半径和旋向。离开水面后迅速降温，峰值密度低于实物。
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://shaders/adventure/sunlit_stream/current.gdshaderinc"

varying vec4 cloud; // 归一化年龄、卷吸相位、浓度与温度。
varying float sky; // 汽团中心透过枝条的光强。

void vertex() {
	cloud = INSTANCE_CUSTOM;
	vec3 center = MODEL_MATRIX[3].xyz; // 对应实际沸腾点的空间位置。
	sky = clearing(center);
	float width = length(MODEL_MATRIX[0].xyz); // 水汽逐渐弥散。
	vec3 side = INV_VIEW_MATRIX[0].xyz; // 跟随镜头的横向。
	vec3 up = normalize(mix(INV_VIEW_MATRIX[1].xyz,vec3(.0,1.,.0),.57)); // 烟柱贴近竖直。
	float tilt = sin(cloud.y+cloud.x*3.)*.26; // 斜向卷吸。
	vec3 world = center+width*((VERTEX.x+tilt*VERTEX.y)*side+VERTEX.y*1.27*up); // 沿上升方向稍拉长。
	POSITION = PROJECTION_MATRIX*VIEW_MATRIX*vec4(world,1.);
}

void fragment() {
	vec2 local = UV*2.-1.; // 横向展开的汽团。
	vec2 phase = vec2(.16,.271)*cloud.y+vec2(.0,cloud.x*.131); // 每个汽团使用不同的底噪段。
	vec2 curl = texture(breeze,phase+local*.053).rg-.5; // 蒸腾扭曲。
	vec2 q = local+curl*.49; // 软边的轮廓。
	vec2 strand = texture(breeze,local*vec2(.076,.049)+curl*.043+phase.yx).rg-.5; // 更细的分叉。
	float shape = max(.0,1.-dot(q,q)); // 防止矩形边缘透出。
	float mass = shape*shape*smoothstep(.0,.59,.38+strand.x+.63*curl.y); // 中心较浓。
	vec3 mist = mix(vec3(.67,.862,.978),vec3(1.,.995,.896),clamp(sky,.0,1.)); // 余汽逐渐被林荫染色。
	ALBEDO = mix(mist,vec3(1.,.71,.31),cloud.w*(1.-smoothstep(.0,.41,cloud.x)));
	ALPHA = mass*cloud.z*(1.-smoothstep(.73,1.,length(local)));
}
