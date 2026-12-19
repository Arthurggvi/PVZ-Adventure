shader_type canvas_item;
render_mode unshaded;

// 鞋底与前膝压住车厢地面的短阴影。所有参数均用演员原画像素表示，与摄影机倍率无关。
uniform vec4 stance;
uniform vec3 knee;
uniform float touch;

float contact(vec2 p, vec2 ellipse){
	p/=ellipse;
	return exp(-dot(p,p));
}

void fragment(){
	vec2 p=(UV-.5)*vec2(720.,164.);
	vec2 toe=p-stance.xy;
	vec2 sole=p-stance.zw;
	vec2 shin=p-knee.xy;
	float all=contact(p,vec2(152.,31.))*.38;
	float back=contact(toe,vec2(mix(58.,24.,knee.z),8.))*.93;
	float heel=contact(sole,vec2(56.,8.))*.95;
	float impact=contact(shin,vec2(42.,11.))*knee.z;
	float shade=1.-(1.-all)*(1.-back)*(1.-heel)*(1.-impact);
	COLOR=vec4(.012,.014,.025,shade*touch);
}
