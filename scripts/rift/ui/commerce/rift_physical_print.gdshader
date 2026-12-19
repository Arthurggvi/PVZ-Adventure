shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// 印墨、分别绘制的箔/罩光/压纹遮罩、微表面取样没有共用颜色判据。
uniform sampler2D ink : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
#include "res://scripts/rift/ui/commerce/rift_portrait_patch.gdshaderinc"
uniform sampler2D finish_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D next_ink : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D next_finish : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D stock_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D micro_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 trim : source_color = vec4(0.6,0.5,0.3,1.);
uniform vec4 next_trim : source_color = vec4(0.6,0.5,0.3,1.);
uniform float grade = 0.;
uniform float next_grade = 0.;
uniform float rank = -1.;
uniform float next_rank = -1.;
uniform float divisions = 0.;
uniform float next_divisions = 0.;
uniform float travel = -1.;
uniform bool optional_foil = true;
uniform bool cloth = false;
uniform bool engraved = false;
uniform bool transfer_page = false;
uniform int page_side = 0;
uniform bool contact_imprint = false;
uniform bool spread_present = false;
// 两张纸共用一张已排版的油墨纹理。白色留下底纸，其余颜色随纸材受光。
uniform sampler2D spread_ink : source_color, filter_linear, repeat_disable;
uniform bool optical_plate = false;
uniform bool optical_reverse = false;
uniform bool blank = false;
uniform bool next_blank = false;
uniform sampler2D motifs : filter_linear_mipmap, repeat_disable;
uniform vec4 motif_box = vec4(0.);
uniform float motif = -1.;
uniform float next_motif = -1.;
uniform vec4 motif_ink : source_color = vec4(.23,.29,.21,1.);
uniform vec4 next_motif_ink : source_color = vec4(.23,.29,.21,1.);
float imprint(vec2 uv,float id) {
	if (id < 0. || (transfer_page && (page_side == 0 || (!contact_imprint && (page_side == 1 || !spread_present))))) { return 0.; }
	vec4 box = contact_imprint && transfer_page ? vec4(.346,.39,.308,.22) : motif_box;
	if (box.z <= 0.) { return 0.; }
	vec2 p = (uv - box.xy) / box.zw;
	vec2 atlas=(vec2(mod(id,4.),floor(id/4.))+clamp(p,.02,.98))/vec2(4.,3.);
	return texture(motifs,atlas).r*step(0.,p.x)*step(p.x,1.)*step(0.,p.y)*step(p.y,1.);
}

float notches(vec2 uv, float q, float count) {
	float column=(uv.x-.28)*13.;
	float row=cloth ? uv.y-.105 : uv.y;
	float mark=(1.-smoothstep(.26,.43,abs(fract(column)-.5)))*step(0.,column)*step(column,count);
	return mark*smoothstep(.72,.728,row)*(1.-smoothstep(.764,.775,row))*mix(.26,1.,step(floor(column),q));
}
uniform bool flexible=false;
uniform float curl=0.;
void vertex() {
	if(flexible) {
		float u=VERTEX.x/2.18;
		float a=3.141593*u;
		VERTEX.z+=curl*2.18*sin(a)*sin(.5*a);
		float slope=curl*3.141593*(cos(a)*sin(.5*a)+.5*sin(a)*cos(.5*a));
		NORMAL=normalize(vec3(-slope,0.,1.))*sign(NORMAL.z);
	}
}
vec3 page_print(vec2 uv, float mark) {
	// 订口与纸边有真实方向，装订和排印叠在同一张正在弯曲的纸上。
	float gutter = page_side == 2 ? 1. - uv.x : uv.x;
	float edge = min(min(uv.x, 1. - uv.x), min(uv.y, 1. - uv.y));
	float wear = 1. - smoothstep(.001, .075, edge);
	float fold = 1. - smoothstep(.002, .11, gutter);
	vec3 paper = mix(vec3(.971,.938,.862), vec3(.757,.662,.506), wear * .25 + fold * .24);
	if (spread_present && page_side > 0 && !contact_imprint) {
		vec2 uv_ink = vec2((clamp(uv.x,.002,.998) + (page_side == 1 ? 1. : 0.)) * .5,uv.y);
		paper *= mix(vec3(1.),texture(spread_ink,uv_ink).rgb,mark);
	}
	return paper;
}

float hidden_relief(vec2 uv) {
	// 背板夹层的叶形浮印，只在光线从斜面穿过时掠过窗口。
	vec2 p = (uv - vec2(.5,.745)) * vec2(1.,1.4);
	float shape = abs(length(vec2(p.x * 1.12, abs(p.y) + .037)) - .082);
	float body = (1. - smoothstep(.003,.006,shape)) * (1. - smoothstep(.060,.065,abs(p.x)));
	float veins = (1. - smoothstep(.001,.005,abs(p.x))) * (1. - smoothstep(.064,.070,abs(p.y)));
	return max(body, veins);
}

