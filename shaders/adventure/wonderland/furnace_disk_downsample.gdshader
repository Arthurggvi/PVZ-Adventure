shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D full_disk:filter_linear,repeat_disable;
void fragment(){
    // A single bilinear sample averages 2x2 source texels at a 2:1 scale.
    // Keep the original packed color/alpha convention for every receiver.
    COLOR=texture(full_disk,UV);
}
