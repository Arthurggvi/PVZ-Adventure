// 体积光锥。几何边界随六枚镜组俯仰，沿相机射线积分到台面和机甲的实际深度。
shader_type spatial;
render_mode unshaded, cull_back, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
uniform float clock;
uniform float intensity;
uniform float primary;
varying vec3 world;
varying flat vec3 origin;
varying flat vec3 axis;
varying flat float reach;
varying flat float aperture;

void vertex(){
	world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	reach = length(MODEL_MATRIX[1].xyz);
	axis = MODEL_MATRIX[1].xyz/reach;
	origin = MODEL_MATRIX[3].xyz-axis*reach*.5;
	aperture = length(MODEL_MATRIX[0].xyz);
}

float scatter(vec3 p){
	p = fract(p*vec3(.1031,.11369,.13787));
	p += dot(p,p.yxz+19.19);
	return fract((p.x+p.y)*p.z);
}

void fragment(){
	vec3 to_front = world-CAMERA_POSITION_WORLD;
	vec3 ray = normalize(to_front);
	float along = dot(axis,ray);
	vec3 here = world-origin;
	float first = dot(axis,here);
	float depth = textureLod(depth_map,SCREEN_UV,.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 clip = vec3(SCREEN_UV,depth)*2.-1.;
#else
	vec3 clip = vec3(SCREEN_UV*2.-1.,depth);
#endif
	vec4 behind = INV_PROJECTION_MATRIX*vec4(clip,1.);
	float block = length(behind.xyz/behind.w)-length(to_front);
	// 射线与锥体的第二个交点。前端由当前片元给出，因此二次式已有一根为零。
	float taper = .912*aperture/reach;
	float front = .088*aperture+taper*first;
	float qa = 1.-along*along*(1.+taper*taper);
	float qb = dot(here,ray)-first*along-front*taper*along;
	float exit_d = -2.*qb/max(.001,qa);
	float end = max(.0,min(block,exit_d));
	if(abs(along)>.0001){
		end = min(end,(step(.0,along)*reach-first)/along);
	}
	float size = max(.0,end)/9.;
	float light = .0;
	float filament = .0;
	float step_dither = .366+.247*scatter(vec3(floor(FRAGCOORD.xy),.79));
	for(int i=0;i<9;i++){
		vec3 pt=here+ray*((float(i)+step_dither)*size);
		float u=dot(pt,axis)/reach;
		float radius=aperture*(.088+.912*u);
		float shell=length(pt-axis*(u*reach))/max(.001,radius);
		float envelope=(1.-smoothstep(.27,1.,u))*exp2(-2.94*shell*shell)*(1.-smoothstep(.77,1.,shell));
		float flare=(1.-smoothstep(.13,.667,u))*(1.-smoothstep(.0,.174,shell));
		float peaks=.756+.111*cos(16.*u-6.2832*clock+shell);
		light += envelope*(1.174-.488*u)*peaks*aperture/max(.017,radius);
		filament += flare;
	}
	float screen_size = min(1.,3.*aperture/max(end,.03));
	float fog = max(.0,light+filament*2.374)*size*screen_size/max(.017,aperture);
	fog = .981*(1.-exp(-1.662*fog));
	float bulb = exp2(-24.*max(.0,first/reach));
	// 合成时透明底的 alpha 还承载工位遮挡率，只有雾芯可以覆盖远处井壁。
	float opacity = clamp(fog*intensity,.0,1.);
	ALBEDO = (vec3(1.24,.031+.037*primary,.025)+vec3(.737,.071,.034)*bulb)*sqrt(opacity);
	ALPHA = opacity*.455;
}
