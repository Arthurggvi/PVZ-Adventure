// 相机方向射线穿过云底。低云反照城区，冷光从右方一道云隙漏下。
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D overcast : repeat_enable, filter_linear_mipmap;
uniform vec3 lens;
uniform float roll;
uniform float clock;
uniform float raid;
uniform float white;
uniform vec3 ignition;

mat2 rot(float a){
	return mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
}

void fragment(){
	vec3 ray=normalize(vec3(rot(roll)*((UV-.5)*vec2(1.77778,-1.)*lens.y),1.));
	ray.yz=rot(-lens.x)*ray.yz;
	ray.xz=rot(lens.z)*ray.xz;
	vec2 u=vec2(atan(ray.x,ray.z),asin(ray.y));
	vec3 high=texture(overcast,vec2(.532+u.x*.15915494+clock*.00051,.488-u.y*.31831)).rgb;
	float mass=dot(high,vec3(.28,.52,.2));
	vec2 drift=vec2(u.x*.5,u.y*.69)+vec2(-clock*.0021,0.);
	float a=texture(grain,drift*.48).r;
	float b=texture(grain,drift*.91+vec2(0.,clock*.004)).r;
	float c=texture(grain,drift*2.28+a*.057).r;
	float d=texture(grain,drift*6.74+vec2(-clock*.007,b*.03)).r;
	float cl=a*.42+b*.32+c*.18+d*.08;
	float base=mass/(mass+.67);
	float cracks=smoothstep(.22,.83,base*.72+cl*.55);
	float light=exp(-2.83*length((u-vec2(.37,.235))*vec2(1.,1.22)));
	float lower=exp(-abs(u.y-.014)*6.9);
	float reveal=white*(.31+.55*light+.21*b);
	vec3 blue=vec3(.5,.752,.875);
	vec3 colour=vec3(.011,.027,.043)+blue*(.14+light*.91)*(.13+.89*cracks);
	colour+=vec3(.84,.84,.74)*(.88*light*light+.45*lower)*(.41+.56*cracks);
	float hot=exp(-length((u-vec2(.04,.063))*vec2(2.64,5.34)));
	colour+=vec3(1.,.316,.087)*(.58*hot+.27*lower)*(.13+raid*1.91)*(.41+cl*1.13);
	colour+=vec3(1.,.077,.014)*raid*hot*(1.-cracks)*.71;
	colour+=vec3(1.,.248,.057)*ignition.z*exp(-7.5*length((UV-ignition.xy)*vec2(1.78,1.)));
	colour+=vec3(.94,1.,.95)*reveal*(.12+.47*cracks+1.25*lower);
	COLOR=vec4(colour,1.);
}