void fragment() {
	// 目标版只用于机器正在转印的表面，使用统一行程开关保留纹理的隐式梯度。
	bool transferring = travel >= 0.;
	float progress = 0.;
	float mark = blank ? 0. : 1.;
	float symbol = imprint(UV,motif)*mark;
	vec3 diagram_ink = motif_ink.rgb;
	vec3 foil_color = trim.rgb;
	float tier = grade;
	if (transferring) {
		progress = smoothstep(-.018,.018,travel*1.05-.025-UV.x);
		float after_mark = next_blank ? 0. : 1.;
		mark = mix(mark,after_mark,progress);
		symbol = mix(symbol,imprint(UV,next_motif)*after_mark,progress);
		diagram_ink = mix(diagram_ink,next_motif_ink.rgb,progress);
		foil_color = mix(foil_color,next_trim.rgb,progress);
		tier = mix(tier,next_grade,progress);
	}
	vec3 plate;
	vec3 mask = vec3(0.);
	vec2 emboss = vec2(0.);
	float lacquer = 0.;
	if (transfer_page) {
		plate = mix(page_print(UV, mark), diagram_ink, symbol * .96);
	} else {
		vec3 stock_ink = texture(ink,UV).rgb;
		vec3 previous_ink = rift_portrait_ink(stock_ink,UV);
		vec3 base = previous_ink;
		mask = texture(finish_map,UV).rgb;
		vec2 texel = 1. / vec2(textureSize(finish_map,0));
		emboss = vec2(texture(finish_map,UV+vec2(texel.x,0.)).b,texture(finish_map,UV+vec2(0.,texel.y)).b)-mask.bb;
		if (transferring) {
			base = mix(base,texture(next_ink,UV).rgb,progress);
			vec3 after_mask = texture(next_finish,UV).rgb;
			vec2 new_rise = vec2(texture(next_finish,UV+vec2(texel.x,0.)).b,texture(next_finish,UV+vec2(0.,texel.y)).b)-after_mask.bb;
			mask = mix(mask,after_mask,progress);
			emboss = mix(emboss,new_rise,progress);
		}
		plate = mix(base,diagram_ink,symbol * .90);
		if (portrait_enabled && UV.y > .194 && UV.y < .687) {
			// 复用本版插画取样，合版前后的差值给局部 UV 套准。
			vec3 ink_delta = abs(previous_ink - stock_ink);
			lacquer = smoothstep(.052,.23,max(ink_delta.r,max(ink_delta.g,ink_delta.b)));
		}
	}
	if (engraved) {
		float notch = notches(UV,rank,divisions);
		if (transferring) {
			notch = mix(notch,notches(UV,next_rank,next_divisions),progress);
		}
		mask.r = max(mask.r,notch*step(.5,tier));
		mask.b = max(mask.b,notch);
		plate = mix(plate,foil_color*.81,notch*.76);
	}
	vec2 tile = UV * (cloth ? vec2(8.,11.2) : vec2(4.,5.6));
	vec3 stock = texture(stock_map,tile).rgb;
	vec2 micro = texture(micro_normal,tile).xy * 2. - 1.;
	vec3 px = dFdx(VERTEX), py = dFdy(VERTEX);
	vec2 du = dFdx(UV), dv = dFdy(UV);
	float handedness = sign(du.x * dv.y - du.y * dv.x);
	vec3 tu = normalize(px * dv.y - py * du.y) * handedness;
	vec3 tv = normalize(py * du.x - px * dv.x) * handedness;
	vec2 slope = micro * (cloth ? .26 : .14) + emboss * (tier == 1. ? -.59 : .67);
	vec2 print_rise = vec2(dFdx(lacquer), -dFdy(lacquer)) * .052 * step(.5,tier);
	NORMAL = normalize(NORMAL + (slope.x + print_rise.x) * tu + (slope.y + print_rise.y) * tv);
	vec3 sight = normalize(VIEW);
	float incidence = 1. - clamp(dot(sight,NORMAL),0.,1.);
	float across = dot(sight,tu);
	float up = dot(sight,tv);
	float shine = mask.r * step(.5,tier);
	float smooth_coat = max(mask.g * step(.5,tier),lacquer * (.09 + .51 * step(.5,tier)));
	float depth = 0.;
	vec3 fire = vec3(0.);
	if (optional_foil && optical_plate && tier > .5 && tier < 1.5) {
		// 精工版的珠光只出现在局部罩光带，画心保持原印色。
		plate = mix(plate,plate * vec3(.95,1.035,1.08),mask.g * smoothstep(.05,.55,incidence) * .53);
	}
	if (optional_foil && optical_plate && tier > 1.5) {
		// 波长随观察角移动。仅光栅区变色，背景与标题仍看清。
		vec3 spectrum = .63 + .37 * cos(vec3(0.,2.1,4.2) + (across * 5.4 + up * 2.1 + UV.y * 3.9));
		float beams = smoothstep(.11,.29,incidence) * (1. - smoothstep(.49,.83,incidence));
		if (tier < 2.5) {
			foil_color = mix(foil_color,foil_color * (.60 + spectrum * .87),mask.g * .79);
			fire = spectrum * mask.g * beams * .070;
		} else {
			float luster = smoothstep(.14,.32,incidence) * (1. - smoothstep(.52,.80,incidence));
			float ribs = .55 + .45 * cos((UV.x + across * .074) * 46. + UV.y * 21.);
			fire = mix(vec3(.16,.25,.63),vec3(.52,.68,.93),ribs) * mask.g * (.018 + luster * .145);
			if (optical_reverse) {
				depth = luster * hidden_relief(UV + vec2(across,up) * .045);
				fire += depth * vec3(.29,.38,.59);
			}
		}
	}
	float fibers = cloth ? .32 : .21;
	ALBEDO = mix(plate * (1. - fibers * .45 + fibers * stock.b), foil_color, shine * .88);
	ALBEDO = mix(ALBEDO,foil_color,depth * .34);
	ROUGHNESS = mix(mix(.89,.37,clamp(smooth_coat,0.,1.)),mix(.46,.26,mask.g),shine);
	METALLIC = shine * .84;
	SPECULAR = mix(.22,.51,max(smooth_coat,shine));
	AO = mix(.84,1.,stock.r) * (1. - mask.b * .12);
	EMISSION = fire;
	if (transfer_page) {
		// 书纸纤维以漫色为主，工台的近距离聚光也不会把留白冲成纯白。
		EMISSION = ALBEDO * .60;
		ALBEDO *= .49;
		SPECULAR = .14;
	}
}
