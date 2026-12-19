// 贴住波峰的小气泡。侧面映着天空，底部留一道焦散，破开时只在接触圈留下回波。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;
#include "res://shaders/adventure/sunlit_stream/current.gdshaderinc"

uniform sampler2D grove : source_color, filter_linear, repeat_disable; // 此刻头顶枝叶的倒影。
varying float rim; // 顶部为一，过了水线即透明。
varying float sun; // 透过叶隙的日光。
varying float wet; // 气泡缩回水中时失去反光。

void vertex() {
	vec2 p = MODEL_MATRIX[3].xz; // 当前气泡与溪面接触的中心。
	vec2 push; // 与顶点波相同的水平推移。
	vec3 wave = river(p,push); // 此处几何波的坡度和高度。
	float t = INSTANCE_CUSTOM.x; // 单个气泡的归一时间。
	float squash = .88 + .1*cos(t*14.+INSTANCE_CUSTOM.y)*exp(-t*3.9); // 排水后迅速稳定。
	float size = INSTANCE_CUSTOM.z; // 实际半径，单位米。
	float level = wave.z + ripples(p).z*.054; // 跟随附近单位掀起的浪。
	float lift = .89*smoothstep(.0,.23,t)-.78; // 泡顶先露出，底边始终留在水下。
	rim = VERTEX.y*squash+lift;
	VERTEX.xz *= size;
	VERTEX.y = level + dot(wave.xy,VERTEX.xz) + rim*size;
	sun = clearing(vec3(p.x,level,p.y));
	wet = smoothstep(.0,.084,t)*(1.-smoothstep(.95,1.,t));
}

void fragment() {
	vec3 n=normalize(NORMAL); // 相对于相机的薄膜朝向。
	float view=dot(n,VIEW); // 朝背面透视只见一层界面。
	float edge=pow(1.-clamp(view,0.,1.),2.1); // 掠射时反射增强。
	vec3 crown=texture(grove,vec2(.5)+n.xy*vec2(.42,-.45)).rgb; // 反射的树梢。
	float star=pow(max(.0,dot(n,normalize(vec3(-.48,.5,.74)))),46.); // 朝阳一角的白点。
	float base=exp(-125.*(rim-.13)*(rim-.13)); // 水线处集中的弧光。
	vec3 film=mix(vec3(.031,.166,.167),crown*.73+vec3(.35,.47,.55),edge); // 从透出的水色过渡到天光。
	ALBEDO = skylight(film + vec3(.94,1.,.96)*(star*2.3+base*.58)*(.59+.85*sun)*luminance,sun);
	ALPHA = wet*step(0.,view)*smoothstep(-.035,.12,rim)*min(.95,.22+edge*.96+star+base*.62);
}
