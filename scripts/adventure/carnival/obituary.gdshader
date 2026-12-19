// 只有追悼会的印刷层褪色。灯泡、现场观众和主持人仍是彩色。
shader_type canvas_item;
render_mode unshaded;
void fragment(){
	float ink=dot(COLOR.rgb,vec3(0.299,0.587,0.114)); // 按亮度冲洗遗像，随后略微暖调。
	COLOR.rgb=vec3(ink)*vec3(1.01,0.99,0.98);
}
