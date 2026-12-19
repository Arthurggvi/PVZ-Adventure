// 从根向上收走色泽。白釉保留墨线、瞳孔、叶脉和正在动作的真实关节。
shader_type canvas_item;
render_mode unshaded;
uniform float release=-1.; // 负值为常驻釉层，非负值是剥离时在空气里的消散进度。
uniform float height=65.; // 这次受击实际可见的株高。
varying vec2 grain; // 植物从根部算起，脱离的印片沿用原生部件平面。
uniform float spent; // 损失的基速占比。
uniform float pulse; // 第一次脉冲的余晖。
varying float ink; // 传入的零件透明度。
void vertex() {
	ink = COLOR.a;
	grain=VERTEX;
}
void fragment() {
	vec4 art=texture(TEXTURE, UV);
	float mark = dot(art.rgb,vec3(.228,.641,.131));
	float silver = mix(.653,1.,smoothstep(.02,.52,mark));
	vec3 milk; // 板面留下的釉色或已经离体的银丝。
	float opacity; // 一张画布只绘制其中一种。
	if(release>=.0){
		float fiber=grain.x-.29*grain.y; // 画布上成束的纤维，疏密在一次抽离中保持一致。
		float curl=.517+.231*sin(fiber*.578+sin(grain.y*.138))+.149*sin(fiber*1.567)+.126*sin(fiber*3.172+.7); // 长短不一的丝线。
		float boundary=.51+.24*curl+.169*sin(.073*grain.y+.195*grain.x); // 明暗交替的断口。
		float edge=smoothstep(-.13,.0,boundary-release)*(1.-smoothstep(.0,.158,boundary-release)); // 釉质解离的一线高光。
		milk=mix(vec3(.695,.903,1.),vec3(1.,.851,.423),edge)*(.717+.248*silver+.183*curl);
		opacity=smoothstep(.0,.147,release)*(1.-smoothstep(.4,1.,release))*(.174+.296*curl+.421*edge)*smoothstep(-.057,.021,boundary-release);
	}else{
		// 根部最先封存。弧面、亮边和分光保持在同一个坐标系内，躯干缝和炮口不会各画一片。
		float edge=-grain.y+.106*grain.x+.0031*grain.x*grain.x+.643*sin(.397*grain.x); // 弧面相对竖直位置的修正。
		float level=height*(spent*1.126-.034-.118*pulse); // 第十层越过冠顶。
		float rim=edge-level; // 距离颜色分界的像素。
		float band=max(.827,fwidth(rim)); // 缩放时保留银线的亚像素宽度。
		float sealed=step(.999,spent)*(1.-pulse); // 完全停摆时也收走高过采样冠顶的配饰和举起的叶片。
		float locked=mix(smoothstep(-3.7,2.9,-rim),1.,sealed); // 白色琉璃从叶底向上漫过。
		float bone=smoothstep(.039,.527,mark); // 保留瞳孔和结构墨线。
		float pearl=.26+.74*pow(.5+.5*cos(dot(grain,vec2(.166,.089))+.7),3.); // 形体上的斜向天窗。
		float lacquer=pow(.5+.5*cos(dot(grain,vec2(.245,-.167))-.8),15.); // 冷光窄带。
		vec3 under=mix(vec3(.113,.181,.293),vec3(.761,.885,.995),smoothstep(.012,.599,mark)); // 仍在走时的冷釉。
		vec3 china=mix(vec3(.263,.308,.435),vec3(.882,.926,.973),bone); // 停摆后阴影比正面略冷。
		china+=vec3(.143,.109,.063)*pearl*(.318+.682*bone)+vec3(.129,.132,.166)*lacquer;
		china-=vec3(.069,.051,.012)*(.5-.5*cos(.284*grain.x+.249*grain.y))*bone;
		china=mix(china,vec3(1.,.986,.937),.522*smoothstep(.657,.991,mark));
		milk=mix(under,china,.41*spent+.59*locked);
		float seam=(1.-smoothstep(.271,1.31*band,abs(rim)))*(1.-smoothstep(.941,1.,spent)); // 鎏金分界到停摆时熄灭。
		float frost=exp(-abs(rim)*.355)*(.226+.771*pearl)*(1.-sealed); // 前沿细小的衍光。
		milk=mix(milk,vec3(1.,.841,.427),seam*(.71+.24*bone));
		milk+=vec3(1.,.683,.285)*(.217*frost+.367*seam)+pulse*vec3(.107,.186,.213);
		opacity=min(.991,.617*spent+.076+locked*(.463+.161*spent)+seam*.65+frost*.13+pulse*.271);
	}
	COLOR = vec4(milk,art.a*ink*opacity);
}
