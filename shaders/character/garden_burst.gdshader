shader_type particles;
render_mode disable_velocity;

// 由原 GPUParticles2D 控制发射、时钟与回收。只合并扬土、涌潮和孢子爆散的三套固定运动。
// 0 扬土、1 大喷菇、2 爆散。外观曲线依次为透明度、速度上限、缩放。径向曲线只供大喷菇使用。
// 固定的正交轴和重力与原场景一致。收到零重力时使用引擎用于方向计算的微小负值。
uniform int style : hint_enum("扬土", "喷雾", "爆散") = 0;
// 相对中心方向的半角，单位为度。
uniform float angle_degrees = 45.;
// 初速度范围，单位为像素每秒。喷雾前缘与 AdventureFumeRange 共用上限。
uniform vec2 initial_speed = vec2(50., 66.);
// 喷雾径向速度，负数表示向中心收拢。
uniform vec2 radial_speed = vec2(-88., 100.);
// 竖直加速度，单位为像素每平方秒。
uniform float gravity_y = 98.;
// 扬土发射盒的半径和固定大小，单位为像素和贴图倍率。
uniform vec3 soil_extent = vec3(20., 1., 1.);
uniform float soil_scale = .5;
// 随归一化寿命变化的原始透明度、限速或大小曲线。
uniform sampler2D envelope : repeat_disable;
// 喷雾随归一化寿命变化的径向速度倍率。
uniform sampler2D radial_gain : repeat_disable;
// 保留引擎生成的半圈常量精度。
const float HALF_TURN = 3.14159;

// Godot 4.7 的粒子种子。与战局随机数流无关。
uint particle_key(uint k) {
    // 两轮散列混合粒子编号和初始种子。
    for (int i = 0; i < 2; i++) { k = (k^(k>>16u))*73244475u; }
    return k^(k>>16u);
}
// 复现原材质在每个取样点使用的确定性随机序列。
float sample_key(inout int k) {
    if (k == 0) { k = 305420679; }
    // 用商拆分乘法，避免整型乘法溢出。
    int block = k/127773;
    k = (k-block*127773)*16807-block*2836;
    if (k < 0) { k += 2147483647; }
    return float(k & 65535)/65535.0;
}

// 首次发射及每次重生都沿用原节点的编号、发射比例和世界变换。
void start() {
    // 仅在生成时取一次种子，重启仍由原节点决定起始序号。
    int k = int(particle_key(RANDOM_SEED+NUMBER+1u));
    // 原材质依次初始化五项外观、六项运动和四项受力参数，再判断发射比例。
    // 扬土图集的随机初始帧。
    float offset = 0.;
    // 初速度在给定区间内的插值系数。
    float speed = 0.;
    // 径向速度在给定区间内的插值系数。
    float radial = 0.;
    // 发射比例抽样值，喷雾中心的方位也由这一项决定。
    float cycle = 0.;
    // 序号对应原材质初始化时的抽样位置。
    for (int i = 1; i <= 16; i++) {
        // 保持三种材质各自的采样顺序。
        float u = sample_key(k);
        if (i == 4) { offset = u; }
        if (i == 8) { speed = u; }
        if (i == 10) { radial = u; }
        if (i == 16) { cycle = u; }
    }
    if (cycle > AMOUNT_RATIO) { ACTIVE = false; }
    CUSTOM = vec4(0., 0., style == 0 ? offset : 0., 1.);
    // 盒内随机位置或点状发射源。
    vec3 origin = vec3(0.);
    // 变换到世界坐标前的初速度。
    vec3 impulse;
    if (style == 2) {
        // 三维喷散沿正 Y 轴，保留球面投影，不能把离面速度挪到画布平面。
        // 水平转角，单位为弧度。
        float yaw = (sample_key(k)*2.-1.)*(angle_degrees*(HALF_TURN/180.));
        // 俯仰转角，单位为弧度。
        float pitch = (sample_key(k)*2.-1.)*(angle_degrees*(HALF_TURN/180.));
        // 按原扩散投影修正球面极点附近的速度。
        float z = cos(pitch)/max(.0001, sqrt(abs(cos(pitch))));
        impulse = normalize(vec3(-sin(pitch), cos(yaw)*z, sin(yaw)*z))*mix(initial_speed.x, initial_speed.y, speed);
    } else {
        if (style == 0) {
            origin.x = (sample_key(k)*2.-1.)*soil_extent.x;
            origin.y = (sample_key(k)*2.-1.)*soil_extent.y;
            origin.z = (sample_key(k)*2.-1.)*soil_extent.z;
        }
        // 平面发射的角度范围。
        float spread = angle_degrees;
        // 相对默认正 X 轴的方向，扬土转向正上方。
        float angle = (sample_key(k)*2.-1.)*(spread*(HALF_TURN/180.));
        if (style == 0) { angle -= .5*HALF_TURN; }
        impulse = vec3(cos(angle), sin(angle), 0.)*mix(initial_speed.x, initial_speed.y, speed);
    }
    TRANSFORM = EMISSION_TRANSFORM;
    TRANSFORM[3] = EMISSION_TRANSFORM*vec4(origin, 1.);
    // 关闭离面运动的喷雾用空闲的 Z 分量保存中心处方位，W 保存初始径向速度。
    USERDATA1 = vec4((EMISSION_TRANSFORM*vec4(impulse, 0.)).xyz, mix(radial_speed.x, radial_speed.y, radial));
    if (style != 2) {
        TRANSFORM[3].z = 0.;
        USERDATA1.z = style == 1 ? (cycle*2.-1.)*(360.*(HALF_TURN/180.)) : 0.;
    }
    COLOR = vec4(1.);
}

