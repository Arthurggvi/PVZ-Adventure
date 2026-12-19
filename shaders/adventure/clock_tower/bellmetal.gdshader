// 高空守时门。亮边来自井口的背光和穹顶反射，钟环按到真实镜头的距离进入空气透视。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
uniform vec3 revelation; // 降临、止动、开眼的短暂光压。
uniform bool outer;
uniform bool lintel; // 过梁的两个开窗方向和翻印动作共用实时时钟。
uniform bool terminal; // 井底保留逆光中的刻度、金字和指针轮廓。
varying flat int shade;
varying vec3 metal;
varying vec3 gaze;
varying float cavity;
void vertex(){
	shade=int(UV.x+.5);
	metal=VERTEX;
	cavity=UV.y;
	gaze=MODELVIEW_NORMAL_MATRIX*NORMAL;
}
float salt(vec2 p){
	vec3 v=fract(vec3(p.xyx)*vec3(.1031,.11369,.13603));
	v+=dot(v,v.yzx+19.19);
	return fract((v.x+v.y)*v.z);
}
float grain(vec2 p){
	vec2 q=floor(p);
	vec2 h=smoothstep(vec2(.0),vec2(1.),fract(p));
	return mix(mix(salt(q),salt(q+vec2(1.,.0)),h.x),
		mix(salt(q+vec2(.0,1.)),salt(q+1.),h.x),h.y);
}
void fragment(){
	vec3 n=normalize(gaze);
	if(dot(n,VIEW)<.0)n=-n;
	vec3 gold=vec3(.708,.416,.182);
	vec3 bare=vec3(.103,.084,.083);
	float gilded=.0;
	if(shade==1)bare=vec3(.239,.228,.233);
	else if(shade==2){bare=gold;gilded=1.;}
	else if(shade==3){bare=vec3(.942,.733,.413);gilded=1.;}
	else if(shade==4)bare=vec3(.064,.069,.084);
	else if(shade==5){bare=vec3(.422,.203,.099);gilded=.64;}
	else if(shade==6)bare=vec3(.063,.049,.044);
	else if(shade==7){bare=vec3(.91,.776,.546);gilded=.637;}
	else if(shade==12 || shade==21){bare=vec3(.946,.78,.512);gilded=.883;}
	float rust=grain(metal.xy*3.97+metal.z);
	float stain=grain(vec2(dot(metal.xy,vec2(3.18,.27)),metal.z*46.47+metal.y*24.11));
	float fleck=salt(floor(metal.xy*139.213+metal.z*17.));
	float close=1.-smoothstep(11.,38.,length(VERTEX));
	vec3 r=reflect(-VIEW,n);
	float light=revelation.y;
	float surge=revelation.z;
	float locks=outer?.0:smoothstep(2.592,3.544,revelation.x)*(1.-smoothstep(3.939,4.626,revelation.x));
	vec3 arch=normalize(vec3(-VERTEX.xy+vec2(.43,.276)*VERTEX.z,-abs(VERTEX.z)*.68));
	vec3 above=normalize(vec3(-.571,.868,.33));
	float key=max(.0,dot(n,arch));
	float dome=max(.0,dot(n,above));
	float spec=pow(max(.0,dot(r,above)),23.);
	float rim=pow(1.-abs(dot(n,VIEW)),2.);
	float window=pow(max(.0,r.y*.811-r.z*.49),4.)+.513*pow(max(.0,-r.x),16.);
	float band=pow(max(.0,cos(atan(r.x,r.z)*13.)),7.)*(1.-smoothstep(.027,.484,abs(r.y-.151)));
	float glare=(key*.247+rim*.213+window*.779+spec+band*.396)*(.386+.751*gilded);
	vec3 flint=mix(vec3(.767,.811,.926),vec3(1.217,1.039,.839),.431+.547*light);
	vec3 c=bare*(vec3(.167,.166,.197)+flint*(key*.611+dome*.39+.129*light));
	c+=mix(flint,bare, .39)*glare*(.897+.117*light+surge);
	c*=cavity*(.916+.174*rust+.174*stain+(fleck-.5)*.25*close);
	c-=vec3(.041,.061,.034)*smoothstep(.583,.866,rust)*gilded;
	if(shade==12)c+=vec3(.851,.641,.321)*(.517+.637*light+1.689*surge);
	vec3 iron=c;
	float z=length(VERTEX);
	float mist=1.-exp(-.0127*max(.0,z-13.));
	vec3 sky=mix(vec3(.389,.373,.412),vec3(.884,.828,.769),light);
	c=mix(c,sky,mist*(.817+.164*light));
	if(outer){
		vec3 shaft_color=mix(vec3(.392,.479,.746),vec3(.981,.826,.663),light);
		float pitch=smoothstep(11.,112.,z);
		c=c*shaft_color*(.949-.347*pitch)+vec3(.033,.046,.087)*pitch;
		c+=vec3(.137,.071,.035)*gilded*(.39+.61*key);
	}
	c*=mix(vec3(1.),vec3(.529,.521,.593),locks);
	if(!outer)c+=vec3(.31,.143,.037)*gilded*(spec+.263*rim)*(1.-light);
	if(lintel){
		// 正面擦亮的青金石与揉旧的字模。闸外暖光随升降台隐去，塔内天窗从右方接手。
		float phase=smoothstep(1.822,3.134,revelation.x);
		float turn=smoothstep(1.674,3.462,revelation.x);
		float rail=dot(vec2(.886,-.465),VERTEX.xy);
		float lens=rail+5.7*(r.x+.248*r.y)+.087*(rust-.5);
		float panel=1.-smoothstep(.013,1.648,abs(lens-10.84*turn+5.496));
		float second=1.-smoothstep(.0,.57,abs(lens-10.84*turn+6.142));
		float edge=smoothstep(.718,.987,gilded);
		float gleam=clamp((r.z+.24)*.789,.0,1.);
		vec3 fresh=mix(vec3(.938,.561,.278),vec3(.317,.607,1.72),turn);
		vec3 uplight=vec3(.126,.167,.268)*smoothstep(-.27,.77,r.y+.3*r.x);
		c=mix(c,iron,.256);
		if(shade==6){
			c=vec3(.019,.029,.056)*(.911+.216*rust)+.058*rim;
		}
		c+=uplight*(.262+.312*rim);
		c+=vec3(.346,.218,.114)*(.423+.214*rust+.317*stain)*bare*gleam*(.499+edge);
		c+=fresh*(.044+.114*edge+.102*gilded)*gleam*(.7*panel+1.171*second);
		c+=fresh*(.081+.172*gilded)*panel*gleam*(.442+.83*surge);
		c+=fresh*rim*(.381+.459*surge)*turn;
		if(shade==21){
			float age=fract(atan(metal.x,metal.y)/6.283185307+.039);
			float opening=smoothstep(age,age+.072,phase*1.08);
			c=mix(c,vec3(.487,.817,1.674)*(1.47+.13*rim),opening);
		}
		if(shade==12)c=mix(c,vec3(.831,.894,1.561)*1.68,turn);
	}
	if(terminal){
		vec3 dusk=vec3(.068,.045,.057)+vec3(.296,.258,.221)*iron;
		vec3 day=vec3(.063,.041,.052)+vec3(.82,.664,.472)*iron;
		c=mix(dusk,day,light)+.183*rim*vec3(1.,.612,.277);
		if(shade==21)c=vec3(.033,.022,.047)+vec3(.067,.036,.011)*rim;
		if(shade==12)c=mix(vec3(.328,.201,.177),vec3(.626,.264,.066),light);
	}
	ALBEDO=max(c,vec3(.0));
}
