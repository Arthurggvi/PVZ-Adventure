// 前后错开的烟柱参与场景深度测绘和积水倒影。烟底生火，烟头受风变形。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float clock;
uniform float raid;
uniform float settle;
uniform vec4 flare;
uniform vec4 flash_a;
uniform vec4 flash_b;
uniform float gleam;
uniform int impacts;
uniform vec4 gusts[6];
uniform float seconds[6];
varying vec3 wp;
varying vec4 data;
varying vec3 center;

void vertex(){
	data=INSTANCE_CUSTOM;
	center=MODEL_MATRIX[3].xyz;
	VERTEX.x+=pow(max(.0,1.-UV.y),1.7)*(.25+data.x*.26);
	VERTEX.y+=.46;
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	float t=clock*(.09+.071*data.x);
	bool low=data.z>.5;
	vec2 p=vec2(UV.x,1.-UV.y);
	vec2 u=p+vec2(data.x*.91,-t);
	float cut=.0;
	float rim=.0;
	for(int i=0;i<impacts;i++){
		vec3 d=(wp-gusts[i].xyz)/gusts[i].w;
		float age=seconds[i];
		float wind=1.-exp(-age*10.67);
		d.x+=.81*wind+.37*age;
		d.y+=d.x*.196;
		float rip=texture(grain,wp.xy*.157+wp.z*.086+vec2(.34*age,-.12*age)).r;
		float r=length(d*vec3(1.,1.27,1.))+.71*(rip-.53);
		float strength=1.-smoothstep(.48,2.92,age);
		float gap=(1.-smoothstep(.47,2.16,r/max(.082,wind)))*strength;
		u-=vec2(-.06-.094*rip,.13*d.y+.033)*gap;
		rim+=gap*(1.-gap)*(.37+.74*rip);
		cut=max(cut,gap);
	}
	float a=texture(grain,u*vec2(.44,.36)).r;
	float b=texture(grain,u*vec2(.8,.77)+a*.136-vec2(t*.17,t*.21)).r;
	float c=texture(grain,u*vec2(1.62,1.3)+vec2(b*.14,t*.24)).r;
	float d=texture(grain,u*3.19+vec2(-t*.12,b*.29)).r;
	float turbulence=dot(vec4(a,b,c,d)-.5,vec4(.46,.32,.19,.09));
	float edge=1.-smoothstep(.0,.51,abs(p.x-.5+turbulence*.21));
	float haze=smoothstep(.01,.172,p.y)*(1.-smoothstep(.48,1.,p.y));
	float density=clamp((.631+1.93*turbulence)*edge*1.55*haze,.0,.98);
	float boost=flash_a.w/(1.+.009*dot(flash_a.xyz-center,flash_a.xyz-center));
	float warm=.12+.58*raid+.111*sin(clock*4.07+data.y)+min(1.41,boost)*.27;
	float high=clamp(.35+turbulence*2.,.0,1.);
	float ash=.35+.46*high+.21*b;
	vec3 dark=mix(vec3(.21,.247,.257),vec3(.04,.046,.058),high);
	vec3 steam=dark+vec3(.48,.52,.498)*flare.w*ash;
	float coal=max(0.,1.-p.y*2.53);
	steam+=vec3(1.,.186,.046)*(coal*coal*warm+.069*raid)*(.68+.62*b);
	float foot=edge*(1.-smoothstep(.0,.286,p.y));
	steam+=vec3(1.,.19,.046)*warm*foot*2.25;
	if(low){
		float outside=1.-smoothstep(.04,.48,abs(p.y-.36+.21*turbulence));
		float cloud=clamp(.331+turbulence*1.42,.0,1.)*edge*outside;
		ALBEDO=mix(vec3(.224,.295,.319),vec3(.56,.65,.67),flare.w)+vec3(.93,.187,.049)*(warm*.31+gleam*.172);
		ALPHA=clamp(cloud*(1.-cut)+rim*edge*(.12+.4*c),.0,.94)*smoothstep(.0,.17,p.y)*data.w;
		ALBEDO+=vec3(.361,.278,.183)*rim;
	}else{
		// 破窗和屋顶火焰随烟柱上升。高处气流把连续的亮芯撕成细焰和余烬。
		float h=.126+.172*raid+.061*data.x+.037*sin(clock*5.52+data.y);
		float y=p.y/h;
		float x=p.x-.5-.29*p.y+.19*turbulence;
		vec2 fire_uv=vec2(x*1.46+data.y*2.,y*.5-t*1.94);
		float fuel=texture(grain,fire_uv+vec2(.19*b,.163*a)).r;
		float wisps=texture(grain,fire_uv*vec2(3.79,2.53)+vec2(fuel*.379,t*.71)).r;
		float heat=.65*fuel+.35*wisps+.37*turbulence+.31*(1.-y)-abs(x)*1.56;
		float skirt=smoothstep(.0,.082,y)*(1.-smoothstep(.53,1.36,y))*(1.-smoothstep(.19,.387,abs(x)));
		float burst=smoothstep(.26,.445,heat)*skirt*(1.-.78*cut);
		vec3 fire=mix(vec3(.969,.053,.006),vec3(2.21,.558,.072),smoothstep(.24,.568,heat));
		fire+=vec3(.491,.616,.417)*smoothstep(.54,.857,heat);
		ALBEDO=mix(steam,fire,burst);
		ALPHA=clamp((density*(1.-.84*cut)+burst+foot*warm*.74)*data.w,.0,.985);
	}
}
