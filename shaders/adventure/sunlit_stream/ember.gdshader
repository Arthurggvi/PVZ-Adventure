// 热羽流由左右摇摆的曲面承载。小尺度扰动向上平流，冷却后火尖先离开根部，再碎成几粒余烬。
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/adventure/sunlit_stream/current.gdshaderinc"

varying vec4 plume; // 来流横截面、归一高度、相位和剩余温度。
varying vec2 path; // 边缘卷吸和上升距离。
varying float spark; // 高于火浪的余烬使用同一个批次。

void vertex() {
	float age = INSTANCE_CUSTOM.x; // 同一战斗时钟下的着火秒数，已扣除原生传播延时。
	float width = INSTANCE_CUSTOM.y; // 当前透视下的真实格宽。
	float seed = INSTANCE_CUSTOM.z*12.037 + UV2.x*17.311; // 本格本枝的初相。
	float front = UV2.y; // 前排矮火以及零散火星。
	vec3 origin = MODEL_MATRIX[3].xyz; // 对应地块随水流移动。
	vec2 push; // 使用与水面相同的波峰。
	vec3 wave = river(origin.xz,push);
	float level = wave.z + ripples(origin.xz).z*.057; // 沸水的水位。
	float drift = fract(sin(seed+.391)*13.64); // 沿程拉伸和形变速度。
	float bend = fract(sin(seed+5.373)*23.61)-.5; // 随火舌变化的偏向。
	float u = UV.x; // 左右有符号截面。
	float t = UV.y; // 到火尖的距离参数。
	float t0 = age-.056*drift; // 相邻尖端在略有不同的时刻点燃。
	float release = smoothstep(.884,1.641,t0+.177*drift); // 与原生退火相对齐。
	float lift = smoothstep(-.043,.128,t0); // 从水线向上冲起。
	float phase = seed+t*5.35-age*(9.6+drift*6.1); // 跟着热气抬升的弯曲。
	float curl = sin(phase)+.44*sin(1.84*phase+seed*1.7); // 半个波长的细分旋涡。
	float heat = lift*(1.-release); // 火焰剩余光强。
	float height = (.489+.544*drift+.121*curl+.123*sin(origin.x*11.6-age*6.25))*(1.-.44*front); // 两层有不同的空间厚度。
	height *= lift*(1.-.571*release)*(1.+.41*exp(-68.*(age-.156)*(age-.156)));
	float radius = (.271+.073*front+.167*bend)*width; // 局部最宽半径。
	float spine = (t*.54+t*t*.46)*(.091+.159*curl+.247*bend+.097*weather.w); // 抬升时被侧风剪切。
	float x = (VERTEX.x-.01*u)*width+.081*bend; // 分叉错开，没有横向平移的整齐边缘。
	vec3 p = vec3(x,level,VERTEX.z); // 当地水线上的根部。
	p.y += t*height-.051+.58*release*release;
	p.x += spine+u*radius*(1.-.416*t)*(1.-.51*release)+.113*release;
	p.z += (.081*(1.-u*u)+.057*u*sin(seed+phase*.47))*(1.-t)+t*.111*cos(phase);
	p.y += dot(wave.xy,p.xz);
	spark = step(1.5,front);
	if (spark>.5) {
		float flight = fract(.86*drift+age*(1.21+.53*drift)); // 各自独立的卷升时间。
		float wobble = seed+flight*4.7; // 余烬随空气涡旋漂移。
		float tip = (t-.5)*(.043+.082*drift); // 极小的拖尾。
		p.y = level+.204+(1.67+.72*bend)*flight+tip;
		p.x = bend*width+(.35+.124*sin(wobble))*flight+.38*tip+u*(.011+.014*drift);
		p.z = bend*.16+.14*flight*cos(wobble);
		heat = smoothstep(.0,.18,age)*(1.-smoothstep(1.11,1.64,age))*smoothstep(.03,.24,flight)*(1.-smoothstep(.46,1.,flight));
	}
	VERTEX = p;
	plume = vec4(u,t,seed*.052,heat);
	path = vec2(curl,t*.95-age*(1.26+.55*drift));
}

void fragment() {
	float u = plume.x; // 截面的两侧。
	float h = plume.y; // 归一化高度。
	float power = plume.w; // 与原生火焰相同的释放过程。
	if (spark>.5) {
		ALBEDO = vec3(1.6,.788+.42*h,.168+.58*h);
		ALPHA = power*(1.-u*u)*smoothstep(.0,.57,h)*(1.-smoothstep(.72,1.,h));
	} else {
		vec2 p = vec2(u*.058+plume.z,path.y*.104); // 采样随热柱上升的坡度谱。
		vec2 d = texture(breeze,p).rg-.5; // 第一次横向弯折。
		vec2 l = texture(breeze,p*vec2(2.08,2.37)+d*.024).rg-.5; // 回卷的细舌。
		float crosswind = 1.18*d.x+.537*l.y+.133*path.x; // 顶端更易折出细线。
		float taper = abs(u+crosswind*(.09+.89*h)); // 到局部火脊的距离。
		float density = 1.-.84*taper-h*.56-h*h*.536; // 自根部向上冷却。
		density += (.764*d.y+.446*l.x+.173*path.x)*(.317+h);
		density -= .316*(1.-power);
		float foot = smoothstep(.031,.324,h+.456*d.x+.081*path.x); // 水线附近分散的火星和气泡会露出波谷。
		float edge = (.245+.755*foot)*(1.-smoothstep(.64,1.,abs(u)))*(1.-smoothstep(.84,1.,h)); // 曲面边界之前自然散去。
		vec3 coal = mix(vec3(1.,.152,.028),vec3(1.42,.439,.047),smoothstep(-.061,.21,density)); // 淡红外焰与橙黄中层。
		vec3 core = mix(coal,vec3(1.49,.93,.243),smoothstep(.115,.502,density)); // 受热最强的部分向金白色过渡。
		ALBEDO = mix(core,vec3(1.69,1.32,.939),smoothstep(.499,.905,density));
		ALPHA = edge*power*(.172*smoothstep(-.39,.02,density)+.573*smoothstep(-.096,.087,density));
	}
}
