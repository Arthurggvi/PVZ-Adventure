// 取甲板灯具表前三行的镜头数据。只在首领出场后有读数，实例共用一张小纹理。
uniform sampler2D theatre_lights : filter_nearest,repeat_disable;
uniform int theatre_count=0;
varying vec3 key_light;
varying vec2 key_direction;
varying float green_plate;

void incident_at(vec2 point,out vec3 house_light,out vec2 house_dir,out float lost){
	lost=0.;
	vec3 energy=vec3(0.);
	vec2 direction=vec2(0.);
	for(int n=0;n<24;n++){
		if(n>=theatre_count) break;
		vec4 track=texelFetch(theatre_lights,ivec2(n,0),0);
		vec4 lamp=texelFetch(theatre_lights,ivec2(n,1),0);
		vec4 iris=texelFetch(theatre_lights,ivec2(n,2),0);
		float height=track.w-point.y;
		if(height< -18. || height>159.) continue;
		float radius=max(iris.x,10.);
		vec2 axis=track.zw-track.xy;
		float shear=clamp(axis.x/max(50.,axis.y),-1.86,1.86);
		float lateral=(point.x-track.z+height*shear*.21)/radius;
		float pool=exp(-lateral*lateral*1.25);
		float amount=pool*smoothstep(-17.,11.,height)*(1.-smoothstep(91.,148.,height))*lamp.a;
		energy+=lamp.rgb*amount;
		if(iris.w==4.) lost=max(lost,amount);
		direction+=vec2(-shear,-1.)*amount;
	}
	house_light=energy/(1.+.36*max(energy.r,max(energy.g,energy.b)));
	house_dir=direction/max(1.,length(direction));
}

// 迷惘的无效化原本由状态系统把整株置黑。在受照范围内将原表面细节曝光成负片绿。
vec3 spectral_leaf(vec3 base,vec3 raw){
	float tone=dot(raw,vec3(.24,.69,.07));
	float black=1.-smoothstep(.0,.026,dot(base,vec3(.3,.6,.1)));
	vec3 green=vec3(.017,.121,.093)+vec3(.17,.76,.45)*tone;
	return mix(base,green,black*smoothstep(.006,.078,green_plate));
}

vec3 wet_rim(vec3 base,vec2 normal){
	float grazing=clamp(dot(normal,key_direction),0.,1.);
	float y=dot(base,vec3(.2126,.7152,.0722));
	vec3 hue=key_light*(.128+grazing*1.21);
	float shade=clamp(dot(normal,-key_direction),0.,1.);
	vec3 lit=base*(1.-shade*.28+.33*key_light);
	return lit+hue*(.66+.47*y)*(1.-.38*y)+key_light*.24*grazing*grazing;
}
