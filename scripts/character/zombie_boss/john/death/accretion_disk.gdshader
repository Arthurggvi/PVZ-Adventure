// 约翰胸前的吸积盘。远盘、透镜像和近盘分开绘制，装甲可以遮住远盘并从近盘前飞出。
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform bool near_side = false;
uniform float score_time = 0.0;
uniform float inclination = .27;
uniform float radiance = 0.0;
uniform float pinch = 0.0;
uniform float impact = 0.0;
uniform float memory = 0.0;

// 将带覆盖率的受光表面叠到已累计的预乘颜色。
vec4 coat(vec4 below, vec3 pigment, float coverage) {
	float a = clamp(coverage, 0.0, 1.0);
	return vec4(pigment*a + below.rgb*(1.0-a), a + below.a*(1.0-a));
}

// 有限厚度的半径截面。
float falloff(float x) {
	return exp(-x*x);
}

#include "res://scripts/character/zombie_boss/john/death/accretion_infall.gdshaderinc"

void fragment() {
	if(score_time<6.65) {
		COLOR=falling_cloud(UV,SCREEN_PIXEL_SIZE.y);
	} else {
	vec2 p = (UV*2.0-1.0)*vec2(1.16,.63); // 两轴使用相同的世界长度单位。
	float opening = max(.055,inclination*(1.0-.59*pinch)); // 受压时先压平盘面，后收起透镜像。
	if(abs(p.y)>.48 || (abs(p.x)>.46 && abs(p.y)>opening*.98+.085)) {
		discard; // 透镜弧和盘翼之外的区域不用求解热流与透镜像。
	}
	float buckling = .018*sin(p.x*7.8-score_time*2.2)*smoothstep(.20,.68,abs(p.x)); // 从热扇区传来的弯折。
	float disc_y = p.y-buckling-.026*p.x*p.x; // 偏心盘面在屏幕上的投影。
	vec2 disc = vec2(p.x,disc_y/opening); // 将斜投影还原到盘内，旋涡按真实半径推进。
	float radius = length(disc);
	float azimuth = atan(disc.y,disc.x+.00001);
	float time_flow = score_time*(3.2+2.2*pinch); // 内层角速度较高。
	float current = azimuth*2.0-time_flow/(.36+radius)+12.0*radius;
	float fold = .048*sin(current)+.026*sin(azimuth*3.0+2.1*radius+score_time*.71); // 盘外缘的大片物质团。
	float flowing = radius-fold;
	float belt = smoothstep(.175,.265,flowing)*(1.0-smoothstep(.67,.86,flowing));
	float Doppler = smoothstep(-.34,.82,-p.x+.13*cos(azimuth)); // 靠近镜头的一侧金白炽亮，另一侧呈深紫。
	float bulk = .5+.5*sin(current+.70*sin(azimuth*3.0+radius*8.0)); // 一块连续亮扇区随盘旋转。
	float stream_phase = radius*64.0+current*.88+1.10*sin(current*1.26+radius*22.0);
	float stream = falloff(sin(stream_phase)/.34); // 热物质形成有分叉和间断的细纹。
	float torn = smoothstep(.15,.77,bulk+.16*cos(radius*17.0-azimuth*4.0+time_flow));
	float border = falloff((flowing-.255)/.040); // 最内侧吸积断口。
	vec3 purple = mix(vec3(.09,.018,.18),vec3(.64,.155,1.0),.27+.55*bulk);
	vec3 molten = mix(vec3(.78,.28,.93),vec3(1.,.73,.28),Doppler);
	vec3 plasma = mix(purple,molten,Doppler*(.27+.64*torn));
	plasma += molten*stream*torn*(.37+.63*Doppler)+vec3(1.0,.85,.58)*border*.69;
	float depth_mask = near_side?smoothstep(-.030,.025,disc_y):1.0-smoothstep(-.030,.025,disc_y); // 胸甲两侧共享相同的接缝。
	float orbit = radiance*(1.0-.57*memory);
	vec4 field = vec4(0.0);
	if(!near_side) {
		// 后侧盘光绕过暗心，在其上方堆成弧。两端逐渐并入肩侧的盘翼，下面只剩一线次级像。
		vec2 bent = vec2(p.x+.023,p.y*(1.0+2.65*pinch)+.018); // 收束使弧顶向狭缝折回。
		float arc_r = length(bent*vec2(.86,1.0));
		float upper = 1.0-smoothstep(-.014,.060,bent.y); // 胸前真正的近盘覆盖下侧主像。
		float lobe = smoothstep(-.43,.27,-p.x+.13*sin(score_time*1.18)); // 弧顶一侧更热。
		float arch_noise = .008*sin(atan(bent.y,bent.x+.00001)*5.0-score_time*2.8);
		float gap = arc_r-.305-arch_noise; // 背后物质到最亮像的位置。
		float veil = falloff(gap/.068)*upper;
		float arc = falloff(gap/.019)*upper;
		float inner_arc = falloff((gap+.047)/.012)*upper*(.30+.70*lobe); // 成对透镜像之间留下明确暗缝。
		float echo = falloff((arc_r-.239)/.014)*(1.0-upper)*.52;
		field=coat(field,vec3(.34,.065,.59),veil*.75*orbit);
		field=coat(field,mix(vec3(.65,.26,1.),vec3(1.,.79,.43),lobe),arc*orbit);
		field=coat(field,vec3(1.,.88,.69),(inner_arc+echo)*orbit*.90);
	}
	field=coat(field,plasma,belt*depth_mask*(.62+.32*torn)*orbit);
	// 只有近处盘唇跨过角色；黑暗核贴在胸甲中央，不吞掉脸部或随后飞出的装甲片。
	vec2 shadow_pos=vec2(p.x+.014,(p.y+.010)*(1.0+2.8*pinch));
	float horizon=length(shadow_pos*vec2(1.0,1.08));
	float black=1.0-smoothstep(.180,.203,horizon);
	float shade_gain=near_side?.88*(1.0-smoothstep(-.045,.018,disc_y)):.95;
	field=coat(field,vec3(.008,.003,.019),black*shade_gain*radiance*(1.0-.77*memory));
	if(near_side) {
		float crescent = falloff((horizon-.202)/.008)*smoothstep(.05,.52,-p.x-p.y*1.9);
		field=coat(field,vec3(.99,.69,.30),crescent*radiance*.85);
		// 光线从远盘背后弯到镜头前方。窄小的二级像跨过胸甲，远处的大弧仍由身体遮挡。
		float bowed=length(vec2((p.x+.024)*.88,(p.y+.018)*(1.0+2.65*pinch)));
		float visor=(1.0-smoothstep(-.035,.006,p.y))*smoothstep(-.26,.30,-p.x-p.y*.61);
		float photon=falloff((bowed-.287)/.011)*visor*radiance*(1.0-.40*memory);
		field=coat(field,mix(vec3(.83,.32,.98),vec3(1.,.87,.53),Doppler),photon);
		float near_lip = abs(disc_y-.009)<.19?belt*depth_mask*border:0.0; // 炽热线从黑核前面穿过。
		field=coat(field,mix(vec3(.73,.30,1.),vec3(1.,.86,.54),Doppler),near_lip*orbit);
		float hot_sector=smoothstep(.38,.70,-p.x+.17*bulk)*belt*depth_mask*torn;
		field=coat(field,vec3(1.,.77,.39),hot_sector*stream*orbit*.87);
	}
	// 横向失衡只从左侧撕出，短促的金色锋头与黑紫下切面相邻；余像较长，碎甲飞行区域保持通透。
	float leftward=-p.x;
	float reach=smoothstep(.05,.20,leftward)*(1.0-smoothstep(.90,1.12,leftward));
	float offset=p.y+.025+leftward*.053-.023*sin(leftward*9.1);
	float wedge=max(.005,.064*(1.0-leftward*.82));
	float shock=falloff(offset/wedge)*reach;
	if(!near_side) {
		field=coat(field,vec3(.025,.005,.070),shock*impact);
		field=coat(field,vec3(1.,.88,.57),falloff((offset+wedge*.36)/(.012+wedge*.14))*reach*impact);
		float ghost=falloff((flowing-.60)/.038)*depth_mask*(.23+.77*Doppler)*memory;
		field=coat(field,mix(vec3(.46,.15,.76),vec3(.99,.69,.42),Doppler),ghost*radiance*.75);
	}
	COLOR=field;
	}
}
