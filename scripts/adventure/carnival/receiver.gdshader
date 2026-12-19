// 暂停电话亭的漆面采用本局石牌的凹凸和轮廓。文字、控件、命中区与音量条均由原界面照常绘制。
shader_type canvas_item;
render_mode unshaded;

uniform bool telephone = false; // 只在带骷髅的上盖画亮着的听筒指示灯。
uniform float ear = 0.0; // 电话中说话的重音。

void fragment() {
	vec4 stone = texture(TEXTURE, UV); // 保留原图的石刻、透明边与风化笔触。
	float value = dot(stone.rgb,vec3(0.27,0.54,0.19)); // 浅灰处是向外的倒角。
	vec3 velvet = mix(vec3(0.048,0.012,0.057),vec3(0.227,0.051,0.126),smoothstep(0.085,0.343,value)); // 深紫黑漆。
	vec3 copper = mix(vec3(0.521,0.149,0.202),vec3(1.0,0.744,0.396),smoothstep(0.354,0.68,value)); // 红铜压边。
	vec3 tint = mix(velvet,copper,smoothstep(0.298,0.475,value)); // 抛光面。
	tint *= 0.895+0.069*value+0.066*cos(6.29*UV.x+UV.y*3.7);
	if (telephone) {
		vec2 panel = (UV-vec2(0.500,0.274))*vec2(412.0,483.0); // 话筒的铰链，正对石牌腹腔中央。
		if (abs(panel.x) < 68.0 && abs(panel.y) < 22.0) {
			float key = floor((panel.x+5.5)/11.0); // 十一根音簧，中间最高。
			vec2 q = vec2(panel.x-key*11.0,panel.y);
			float head = 3.0+11.5*(1.0-smoothstep(0.0,6.0,abs(key))); // 菱形开孔。
			float d = length(vec2(q.x,max(0.0,abs(q.y)-head))); // 圆头铜片。
			float power = clamp((ear-0.345)*2.4,0.0,1.0); // 只有嘴形张开的时候才有灯火。
			float level = 0.16+0.66*power+0.15*cos(key*2.9+ear*5.0); // 从下往上带亮一束。
			float sound = smoothstep(-0.1,0.1,level-0.5+q.y/(2.0*head))*power;
			vec3 amber = mix(vec3(0.45,0.128,0.104),vec3(1.0,0.648,0.29),sound);
			tint = mix(tint,vec3(0.04,0.003,0.018),1.0-smoothstep(3.0,4.0,d));
			tint = mix(tint,amber,1.0-smoothstep(1.35,2.35,d));
		}
		vec2 tile = vec2(abs(panel.x),panel.y+61.0); // 旧铸字的凹槽内压进一块挂听筒的盾形珐琅牌。
		float cut = max(max(tile.x-75.0,abs(tile.y)-23.0),tile.x+abs(tile.y)-86.0);
		if (cut < 1.0) {
			vec3 enamel = mix(vec3(0.10,0.019,0.055),vec3(0.29,0.057,0.107),1.0-smoothstep(-22.0,19.0,tile.y));
			vec3 brass = mix(vec3(1.0,0.809,0.423),vec3(0.795,0.251,0.167),smoothstep(-18.0,18.0,tile.y));
			enamel = mix(enamel,brass,1.0-smoothstep(0.38,1.32,abs(cut+2.36)));
			enamel = mix(enamel,brass,1.0-smoothstep(1.2,2.7,length(tile-vec2(60.0,0.0))));
			vec2 horn = tile-vec2(0.0,0.8-ear*3.6); // 受话器小幅离座。
			float loop = abs(length((horn-vec2(0.0,12.0))*vec2(0.622,1.0))-20.6)-3.4; // 拱形手柄。
			float bail = max(loop,max(horn.x-29.5,horn.y-4.0));
			vec2 cap = mat2(vec2(0.962,-0.273),vec2(0.273,0.962))*(horn-vec2(24.4,4.1));
			float cup = length(max(abs(cap)-vec2(4.5,2.8),vec2(0.0)))-3.0; // 两端瓷罩。
			enamel = mix(enamel,brass+vec3(0.04,0.108,0.12),1.0-smoothstep(-0.6,0.5,min(bail,cup)));
			tint = mix(tint,enamel,1.0-smoothstep(-0.2,0.82,cut));
		}
		vec2 p = (UV-vec2(0.500,0.05))*vec2(412.0,483.0); // 雕刻上两只眼窝之间。
		float hole = length((vec2(abs(p.x),p.y)-vec2(11.0,-1.3))*vec2(1.06,1.0)); // 铜铃下面的暗红反光。
		tint += vec3(1.0,0.086,0.157)*(0.4+ear*0.55)*exp2(-hole*hole*0.035);
		tint += vec3(1.0,0.549,0.434)*(1.0-smoothstep(1.8,4.2,hole))*(0.732+ear*0.31);
	}
	COLOR = vec4(tint,stone.a);
}
