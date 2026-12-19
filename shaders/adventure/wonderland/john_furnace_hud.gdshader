shader_type canvas_item;
render_mode unshaded;
// 不读屏、不改动控件坐标；只合成边缘反射和非闪烁余辉。
uniform float event_age = -9.0;
uniform float flash = 0.0;
uniform float after_flash = 0.0;
uniform float failure = 0.0;
uniform float reduced = 0.0;
void fragment(){
    vec2 p=UV;
    float edge=exp(-p.x*23.0)+exp(-(1.0-p.x)*23.0)+exp(-p.y*32.0)+exp(-(1.0-p.y)*30.0);
    float sweep=dot(p-vec2(.55,.49),vec2(.454,.891));
    float band=exp(-.5*pow((sweep-event_age*.62)/.19,2.0));
    float residual=exp(-.5*pow((sweep-.05)/.32,2.0))*after_flash;
    float amount=clamp(edge*(flash*band*.20+residual*.085+failure*.016),0.0,mix(.23,.10,reduced));
    // 中央战斗信息始终无不透明遮挡。
    COLOR=vec4(mix(vec3(.94,.39,.13),vec3(1.0,.77,.45),clamp(flash,0.0,1.0)),amount);
}
