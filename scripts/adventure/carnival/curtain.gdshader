// 手绞对开幕，边缘从下向上依次收拢，红幕上的金线随布料折叠。
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D velvet : source_color, filter_linear_mipmap, repeat_disable; // 整幅绒布，含下摆的金穗。
uniform float aperture; // 开度，0 合拢，1 收至两翼。
uniform float clock; // 导播秒数，随演出暂停。
void fragment() {
	float x = abs(UV.x-0.5)*2.0; // 从中缝到两翼的横向比值。
	float y = UV.y; // 幕顶到底沿的垂直比值。
	float gather = aperture*(0.82+0.24*smoothstep(0.0,0.95,y)) + 0.23*aperture*aperture; // 当前行的开口，底沿被拉得更远。
	float width = max(0.0001,1.0-gather); // 单侧剩余布宽，全开时避免除零。
	float u = (x-gather) / width; // 按实际宽度重新铺开纹样。
	float w = clamp(aperture*2.0,0.0,1.0); // 越接近全开，褶皱越深。
	float fold = sin(23.0*u+2.2*y + clock*0.62)*w; // 褶皱位移同时影响纹路和明暗。
	vec2 st = vec2(0.5 + sign(UV.x-0.5)*0.5*(u+0.009*fold),y*(1.0+0.016*fold+0.14*w*(1.0-u))); // 左右两扇分别压缩，靠开口一边上提。
	vec4 cloth = texture(velvet,st); // 原画绒布与金边的取样色。
	float lamp = clamp(1.3-length((UV - 0.5)*vec2(2.4,1.4)),0.55,1.17); // 暖光只落在中央，四角留暗。
	cloth.rgb *= lamp * (1.0+fold*0.22-0.27*w);
	cloth.rgb *= 0.65+0.35*smoothstep(0.0,0.043,u);
	float edge = smoothstep(gather-0.002,gather+0.002,x)*(1.0-smoothstep(0.996,1.0,st.y)); // 对开边与金穗边缘的透明度。
	COLOR = vec4(cloth.rgb, edge);
}
