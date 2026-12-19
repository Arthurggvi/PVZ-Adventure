// 受撞击的环状水膜。外缘扩张、薄膜升起、边缘长出液指再破开，回落之后只保留水面的行波。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;
#include "res://shaders/adventure/sunlit_stream/current.gdshaderinc"

uniform sampler2D grove : source_color, filter_linear, repeat_disable; // 与整片溪面的环境一致。
varying vec3 sheet; // 用于从实际弯曲的水膜取切线。
varying float stage; // 一次弹起和回落的归一时刻。
varying float rib; // 水膜上缘的不稳定扰动。
varying vec3 drop; // 收紧在水膜边缘的水珠球面法线。
varying float separation; // 液指断裂后留下的珠滴有单独的消散时间。
varying float sun; // 当前林隙光强。

void vertex() {
	stage = INSTANCE_CUSTOM.x;
	float push = INSTANCE_CUSTOM.y; // 压入水里的强度。
	float origin = INSTANCE_CUSTOM.z; // 初始接触半径。
	float seed = INSTANCE_CUSTOM.w; // 此次起水独立的方位角相位。
	bool bead = UV2.x>1.5; // 水指末端的球面和水膜共用同一段位移。
	bool center = (UV2.x>.5 && UV2.x<1.5) || UV2.x>14.5; // 中央反冲水柱。
	float angle = bead ? (UV2.x-2.)*TAU/13. : UV.x*TAU; // 均匀截线，十三处极大值与珠心重合。
	float v = bead ? 1. : UV.y; // 根部到水唇。
	float a = angle+seed+.084*sin(4.*angle+seed)+.032*cos(7.*angle+2.*seed)+.048*sin(2.*angle+stage*4.5); // 拉伸弧长，避免规则锯齿。
	if (center) {a=UV.x*TAU;}
	float finger = .53+.295*cos(6.*a+seed+2.8*stage)+.174*cos(3.*a-seed+stage); // 不同喷射高度。
	rib = pow(max(.0,.5+.5*cos(13.*angle)),1.62+.76*v)*finger;
	float spread = sqrt(stage+.016)-.126; // 刚接触时扩张较快。
	float envelope = 4.*stage*(1.-stage); // 抛物轨迹。
	float r = origin+sqrt(push)*(.013+.242*spread+.039*v*v+.035*pow(v,4.)*(.25+rib)); // 脚下吃水线和外翻的水沿。
	r += .025*push*envelope*(sin(4.*a+seed-.53)+.7*cos(7.*a+stage)+rib*v*v);
	float height = push*.112*envelope*(.62+.21*sin(3.*a+seed-stage*3.)+.126*cos(8.*a+2.*seed+stage)+.086*cos(15.*a+seed)); // 非对称的冲量。
	float stretch = smoothstep(.035,.32,stage)*envelope; // 水膜开始组织成液指。
	float split = smoothstep(.39+.12*finger,.83,stage); // 细处先断，珠心沿原抛射方向继续前进。
	float fingers = pow(v,2.79)*rib*stretch*push*.108*(1.-.39*split); // 中段拉高上缘。
	float cap = .017*sqrt(push)*smoothstep(.19,.65,finger)*stretch*(.56+.67*finger); // 液指端部积水。
	float flight = split*push*(.045+.098*finger)*(1.-smoothstep(.56,1.,stage)); // 珠滴扯断后抬高一小段。
	separation = smoothstep(.06,.23,stage)*(1.-smoothstep(.77,.99,stage))*smoothstep(.14,.6,finger);
	if (center) {
		// 液膜破开时，中心水柱回弹，再向四周收回。
		float rebound = max(.0,sin((stage-.33)*4.69)); // 第二次冲量低于第一次。
		r = ((.097+.031*push)*(1.-v)+.009)*(bead?.0:1.);
		cap = .024*rebound*sqrt(push);
		separation = rebound;
		flight = .078*smoothstep(.79,.95,stage)*(1.-smoothstep(.92,1.,stage));
		height = rebound*sqrt(push)*.151*v*v;
		fingers = 0.;
		rib = .0;
	}
	drop = bead ? VERTEX : vec3(.0);
	vec2 outwards = vec2(cos(a),sin(a)); // 张力拉着水珠朝外倾斜。
	VERTEX.xz = outwards*r;
	vec3 p = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz; // 当前水冠的根部。
	vec2 displacement; // 根部跟随底波。
	vec3 wave = river(p.xz,displacement); // 同一时钟的几何高度。
	VERTEX.y = wave.z-.018+height*v+fingers;
	if (bead) {
		VERTEX += cap*vec3(drop.x,drop.y*(1.17+.43*envelope),drop.z);
		VERTEX.y += flight;
		VERTEX.xz += outwards*flight*(center?.0:.57);
	}
	sheet = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	sun = clearing(sheet);
}

void fragment() {
	vec3 axis = normalize(cross(dFdx(sheet),dFdy(sheet))); // 实际弯曲的片面法线。
	vec3 eye = normalize(CAMERA_POSITION_WORLD-sheet); // 视点方向。
	if (UV2.x>1.5) {
		vec3 facet = normalize(drop); // 卷成珠状以后的光学法线。
		float front = max(.0,dot(eye,facet)); // 视角决定珠的透明度。
		float edge = pow(max(.0,1.-front),1.94); // 掠射时变亮。
		vec2 n = (mat3(VIEW_MATRIX)*facet).xy; // 当前相机中的球面朝向。
		vec3 glint = texture(grove,.5+n*vec2(.45,-.42)).rgb; // 端珠上映出的林冠。
		float star = pow(max(.0,dot(facet,normalize(eye+vec3(-.43,.83,-.46)))),54.); // 朝向林隙的白点。
		ALBEDO=skylight(mix(glint*vec3(.48,.66,.64)+vec3(.031,.19,.167),vec3(.81,1.,.94),edge)+vec3(1.3,1.34,1.32)*star,sun);
		ALPHA=separation*smoothstep(.0,.16,front)*(.84+.15*edge);
	} else {
		vec3 ray = reflect(-eye,axis); // 在溪边的树林里找反光。
		vec3 sky = texture(grove,vec2(.51,.49)+ray.xy*vec2(.41,-.448)).rgb; // 合法范围内的倒影。
		float cosine = abs(dot(axis,eye)); // 菲涅耳近似的入射角。
		float rim = smoothstep(.76,1.,UV.y); // 水膜卷边产生的亮线。
		float edge = pow(max(.0,1.-cosine),2.36); // 侧向部分较亮。
		float spec = pow(clamp(dot(ray,normalize(vec3(-.34,.88,-.54))),.0,1.),16.); // 瞬间直射的碎亮线。
		float tear = (1.-smoothstep(.55,.994,stage+(.103-rib*.71)*pow(clamp(UV.y,.0,1.),1.4)+.102*cos(UV.x*TAU*9.+stage*2.))); // 液指间的薄处先散掉。
		vec3 tint = mix(vec3(.113,.529,.557),sky,.61); // 薄水幕透出局部青色。
		tint += vec3(.56,.82,.77)*(.099+.72*edge+.55*rim+.84*spec+.286*rib)*(.54+sun*.64);
		ALBEDO = skylight(tint,sun);
		ALPHA = min(.94,.29+.52*rim+.51*edge+.35*spec)*smoothstep(.0,.212,UV.y)*tear*smoothstep(.0,.1,stage);
	}
}
