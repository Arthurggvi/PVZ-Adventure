// 头部稳定，躯干行波传至尾鳍，胸鳍按游速扇动；表面屏幕折射会再次偏移这些顶点。
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/adventure/sunlit_stream/current.gdshaderinc"
varying vec3 p; // 水下散射距离。
varying float part; // 躯干、鳍、眼睛和侧线各有独立底色。
varying float sun; // 碎光。
varying float flash; // 鳞片随摆尾的朝向。
varying float variety; // 银色与赤金色个体。
void vertex() {
	part=UV2.x;
	float body=UV2.y; // 从鱼吻到尾缘的比例。
	float wave=INSTANCE_CUSTOM.x; // 尾频连续相位。
	float bend=INSTANCE_CUSTOM.y; // 加速或受惊时的幅度。
	variety=INSTANCE_CUSTOM.z;
	float phase=wave-5.7*body; // 头到尾逐段错开的脊线相位。
	float swing=sin(phase)*bend*(.006+.086*body*body); // 头部与尾梢的横移幅度。
	VERTEX.z+=swing;
	VERTEX.x-=bend*bend*.021*body*body*cos(phase)*cos(phase);
	if (part>.5 && part<1.5) {
		VERTEX.z += sin(phase-.33)*.009*UV.y;
	} else if (part>3.5) {
		float flap = .75*sin(phase)+.25*sin(2.*phase+.74); // 一次展鳍和一次回收共用完整摆尾周期。
		VERTEX.y += .027*flap*UV.y;
		VERTEX.z += .009*sign(VERTEX.z)*cos(phase)*UV.y;
		VERTEX.x += .009*sin(phase+.777)*UV.y;
	}
	p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	sun=clearing(p);
	flash=cos(phase)*.23;
}
void fragment() {
	vec3 n=normalize(NORMAL); // 鳞片的局部明暗。
	float spec=pow(abs(dot(n,normalize(vec3(-.2+flash,.46,.85)))),43.); // 转身时背鳞一闪。
	float focus=focus_sun(p.xz+vec2(.21,-.33)*p.y,-p.y); // 波动聚散的光斑。
	vec3 color=COLOR.rgb; // 鳍条和眼球的固有色。
	if(part<.5) {
		float h=sin(UV.y*TAU); // 背部为正。
		float flank=1.-smoothstep(.0,.39,abs(h-.146)); // 体侧。
		float cheek=1.-smoothstep(.19,.36,UV.x); // 鳃盖之前保留银色。
		float gill=1.-smoothstep(.009,.024,abs(UV.x-.29+.062*h*h)); // 鳃盖弧线。
		float scales=.95+.079*sin(UV.x*114.+sin(UV.y*61.)*1.6)*cos(UV.y*59.); // 细鳞。
		vec3 silver=mix(vec3(.84,.798,.597),vec3(.114,.203,.241),smoothstep(-.52,.97,h)); // 青背。
		vec3 gold=mix(vec3(1.,.721,.268),vec3(.766,.23,.047),smoothstep(-.52,.97,h)); // 赤金背鳞。
		color=mix(silver,gold,variety*(1.-.37*cheek));
		color*=mix(scales,1.,cheek)*(1.-gill*.39);
		float lip = (1.-smoothstep(.024,.083,UV.x))*(1.-smoothstep(.0,.131,abs(h+.26+2.7*UV.x))); // 鱼吻的短弧。
		color *= 1.-lip*.79;
		float edge = 1.-smoothstep(.011,.036,abs(UV.x-.305+.062*h*h)); // 鳃盖外轮廓反射的银线。
		color += vec3(.23,.191,.153)*edge*(1.-smoothstep(.47,.76,abs(h)));
		color*=1.-flank*.43*smoothstep(.29,.47,UV.x);
		float band=(1.-smoothstep(.02,.153,abs(h-.364)))*smoothstep(.13,.3,UV.x); // 金色侧线。
		color+=vec3(.37,.28,.096)*band;
		color+=spec*vec3(.49,.51,.47)*(.54+.46*flank);
		color*=.74+.22*sun+.18*min(1.82,focus)*sun;
	} else if(part>2.5 || part<1.5) {
		float spoke = part>3.5 ? UV.x : UV.y; // 胸腹鳍的鳍条从根部向扇缘放射，尾鳍按上下叶展开。
		float fan=pow(abs(cos(spoke*23.)),7.); // 半透明鳍条。
		color=mix(vec3(.294,.44,.39),color,.53+.29*variety)*(.61+.43*sun);
		color+=fan*vec3(.16,.132,.089);
		if (part>3.5) {
			color=mix(color,vec3(.083,.296,.295),.47*smoothstep(.17,.99,UV.y));
		}
	}
	float close = 1.-smoothstep(-.111,.2,CAMERA_POSITION_WORLD.y); // 潜下去后，鱼身到镜头的水程更短。
	float scatter = clamp(-p.y*.75,.129,.79)*(1.-.42*close); // 水体对鱼鳞颜色的消光比例。
	color *= 1.+close*(.117+.138*min(focus,2.27)); // 镜头经过时让亮鳞短暂闪现。
	ALBEDO=skylight(mix(color,vec3(.014,.211,.213),scatter),sun);
}
