// 井壁两节一组的对开窗。四组经过后，第二根肋柱占据第一根的位置。
// 相位由实际坠落距离给出。平台、羽片、角膜和釉面在同一世界坐标中接受折过铅条的天光。
uniform vec2 oculus; // 通行相位（弧度）、主窗进入光路的比例。

vec4 lancet(vec3 position){
	// 光从左后方斜穿过来。垂向波数是 2π / 47.32，环向有十三座窗。
	float slope=oculus.x-1.927-.132781*position.y+dot(position.xz,vec2(-.141,.194));
	float arch=oculus.x*.25+dot(position.xz,vec2(.376,.131));
	float rib=cos(arch);
	float jamb=smoothstep(-.13,.21,rib);
	float split=1.-.687*smoothstep(.887,1.,rib);
	float r=cos(slope-.186*(1.-rib));
	float light=smoothstep(.312,.822,r)*(.39+.61*jamb*split);
	float cord=smoothstep(.968,1.,r)*.54;
	float ledge=smoothstep(.318,.517,r)*(1.-smoothstep(.571,.784,r));
	float flux=(.216+.784*split)*(.606+.394*jamb)*(light+.206*ledge+cord);
	vec3 sky=mix(vec3(.347,.597,1.19),vec3(1.273,.898,.616),.5+.5*rib);
	return vec4(sky,flux*oculus.y);
}