// 固定步长内先处理速度限制，再更新位置、大小和颜色。
void process() {
    // 归一化寿命，暂停及倍速由引擎粒子时钟统一推进。
    float age = mix(CUSTOM.y+DELTA/LIFETIME, 1., INTERPOLATE_TO_END);
    CUSTOM.y = age;
    if (age > CUSTOM.w) { ACTIVE = false; }
    USERDATA1.y += gravity_y*DELTA;
    // 本次固定步长实际使用的速度。
    vec3 velocity;
    // 相对贴图原尺寸的倍数。
    float size = 1.;
    if (style == 1) {
        // 喷雾起点的径向分量沿原随机方位，回吸不能越过发射点。
        // 相对发射点的径向速度分量。
        vec3 radial = vec3(0.);
        if (DELTA >= .001) {
            // 粒子相对当前发射点的偏移。
            vec3 delta = TRANSFORM[3].xyz-EMISSION_TRANSFORM[3].xyz;
            // 当前时刻的径向增益。
            float gain = texture(radial_gain, vec2(age)).r;
            // 离发射点的距离，单位为像素。
            float reach = length(delta);
            radial = reach > .01 ? normalize(delta)*gain*USERDATA1.w : vec3(cos(USERDATA1.z), sin(USERDATA1.z), 0.)*USERDATA1.w;
            if (gain*USERDATA1.w < 0.) {
                radial = normalize(radial)*min(abs(gain*USERDATA1.w), reach/DELTA);
            }
        }
        velocity = vec3(USERDATA1.xy, 0.)+radial;
        // 合成后的速率用于限制速度大小，保留方向。
        float speed = length(velocity);
        if (speed > .001) {
            velocity = normalize(velocity)*min(speed, abs(texture(envelope, vec2(age)).r));
        }
        // 每三颗保留一颗匀速推进的前缘，其余仍随机聚散。只调整水平速度，保留烟雾的上下扰动。
        float front = initial_speed.y;
        velocity.x = NUMBER % 3u == 0u ? sign(USERDATA1.x)*front : clamp(velocity.x, -front, front);
        velocity.z = 0.;
    } else {
        velocity = USERDATA1.xyz;
        size = style == 0 ? soil_scale : max(.001, abs(texture(envelope, vec2(age)).r));
    }
    VELOCITY = velocity;
    TRANSFORM[3].xyz += velocity*DELTA;
    if (style == 2) {
        TRANSFORM[0].xyz = normalize(TRANSFORM[0].xyz)*size;
        TRANSFORM[1].xyz = normalize(TRANSFORM[1].xyz)*size;
        TRANSFORM[2].xyz = normalize(TRANSFORM[2].xyz)*size;
    } else {
        TRANSFORM[0] = vec4(size, 0., 0., 0.);
        TRANSFORM[1] = vec4(0., size, 0., 0.);
        TRANSFORM[2] = vec4(0., 0., size, 0.);
        TRANSFORM[3].z = 0.;
    }
    // 原材质在零色偏下也有千分之一的红绿通道偏差。保留该矩阵作用于白色的结果。
    const vec3 tint = vec3(1., 1., 0.)+(vec3(.299, .587, .114)+vec3(-.300, -.588, .886));
    COLOR = vec4(tint, style == 0 ? texture(envelope, vec2(age)).r : 1.);
}
