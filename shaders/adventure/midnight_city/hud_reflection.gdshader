shader_type canvas_item;
render_mode unshaded;
uniform vec2 extent = vec2(400.0,87.0);
uniform vec4 ambient : source_color = vec4(0.68,0.77,0.91,1.0);
uniform float strength = 0.0;
void fragment() {
	vec2 p = UV * extent;
	float side = smoothstep(3.0,10.0,min(p.x,extent.x-p.x));
	float top = exp(-abs(p.y-2.3)*0.75);
	float bottom = exp(-abs(extent.y-p.y-2.8)*1.15);
	float sheen = top*0.72+bottom*0.23;
	// 保留原生卡栏及本关让景共同传入的透明度，反光与整条卡栏同步收淡。
	COLOR *= vec4(ambient.rgb,clamp(sheen*side*strength,0.0,0.36));
}
