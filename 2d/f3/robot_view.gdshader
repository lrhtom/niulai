shader_type canvas_item;

// 机器人视角的滤镜（用户令 2026-09-03「一堆 ui + 滤镜 + 玩家身后建筑室的图片」）
//
// 盖在 wolf_pov.png 上面的一整块，把那张普通渲染图变成"从机器眼睛里看出去"：
//
//   色差    红蓝分离，越靠画面边缘越厉害 —— 廉价镜头的味道
//   扫描线  横向暗条 + 一道慢慢往下扫的亮带
//   噪点    每帧变，信号不干净
//   暗角    四角压暗，把注意力收到中间
//   染色    往青绿推，这是全工程界面的色系
//
// **为什么用 screen_texture 而不是直接采样那张图**：这样底下叠什么都吃这层滤镜，
// 以后在 POV 里加动的东西（扫描框、目标高亮）不用各自再实现一遍。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

// 色差强度（屏幕宽度的比例）。0 = 关掉。
uniform float aberr : hint_range(0.0, 0.01) = 0.0022;
// 扫描线：密度（条/屏）和深度
uniform float scan_lines : hint_range(50.0, 1200.0) = 620.0;
uniform float scan_depth : hint_range(0.0, 1.0) = 0.16;
// 那道往下扫的亮带：速度（屏/秒）和亮度
uniform float sweep_speed : hint_range(0.0, 2.0) = 0.22;
uniform float sweep_gain : hint_range(0.0, 1.0) = 0.10;
uniform float noise_amt : hint_range(0.0, 0.5) = 0.045;
uniform float vignette : hint_range(0.0, 2.0) = 0.85;
uniform vec3 tint = vec3(0.62, 1.0, 0.92);
// 整体亮度。机器视觉比人眼"曝得平"，所以默认提一点底子
uniform float lift : hint_range(0.0, 0.5) = 0.06;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	// 到画面中心的距离，色差和暗角都用它
	vec2 d = uv - vec2(0.5);
	float r = length(d) * 1.4142;

	// ---- 色差：红蓝往相反方向偏，偏移量随半径增大
	float off = aberr * r;
	vec3 col;
	col.r = texture(screen_tex, uv + d * off).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - d * off).b;

	// ---- 扫描线 + 往下扫的亮带
	float line = 0.5 + 0.5 * cos(uv.y * scan_lines * 6.28318);
	col *= 1.0 - scan_depth * line;
	float sweep = fract(uv.y - TIME * sweep_speed);
	// 只在很窄的一段里亮，pow 把它压成一条带
	col += sweep_gain * pow(1.0 - sweep, 24.0);

	// ---- 噪点：每帧换种子
	float n = hash(uv * vec2(1920.0, 1080.0) + fract(TIME) * 97.0);
	col += (n - 0.5) * noise_amt;

	// ---- 染色 + 提底 + 暗角
	col *= tint;
	col += lift;
	col *= 1.0 - vignette * r * r * 0.5;

	COLOR = vec4(col, 1.0);
}
