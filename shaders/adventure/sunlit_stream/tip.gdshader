// 近焦嫩叶。叶脉分成主脉、斜走的粗脉、两条相邻粗脉间的细网。水珠在叶面产生局部阴影和亮焦。
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D wood : source_color, filter_linear_mipmap, repeat_disable; // 同一片树冠的透亮缺口。
uniform vec3 droplet; // 当前露珠的局部中心。
uniform float attached; // 松脱后阴影逐渐消失。
uniform float slide; // 入场阵风和透光。
varying vec3 position; // 叶内的米制位置。

void vertex() {
	position = VERTEX;
}

void fragment() {
	float u=UV.x; // 自叶柄向尖端。
	float w=abs(UV.y); // 从中脉向两侧。
	float bend=sin(u*3.141593); // 叶脉到两头收束。
	vec2 st=vec2(u*1.52-.756,.53+UV.y*.27); // 侧光中的小面积透射。
	vec3 pores=texture(wood,clamp(st,.0,1.)).rgb; // 叶的细纹。
	float weave=textureLod(wood,vec2(u*.72-.08*slide,.24+w*.24),4.3).g; // 阳光从上方林隙照下。
	float rhythm=u*17.8+.057*UV.y+sin(u*8.)*.31; // 侧脉节距的缓慢变化。
	float rib=rhythm-w*(.77+2.39*bend)+w*w*.36+.054*sin(w*5.+u*37.)+.023*pores.r; // 羽状支脉受叶面弯度和厚度影响。
	float a=abs(fract(rib)-.5); // 到上级骨架的距离。
	float fine=abs(fract(82.*u-w*6.6+.45*sin(u*23.+w*17.)+.44*pores.r)-.5); // 分支之间的不规则细丝。
	float vein=(1.-smoothstep(.003,.026+.42*fwidth(a),a))*(1.-w*.76); // 粗侧脉。
	vein+=.23*(1.-smoothstep(.0,.084,fine))*(1.-smoothstep(.0,.34,fwidth(fine)));
	vein+=1.-smoothstep(.0,.021+.078*(1.-u),w);
	vec3 n=normalize(NORMAL); // 宏观弧度。
	float gloss=pow(abs(dot(n,normalize(vec3(-.35,.67,.63)))),21.); // 蜡层朝光一侧的高光。
	float spot=.59+.33*sin(11.7*u+UV.y*1.51+3.51)+.078*cos(33.*u-UV.y*3.17)+.28*(weave-.5); // 不同倾斜处的嫩黄。
	vec3 color=mix(vec3(.033,.196,.054),vec3(.736,.903,.136),clamp(spot+.116*u,0.,1.)); // 叶片向光面。
	color*=.89+.092*smoothstep(.03,.43,a)+.126*(pores.g-.4)+.046*cos(27.*UV.y+rib);
	color+=vec3(.74,.71,.32)*(.26*vein+.57*smoothstep(.962,.998,w)+.11*u)+gloss*.53;
	vec3 dist=position-droplet; // 到滚动露珠的局部距离。
	vec2 shadow=dist.xz-vec2(.034,.024); // 光源来自左上。
	color*=1.-.57*exp(-dot(shadow,shadow)*248.)*attached;
	color+=vec3(1.,.97,.64)*exp(-dot(dist.xz-vec2(.041,.032),dist.xz-vec2(.041,.032))*2338.)*attached*.91;
	ALBEDO=color;
}
