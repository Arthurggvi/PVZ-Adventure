// 桥面灰墙的迎风卷头、背面折流和被等离子照亮的粉尘。
shader_type canvas_item;
render_mode unshaded;

uniform vec2 rect_size;
uniform float origin_x;
uniform float wave_age;
uniform float lane_seed;
uniform float extent;

float grit(vec2 p) {
	vec3 h = fract(p.xyx * vec3(.11369,.1031,.13787));
	h += dot(h,h.yzx+19.19);
	return fract((h.x+h.y)*h.z);
}

float billow(vec2 p) {
	vec2 i=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(grit(i),grit(i+vec2(1.,0.)),f.x),mix(grit(i+vec2(0.,1.)),grit(i+1.),f.x),f.y);
}

void fragment() {
	vec2 px=UV*rect_size;
	float dx=px.x-origin_x;
	float reach=abs(dx);
	float age=wave_age;
	float h=rect_size.y-px.y-14.;
	float left=step(dx,0.);
	float run=(age*(735.+left*195.+55.*sin(lane_seed)) +97.*(1.-exp(-age*8.)))*extent;
	float lag=run-reach;
	float tail=(215.+75.*left+75.*smoothstep(.2,.9,age))*extent;
	if (lag < -50.*extent || lag>tail || h < -14. || age<0.) {discard;}
	vec2 flow=vec2(lag*.012/extent+lane_seed,h*.024/extent+age*2.8);
	float fold=billow(flow);
	float grit_field=billow(flow*3.7+vec2(age*2.6,-age*3.2));
	float roll=1.-smoothstep(0.,tail,abs(lag-44.*extent));
	float cap=extent*(14.+(42.+31.*fold+43.*grit_field)*roll+42.*exp(-pow((lag/extent-63.)/51.,2.)));
	float skin=(cap-h)/(9.*extent);
	float body=smoothstep(-.65,.85,skin)*smoothstep(-43.*extent,0.,lag+(fold-.45)*68.*extent);
	float lift=smoothstep(-14.,-2.,h);
	float motes=smoothstep(.61,.79,grit_field)*smoothstep(-2.,.0,skin);
	float strength=body*lift*(1.-smoothstep(tail*.57,tail,lag))*(1.-smoothstep(1.0,1.75,age))*smoothstep(0.,.055,age);
	if (strength<.006) {discard;}
	float inner=clamp(h/max(cap,1.),0.,1.);
	float ash=smoothstep(.34,.72,fold*.58+grit_field*.42);
	vec3 shade=mix(vec3(.024,.015,.043),vec3(.185,.113,.224),ash*(.48+.52*inner));
	float face=smoothstep(.42,.91,inner)*(1.-smoothstep(.0,.72,skin))*smoothstep(.06,.86,fold+grit_field*.35);
	shade+=face*mix(vec3(.39,.22,.65),vec3(.95,.66,.43),ash);
	shade+=vec3(.27,.14,.34)*motes*inner*.48;
	COLOR=vec4(shade,strength*(.74+.23*roll));
}
