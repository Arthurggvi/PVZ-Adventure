shader_type canvas_item;
render_mode unshaded;
uniform sampler2D view : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D performer : filter_linear, repeat_disable;
uniform vec4 booth;
// x 为光圈开度，y 为暗场，z 为白幕，w 为冲击。
uniform vec4 glass;
uniform vec2 focus;
uniform float curtain;
uniform float tick;
uniform float flash;
uniform sampler2D actor_mask : filter_linear, repeat_disable;

void fragment(){
	vec2 uv=SCREEN_UV;
	vec2 p=uv;
	float shake=sin(tick*121.)*glass.w;
	p+=vec2(shake*.0017,glass.w*.0028*cos(tick*91.));
	vec2 ray=p-focus;
	vec2 d=glass.w*ray*.012;
	vec3 scene=textureLod(view,p,0.).rgb;
	// 以人物骨架的实际覆盖率护住帽沿、手与衣摆。脚下仍能辨认甲板凹槽和溅水。
	if(glass.x>.01){
		vec2 stage=(p-booth.xy)/max(booth.zw,vec2(.001));
		float owner=texture(performer,stage).a;
		vec2 axis=vec2(mix(focus.x,booth.x+booth.z*.495,smoothstep(.29,.87,stage.y)),focus.y);
		float field=length((p-axis)*vec2(1.78,.93));
		float room=smoothstep(.119,.59,field);
		float depth=smoothstep(.09,.45,abs(stage.x-.49)+.73*max(0.,abs(stage.y-.5)-.31));
		float blur=clamp(.76*room+.59*depth,0.,1.)*glass.x*(1.-smoothstep(.0,.66,owner));
		if(blur>.036){
			// 六边光圈。保留灯火的局部亮度，虚化范围按输出尺寸而非游戏分辨率换算。
			float radius=blur*blur*10.5;
			float level=max(.0,log2(max(1.,radius*.71/(1080.*SCREEN_PIXEL_SIZE.y))));
			vec2 pitch=vec2(.5625,1.)*radius/1080.;
			vec3 aperture=textureLod(view,p,level).rgb;
			vec3 film=aperture*aperture;
			for(int i=0;i<6;i++){
				float angle=float(i)*1.047198+.193;
				vec3 facet=textureLod(view,p+vec2(cos(angle),sin(angle))*pitch,level).rgb;
				film+=facet*facet;
			}
			scene=mix(scene,sqrt(film/7.),smoothstep(.012,.24,blur));
		}
	}
	if(glass.w>.009){
		scene=(scene*4.+texture(view,p-d).rgb+texture(view,p-1.86*d).rgb+texture(view,p-3.32*d).rgb)/7.;
		scene.r=mix(scene.r,texture(view,p+d*.30).r,.49);
		scene.b=mix(scene.b,texture(view,p-d*.41).b,.56);
	}
	float edge=length((uv-.5)*vec2(1.3,.92));
	float distance_to_eye=length(ray*vec2(1.777,.92));
	float shade=glass.y*smoothstep(.022,.34,distance_to_eye);
	float luma=dot(scene,vec3(.22,.65,.13));
	scene=mix(scene,scene*vec3(.43,.65,.99)+vec3(.12,.19,.29)*luma,.75*shade);
	scene*=1.-.73*shade;
	scene*=1.-.53*curtain*smoothstep(.36,.81,edge);
	// 过曝发生在演员背后，保留格栅、议席和光束边缘的层次。
	if(glass.z>.001){
		float matte=texture(actor_mask,p).a;
		vec2 sx=SCREEN_PIXEL_SIZE*vec2(1.67,-.91);
		float inner=texture(actor_mask,p+sx).a;
		float halo=texture(actor_mask,p-sx).a;
		vec3 ink=vec3(.011,.012,.032)+vec3(.18,.035,.053)*(1.-inner);
		vec3 paper=mix(vec3(.99,.973,.948),vec3(.976,.855,.875),smoothstep(.47,.83,edge));
		paper+=vec3(.051,.079,.12)*halo;
		paper=mix(paper,ink,smoothstep(.027,.76,matte));
		scene=mix(scene,paper,glass.z);
	}
	float bars=1.-smoothstep(curtain*.068,curtain*.068+.001,min(uv.y,1.-uv.y));
	scene=mix(scene,vec3(.002,.003,.008),bars);
	scene=mix(scene,vec3(1.,.997,.987),flash);
	COLOR=vec4(scene,1.);
}
