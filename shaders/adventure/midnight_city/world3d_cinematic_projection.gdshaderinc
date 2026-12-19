#ifndef MIDNIGHT_CINEMATIC_PROJECTION
#define MIDNIGHT_CINEMATIC_PROJECTION
#ifndef CITY_SCENE_LIGHTS
uniform sampler2D projection_data : filter_nearest, repeat_disable;
#endif
const float BOARD_FOCAL = 3100.0; // 棋盘镜头的逻辑像素焦距。
const float CITY_SENSOR_SHIFT = 180.0; // 远景光心位于逻辑画面 Y=220，比画面中心高 180 像素。
bool main_lens(vec3 camera){
    return abs(camera.y-43.0)<.05 && abs(camera.z)<.05;
}
// 材质已绑定场景灯表时，顶点投影和片元照明共用一个纹理单元。
#ifdef CITY_SCENE_LIGHTS
vec4 urban_lens(){return light_data(6,7);}
#else
vec4 urban_lens(){return texelFetch(projection_data,ivec2(6,7),0);}
#endif
bool reflected_lens(vec3 camera){
    return camera.y < -42.9 && abs(camera.z)<.1;
}
float projection_weight(vec3 p){return smoothstep(63.2,100.0,-p.z);}
vec3 optical_eye(vec3 p,vec3 camera){
    if(!main_lens(camera)&&!reflected_lens(camera)){return camera;}
    vec4 lens=urban_lens();
    float sign_y=reflected_lens(camera)?-1.0:1.0;
    return mix(camera,vec3(0,lens.x*sign_y,lens.y),projection_weight(p));
}
vec4 cinematic_position(vec3 p,mat4 view,mat4 proj,vec3 camera){
    vec4 near_clip=proj*view*vec4(p,1.0);
    bool mirror=reflected_lens(camera);
    if((!main_lens(camera)&&!mirror)||p.z>=-63.2){return near_clip;}
    vec4 lens=urban_lens();
    // Project the real reflected point through the SAME hybrid lens.
    // A single mirror buffer shares near/far depth and visibility.
    vec3 projected_point=p;
    if(mirror){projected_point.y=-projected_point.y;}
    vec3 q=projected_point-vec3(0,lens.x,lens.y);
    float t=lens.w;
    float d=q.y*sin(t)-q.z*cos(t);
    float v=q.y*cos(t)+q.z*sin(t);
    float w=d*BOARD_FOCAL/lens.z;
    // w is already normalized from the city to the board focal length.
    // Scaling v by the same ratio a second time stretches the city
    // vertically and violates the analytic curb and screen registration.
    float up=v+CITY_SENSOR_SHIFT*w/BOARD_FOCAL;
    if(mirror){up=-up;}
    vec4 far_clip=proj*vec4(p.x,up,-w,1.0);
    return mix(near_clip,far_clip,projection_weight(p));
}
#endif
