// 沿用原生选卡面板的尺寸、布局和热区。托盘空位透出下方星历图，实际牌张始终不透明。
shader_type canvas_item;
render_mode unshaded;
uniform int kind;
uniform vec2 extent;
uniform float emphasis;
varying vec4 ink;

void vertex() {
	ink = COLOR;
}

float rule(float x, float half_width) {
	return 1.-smoothstep(half_width,half_width+.8,abs(x));
}

float panel(vec2 p, vec2 size, float cut) {
	vec2 d = min(p,size-p);
	return min(min(d.x,d.y),.70710678*(d.x+d.y-cut));
}

float star_chart(vec2 p) {
	float angle = atan(p.y,p.x);
	float distance = length(p);
	float ring = rule(distance-138.,.57)+rule(distance-131.,.61)+rule(distance-117.,.31);
	float index = fract(angle*9.549297+.5)-.5;
	float marks = rule(index*124.,.562)*rule(distance-125.,3.);
	float petal = mod(angle+.26179939,.52359878)-.26179939;
	vec2 radial = distance*vec2(cos(petal),sin(petal));
	float petals = rule(length(radial-vec2(84.,0.))-31.2,.419);
	float spokes = rule(radial.y,.421)*smoothstep(16.,39.,distance)*(1.-smoothstep(115.,116.,distance));
	return .55*spokes+petals+ring+marks+rule(distance-69.,.47);
}

void fragment() {
	vec2 pixel = UV*extent;
	vec2 q = pixel-extent*.5;
	float line = panel(pixel,extent,kind==0?12.:6.);
	float edge = 1.-smoothstep(.0,5.,line);
	float lum = .5+.5*cos(UV.x*11.+UV.y*3.1);
	vec3 gilt = mix(vec3(.56,.291,.121),vec3(1.06,.831,.473),lum);
	vec3 blue = mix(vec3(.035,.073,.128),vec3(.084,.185,.241),.513+lum*.181+.237*cos(UV.y*5.728));
	float alpha = smoothstep(.23,1.11,line);
	if (kind==0) {
		blue += vec3(.061,.137,.162)*exp(-dot(q,q)*.000018);
		blue += vec3(.195,.256,.271)*star_chart(q)*.84;
		blue *= .912+.129*rule(abs(q.y)-228.,3.);
		blue += .34*gilt*(rule(pixel.y-31.,.26)+rule(pixel.y-455.,.36));
		float channel = mod(pixel.x+13.,50.)-25.;
		blue += vec3(.08,.32,.36)*rule(abs(q.x)-223.,.49)*step(.22,abs(sin(q.y*.112)));
		blue += vec3(.057,.134,.182)*rule(channel,.35)*rule(pixel.y-478.,3.)*step(pixel.x,136.);
		blue += vec3(.087,.097,.132)*(1.-smoothstep(.0,.042,UV.y));
		alpha *= .913;
	} else {
		if (kind==2) {
			blue = mix(vec3(.084,.271,.319),vec3(.09,.414,.497),UV.y);
			blue += vec3(.082,.162,.132)*step(.54,UV.y);
			float ornament = abs(abs(q.x)-55.)+abs(q.y)*.54;
			blue = mix(blue,gilt,1.-smoothstep(2.,3.,ornament));
		}
		blue += vec3(.147,.232,.28)*emphasis;
		blue += vec3(.114,.174,.189)*(1.-smoothstep(.04,.5,UV.y));
	}
	vec3 result = mix(blue,vec3(.057,.054,.071),edge);
	result = mix(result,gilt,rule(line-2.16,.563));
	result = mix(result,gilt*.762,rule(line-(kind==0?5.72:4.3),.09));
	if (kind==0) {
		float a = length(abs(q)-extent*.5+vec2(12.,12.));
		result = mix(result,gilt,rule(a-2.34,.854));
	}
	COLOR = vec4(result,alpha)*ink;
}
