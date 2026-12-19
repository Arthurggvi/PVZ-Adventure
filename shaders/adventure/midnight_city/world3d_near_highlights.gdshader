shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://shaders/adventure/midnight_city/world3d_radiance.gdshaderinc"

// The near lens receives a separate exposure-dependent point spread function.
// Extract light before tone mapping and preserve the coverage of thin lamps.
uniform sampler2D shutter_center : filter_nearest, repeat_disable;
uniform sampler2D shutter_before : filter_nearest, repeat_disable;
uniform sampler2D shutter_after : filter_nearest, repeat_disable;

vec3 bright_sample(sampler2D tex, vec2 uv){
    vec4 q=rad_sample_coverage(tex,uv);
    if(q.a<.0001){return vec3(0.);}
    vec3 c=q.rgb/q.a;
    float peak=max(c.r,max(c.g,c.b));
    // Soft knee, below clipping: black housing and ordinary dark metal
    // do not become emissive just because they are close to the lens.
    float k=smoothstep(.38,1.45,peak);
    return c*k*q.a;
}
vec3 gather_lamp(sampler2D tex,vec2 uv,vec2 d){
    vec3 c=bright_sample(tex,uv)*.30;
    c+=(bright_sample(tex,uv+vec2(d.x,d.y))+bright_sample(tex,uv+vec2(-d.x,d.y))+
        bright_sample(tex,uv+vec2(d.x,-d.y))+bright_sample(tex,uv-vec2(d.x,d.y)))*.175;
    return c;
}
void fragment(){
    // Input is full-resolution center plus the existing half-resolution
    // earlier/later exposures. No additional 3-D camera or scene render.
    vec2 d=vec2(1.35,1.35)/vec2(textureSize(shutter_center,0));
    vec3 c=gather_lamp(shutter_center,UV,d)*.56;
    c+=gather_lamp(shutter_before,UV,d)*.22;
    c+=gather_lamp(shutter_after,UV,d)*.22;
    COLOR=vec4(rad_encode(c),1.);
}
