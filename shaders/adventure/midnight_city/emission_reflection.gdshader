// 独立发光通道的路面倒影；各Sprite的pivot/横向移动直接从对应楼体复制。
shader_type canvas_item;
render_mode unshaded, blend_add;
// 原始地面镜像轴，所有楼脚使用同一条路缘。
uniform float reflection_axis_y = 390.0;
// 路面实际前进距离，雨水斑驳随地面移动。
uniform float travel_pixels = 0.0;
// 环境表现时钟，暂停时不再前进。
uniform float flow_time = 0.0;
// 同路面材质的线性湿度图，不采任何建筑底色。
uniform sampler2D wetness_texture : filter_linear_mipmap, repeat_enable;
// 反射强度仅影响发光信号，不提取整栋楼的亮面。
uniform float intensity = 0.42;
// 世界坐标用于地面湿度与距离衰减。
varying vec2 world_position;
void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX,0.0,1.0)).xy;
}
void fragment() {
    // 镜像由Sprite负Y缩放完成，采样只增加很窄的水面扰动。
    float depth = world_position.y-reflection_axis_y;
    float distortion = sin(world_position.y*.32+flow_time*.9)*1.3
        + sin(world_position.y*.081-flow_time*.28)*1.8;
    vec2 offset = vec2(distortion,0.0)*TEXTURE_PIXEL_SIZE;
    vec4 light = texture(TEXTURE,UV+offset)*.42
        +texture(TEXTURE,UV+offset+vec2(2.5,0.0)*TEXTURE_PIXEL_SIZE)*.29
        +texture(TEXTURE,UV+offset-vec2(2.5,0.0)*TEXTURE_PIXEL_SIZE)*.29;
    // 湿块只控制真实发光的显现，不产生任何无源紫色地面。
    float projection = mix(.375,1.0,clamp(depth/410.0,0.0,1.0));
    vec2 ground = vec2((world_position.x-710.6667)/projection-travel_pixels,depth*2.0/projection);
    float wet = texture(wetness_texture,ground/vec2(520.0,410.0)).r;
    float breakup = mix(.24,.94,wet)*(.64+.36*sin(world_position.y*1.7+flow_time*.15));
    float falloff = exp(-max(depth,0.0)/220.0)*smoothstep(0.0,8.0,depth);
    COLOR = vec4(light.rgb,light.a*intensity*breakup*falloff*step(0.0,depth));
}
