// 铸造砂眼、车削细纹和柄料纤维固定在本地坐标。坡口依靠真实法线吃光。
shader_type spatial;
uniform vec4 dye : source_color = vec4(.43,.40,.31,1.);
uniform float metallicity = .65;
uniform float roughness = .41;
uniform int finish = 0;
uniform float selection_glint = 0.; // 只有被瞄准机头的局部材质才接受刻边光。
varying vec3 local;
varying vec3 axis_normal;
float hash3(vec3 p){
	p=fract(p*.1031);
	p+=dot(p,p.yzx+31.32);
	return fract((p.x+p.y)*p.z);
}
void vertex(){
	local=VERTEX;
	axis_normal=NORMAL;
}
void fragment(){
	vec3 p=local*120.;
	float coarse=hash3(floor(p*.18));
	float grain=hash3(floor(p*2.));
	float axial=local.y+local.x*.16+local.z*.23;
	float attenuation=1.-smoothstep(.0018,.012,fwidth(axial));
	float turning=.5+.5*sin(axial*1120.+coarse*.85)*attenuation;
	float mean=(coarse-.5)*.035+(grain-.5)*.037;
	float gloss=roughness;
	if(finish==1){ // 车床研磨线只调表面微光，不把可见纹理涂成条形。
		mean+=(turning-.5)*.024;
		gloss+=(turning-.5)*.090;
	}
	if(finish==2){ // 木柄纵向纤维有清漆的窄反射和褐色毛细纹。
		float fibres=sin((local.x+local.z)*174.+sin(local.y*16.)*.64)*attenuation;
		mean+=fibres*.065;
		gloss-=.055;
	}
	if(finish==3){ // 夹口底皮的粗面只产生漫反射。
		mean+=(grain-.5)*.06;
	}
	ALBEDO=dye.rgb*(1.+mean);
	METALLIC=metallicity;
	ROUGHNESS=clamp(gloss+(grain-.5)*.046,.17,.93);
	SPECULAR=.46;
	if(selection_glint > .001){
		float edge = pow(1. - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0., 1.), 2.);
		EMISSION = vec3(1., .65, .33) * selection_glint * ((finish == 1 ? .12 : .045) + .34 * edge);
	}
}
