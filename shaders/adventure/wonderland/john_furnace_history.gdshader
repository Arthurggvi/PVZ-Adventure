shader_type canvas_item;
render_mode unshaded, blend_disabled;
// 远近两层垂直打包。R/G 为独立快慢曝光储存，B 仅当前点光源。
uniform sampler2D previous_frame : filter_linear, repeat_disable;
uniform sampler2D deposit_frame : filter_linear, repeat_disable;
uniform float interval = 0.033333;
uniform bool reset_history = true;
float sq(float x){return x*x;}
void fragment(){
    vec3 e=texture(deposit_frame,UV).rgb;
    vec2 h=reset_history?vec2(0.0):texture(previous_frame,UV).rg;
    COLOR=vec4(min(vec2(1.0),h*exp(-interval/vec2(0.073,0.235))+e.rg),e.b,1.0);
}
