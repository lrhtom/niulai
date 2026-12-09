shader_type canvas_item;

// 梦境滤镜 —— **牛来妈的机内视觉**（用户令 2026-09-05
// 「之后是极其富有动态视角的机器人视觉」）
//
// 盖在整块画面上。底下是 B1 那 15 张全景 + 门按钮，全部一起吃这层。
//
// ## 跟 3F 那个机器人滤镜（2d/f3/robot_view.gdshader）是同一套语汇，但**是动的**
//
// 那一个是"墙上的机器在看"：扫描线、噪点、青绿染色 —— 静态、稳定、监控感。
// 这一个是"**你**是那台机器，而且你在动"：同样的电子语汇，但每一项都挂在
// 时间上，一刻不停：
//
//   镜头呼吸  整幅画面缓慢缩放 + 漂移。**这是"动态视角"的地基** ——
//             不是加特效，是"这画面不肯静下来"
//   桶形起伏  桶形畸变量本身在变，画面边缘像在轻轻鼓胀，读作镜头在对焦
//   撕裂      每隔几秒来一条横向错位带（信号丢帧），位置和宽度都随机
//   丢信号    整幅画面偶尔压暗 + 噪点炸开一瞬，机器"眨了一下"
//   滚动条    一道亮带从下往上扫（跟 3F 那条方向相反 —— 那是显示器刷新，
//             这是她自己的传感器在扫）
//   色差      随半径增大，而且**自己也在抖**
//   染色      青绿。跟 3F 同色系是有意的：全作里"机器在看"就是这个颜色
//
// **梦不需要另起一套颜色。** 上一版把它做成暖琥珀+洋红的"梦感"滤镜，
// 那读起来是"回忆/柔焦"，跟"你现在是一台两米高的机器"正相反。
//
// ## 为什么用 screen_texture
//
// 跟 robot_view 同一个理由：底下叠什么都吃这层滤镜，以后在梦里加动的东西
// （保安的剪影、抓人的提示）不用各自再实现一遍。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

// ---- 动态视角（这张滤镜的主角）
// 呼吸：缩放幅度（画面比例）和周期（秒）
uniform float breath_amt : hint_range(0.0, 0.10) = 0.022;
uniform float breath_sec : hint_range(1.0, 20.0) = 4.5;
// 漂移：横向/纵向摆动幅度（画面比例）。跟呼吸差相位，合成一条扁椭圆轨迹。
uniform float drift_amt : hint_range(0.0, 0.05) = 0.009;
// 桶形畸变的**基准量和起伏量**。正数 = 桶形（边缘往外鼓）。
uniform float barrel : hint_range(-0.3, 0.3) = 0.085;
uniform float barrel_wob : hint_range(0.0, 1.0) = 0.35;

// ---- 撕裂 / 丢信号
// 每秒大约几次撕裂；带子最大高度（画面比例）；最大横向错位（画面比例）
uniform float tear_rate : hint_range(0.0, 4.0) = 1.1;
uniform float tear_band : hint_range(0.0, 0.3) = 0.09;
uniform float tear_shift : hint_range(0.0, 0.1) = 0.028;
// 丢信号：每秒大约几次；最狠时压暗到多少
uniform float glitch_rate : hint_range(0.0, 2.0) = 0.35;
uniform float glitch_dark : hint_range(0.0, 1.0) = 0.45;

// ---- 电子质感
uniform float aberr : hint_range(0.0, 0.02) = 0.0038;
uniform float scan_lines : hint_range(50.0, 1600.0) = 780.0;
uniform float scan_depth : hint_range(0.0, 1.0) = 0.13;
uniform float sweep_speed : hint_range(0.0, 2.0) = 0.30;
uniform float sweep_gain : hint_range(0.0, 1.0) = 0.13;
uniform float noise_amt : hint_range(0.0, 0.5) = 0.055;
uniform float vignette : hint_range(0.0, 2.0) = 0.95;
uniform vec3 tint = vec3(0.66, 1.0, 0.94);
uniform float lift : hint_range(0.0, 0.5) = 0.05;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// 一维随机：拿来给"第 n 次撕裂"取参数。同一个 n 永远给同一组数，
// 所以一条撕裂带在它存在的那几帧里是稳定的，不会自己抽搐。
float hash1(float n) {
	return fract(sin(n * 78.233) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float t = TIME;
	float th = t * 6.28318 / breath_sec;

	// ---- 呼吸 + 漂移。绕**中心**缩放：先减 0.5 再乘再加回去，
	// 直接乘 uv 会把画面往左上角拉，看着像整幅图在滑走而不是在呼吸。
	float k = 1.0 + breath_amt * sin(th);
	vec2 c = uv - vec2(0.5);
	c *= k;
	c.x += drift_amt * sin(th * 0.87 + 1.5708);
	c.y += drift_amt * 0.6 * sin(th * 0.53);

	// ---- 桶形畸变，量本身在起伏（"镜头在对焦"）
	float r2 = dot(c, c);
	float bk = barrel * (1.0 + barrel_wob * sin(th * 0.61));
	c *= 1.0 + bk * r2;
	uv = c + vec2(0.5);

	// ---- 撕裂：把时间切成一段一段，每段一条带子。
	// 用 floor(t * rate) 当段号，段号进 hash1 取这一条的位置/高度/错位量。
	float seg = floor(t * tear_rate);
	float life = fract(t * tear_rate);
	// 只在一段的前 22% 里显形 —— 撕裂是"闪一下"，常驻就成了画面裂了
	if (life < 0.22) {
		float ty = hash1(seg * 1.7);
		float thh = tear_band * (0.25 + 0.75 * hash1(seg * 3.1));
		if (abs(uv.y - ty) < thh) {
			float dir = hash1(seg * 5.3) > 0.5 ? 1.0 : -1.0;
			uv.x += dir * tear_shift * (1.0 - life / 0.22);
		}
	}

	vec2 d = uv - vec2(0.5);
	float r = length(d) * 1.4142;

	// ---- 色差：偏移量随半径增大，再叠一层抖动
	float off = aberr * r * (1.0 + 0.5 * sin(t * 3.7));
	vec3 col;
	col.r = texture(screen_tex, uv + d * off).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - d * off).b;

	// ---- 扫描线 + 一道**从下往上**扫的亮带
	float line = 0.5 + 0.5 * cos(uv.y * scan_lines * 6.28318);
	col *= 1.0 - scan_depth * line;
	float sweep = fract(uv.y + t * sweep_speed);
	col += sweep_gain * pow(1.0 - sweep, 24.0);

	// ---- 丢信号：整幅压暗 + 噪点炸开，很短
	float gseg = floor(t * glitch_rate);
	float glife = fract(t * glitch_rate);
	float gh = hash1(gseg * 9.1);
	float glitch = (gh > 0.62 && glife < 0.10) ? (1.0 - glife / 0.10) : 0.0;

	// ---- 噪点：每帧换种子，丢信号时翻几倍
	float n = hash(uv * vec2(1920.0, 1080.0) + fract(t) * 97.0);
	col += (n - 0.5) * (noise_amt + glitch * 0.35);
	col *= 1.0 - glitch_dark * glitch;

	// ---- 染色 + 提底 + 暗角
	col *= tint;
	col += lift;
	col *= 1.0 - vignette * r * r * 0.5;

	COLOR = vec4(col, 1.0);
}
