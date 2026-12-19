// 镜面相机穿过近处的立体树枝后才看到远处林冠；镜头随溪流移动。
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/adventure/sunlit_stream/current.gdshaderinc"
varying vec2 bank; // 沿岸固定的植被坐标。

void vertex() {
	bank=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
void fragment() {
	vec2 p = vec2(bank.x+travel,bank.y); // 冠层底部采样。
	vec2 uv = p*vec2(.061,.070)+vec2(.41,.942); // 世界坐标到远树冠材质的取样位置。
	uv.y += cos(p.x*.43+p.y*.19)*.105+sin(.41*seconds+p.x*2.1)*.004;
	uv.x += sin(p.y*1.79-seconds*.31)*.0065;
	vec3 leaves = texture(wood,fold(uv),.28).rgb; // 天空与远枝透过叶隙的环境色。
	vec3 noon = leaves*vec3(1.14,1.05,1.03)+vec3(.018,.04,.02); // 枝间的日间天顶色。
	float gap = smoothstep(.087,.698,leaves.b+.043*leaves.r); // 蓝通道区分天和林叶。
	float sea = smoothstep(.16,.92,leaves.g+.21*leaves.r); // 树叶的白昼固有亮度。
	float cloud = sin(.81*p.x+.44*p.y-seconds*.18)+.53*sin(.76*p.y-1.56*p.x+.071*seconds); // 平流经过的云隙。
	vec3 fringe = textureLod(wood,fold(uv*.84+vec2(.0025,-.004)*seconds),5.).bgr; // 远处雾带里的非均匀散射。
	float silver = smoothstep(-.7,1.35,cloud+.72*fringe.x); // 亮云边沿会在波浪中拉长。
	vec3 veil = mix(vec3(.337,.554,.654),vec3(.821,.89,.937),silver); // 天空并未被厚云完全遮死。
	vec3 grey = mix(leaves*vec3(.62,.74,.81)+vec3(.019,.067,.077),veil,gap); // 薄云之下，树冠只受冷色漫射。
	float rim = smoothstep(.34,.86,leaves.r)*(.33+.67*sea); // 将夕光留在原本向阳的叶缘。
	float patch = smoothstep(.073,.94,fringe.g-.29*fringe.x+.063*cloud); // 天际仍有斜晖漏入。
	vec3 crown = vec3(.018,.038,.088)+sea*vec3(.049,.156,.149)+leaves*vec3(.067,.125,.192); // 蓝紫树影。
	crown += rim*vec3(.479,.292,.19)*(.22+.78*patch); // 几处杏色透光。
	vec3 dusk = mix(vec3(.159,.294,.76),vec3(.442,.769,1.05),silver); // 日落后水里最后一片天光。
	dusk = mix(dusk,vec3(.946,.602,.617),patch*.67*silver);
	dusk = mix(dusk,vec3(.396,.478,.693),weather.x*.82);
	ALBEDO = mix(mix(noon,grey,weather.x),mix(crown,dusk,gap),weather.y);
}
