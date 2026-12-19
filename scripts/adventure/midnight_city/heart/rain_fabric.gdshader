// 只覆盖揭面后的衣料。每片衣物在各自的贴图坐标里积水，重力沿当前骨骼的朝向投影。
shader_type canvas_item;
render_mode unshaded;

// 演出秒、湿润度、节拍强度。
uniform vec3 weather;
// 车顶主灯颜色。
uniform vec4 lamp : source_color = vec4(1.);
// 每个纹素对应的舞台像素数，避免不同尺寸衣片上的水珠忽大忽小。
varying vec2 texel_size;
// 重力及迎光面投影到局部坐标。
varying vec2 gravity;
varying vec2 key;

void vertex() {
	vec2 x = MODEL_MATRIX[0].xy;
	vec2 y = MODEL_MATRIX[1].xy;
	texel_size = max(vec2(length(x), length(y)), vec2(.001));
	gravity = normalize(vec2(x.y, y.y) / texel_size);
	key = normalize(vec2(dot(x, vec2(.53,-.85)), dot(y, vec2(.53,-.85))) / texel_size);
}

float grain(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(.1031,.1030,.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x+p.y)*p.z);
}

// 褶皱和轮廓的明暗来自原画，不给袖口加第二道描边。
float relief(vec4 sample_color) {
	return dot(sample_color.rgb, vec3(.21,.72,.07)) * sample_color.a;
}

void fragment() {
	vec4 base = COLOR;
	if (base.a > .012 && weather.y > .0) {
		float t = weather.x;
		vec2 extent = texel_size / TEXTURE_PIXEL_SIZE;
		vec2 p = (UV-.5)*extent;
		float seed = grain(round(1./TEXTURE_PIXEL_SIZE));
		vec2 sample_step = TEXTURE_PIXEL_SIZE * .84;
		float left = relief(texture(TEXTURE, UV - vec2(sample_step.x, 0.)));
		float right = relief(texture(TEXTURE, UV + vec2(sample_step.x, 0.)));
		float up = relief(texture(TEXTURE, UV - vec2(0., sample_step.y)));
		float down = relief(texture(TEXTURE, UV + vec2(0., sample_step.y)));
		vec2 slope = vec2(left-right, up-down);
		float ridge = max(.0, dot(slope, key));
		// 反光带随音乐扫过肩、肘、衣领和裤线。润湿的凹处保留深色。
		float fold = sin(p.x*.087 + .38*sin(p.y*.132) + 8.*seed);
		float sweep = .5 + .5*cos(t*3.1 + dot(p, key)*.039 + 9.*seed + fold*.54);
		vec3 light = mix(vec3(.58,.82,1.), lamp.rgb, .24);
		vec3 cloth = base.rgb * (.82 + .075*fold - .09*sweep);
		float coat = (.09 + .32*sweep + .14*weather.z)*ridge;
		coat += .155*pow(sweep, 6.)*smoothstep(.26,.94,fold)*smoothstep(.035,.22,base.b);
		cloth += light*coat;
		// 水流先在纤维间聚成小珠，再沿重力下滑，末端留一小段渐细的湿痕。
		vec2 side = vec2(gravity.y, -gravity.x);
		vec2 flow = vec2(dot(p,side), dot(p,gravity)) + vec2(83.,109.)*seed;
		vec2 tile = vec2(36.,112.);
		vec2 cell = floor(flow/tile);
		float phase = grain(cell+seed);
		float clock = t*(.92 + .82*phase) + 5.*phase;
		float cycle = fract(clock);
		float jitter = grain(vec2(cell.x + floor(clock),cell.y + 12.6));
		vec2 at = mod(flow,tile);
		float x = at.x - mix(7.,29.,jitter) + sin(at.y*.099 + phase*32.)*1.24;
		float y = at.y - (9. + 91.*pow(cycle,1.68));
		float size = mix(3.45,5.65,phase);
		vec2 bead = vec2(x*1.22,y*.84)/size;
		float radius = length(bead);
		float wet = smoothstep(.0,.16,cycle)*(1.-smoothstep(.80,1.,cycle));
		float tail = smoothstep(-44.,-3.,y)*(1.-smoothstep(-3.,.0,y))*smoothstep(.0,9.,at.y);
		float trace = (1.-smoothstep(.54,2.4,abs(x)))*tail;
		float shade = smoothstep(.92,1.42,length(bead-vec2(.1,.19)));
		float rim = 1.-smoothstep(.12,.44,abs(radius-.78));
		float spark = 1.-smoothstep(.08,.62,length(bead+vec2(.26,.28)));
		float reflection = max(.0,bead.y)*rim;
		cloth *= 1.-wet*(.43*(1.-shade)+.26*trace);
		cloth += wet*light*(.38*trace + .42*reflection + .24*rim + 1.12*spark);
		COLOR.rgb = mix(base.rgb, cloth, weather.y);
	}
}
