shader_type canvas_item;
render_mode unshaded;

// 牛来 OS 桌面的**动态壁纸**（用户令 2026-09-12：「全加」—— 给全项目的静态画面
// 加动态背景；这一处是 OS 桌面那五张海报之外的第六个选项）。
//
// 设定上牛来 OS 是**一家 AI 公司的内部操作系统**，所以这张壁纸画的是
// 「机器在正常运转」：很慢的数据列往下淌、一条扫描带每十几秒扫过一遍、
// 底下铺一层几乎看不见的网格。
//
// ## 跟 `2d/boss/codespace.gdshader` 是两码事，别把那一张搬过来
//
// 那一张是 boss 战值班室的「扭曲的代码空间」—— 域扭曲、字流乱窜、每列有个
// 亮头扫过去，基调是**恐怖**。这一张是玩家自己电脑的桌面，上面还要摞着
// 能拖能叠的窗口，要求正相反：
//
//     codespace          这一张
//     域扭曲三层正弦     一点不扭（机器没出毛病）
//     字流 2.2 行/秒     0.35~0.9 行/秒，慢一个数量级
//     亮度峰值顶到 1.0   峰值 0.22，最亮处也压在窗体面色附近
//     整屏闪白          没有任何闪
//
// **不画伪字形**（codespace 那种 3x5 点阵）：字是有信息量的东西，眼睛会去读，
// 桌面背景一读就抢戏。这儿只有短横杠 —— 认得出"有数据在走"，但读不出内容。
//
// ## 亮度上限是按「窗口里的字还看得清」定的
//
// 最亮的那一格 = ink x 0.22 ≈ (0.13, 0.18, 0.18)，比窗体面 C_FACE
// (0.043, 0.063, 0.075) 亮三倍，但仍远低于窗里的正文色 C_INK。
// 而且只有约 14% 的格子有东西，整屏平均亮度比任何一张海报都低。
//
// ## 视差：**位移由脚本喂进来，shader 自己不读鼠标**
//
// `par` 是 UV 单位的位移，`os_wall_live.gd` 按鼠标算好、平滑过再喂。
// 网格只吃 0.35 倍、数据列吃满 1.0 倍 —— 两层挪得不一样快，才有纵深。

// 底色：上浅下深。取的是 os_ui.gd 的 C_FACE / C_WELL 那两档
uniform vec3 bg_hi = vec3(0.043, 0.063, 0.075);
uniform vec3 bg_lo = vec3(0.016, 0.024, 0.030);
// 主色 = os_ui.C_INK（青蓝，界面正文色）
uniform vec3 ink = vec3(0.588, 0.804, 0.824);
// 点色 = os_ui.C_KEY（琥珀，界面重点色）。只给极少数几列用
uniform vec3 accent = vec3(0.910, 0.659, 0.361);
// 这块矩形的宽高比。列才不会被拉扁（桌面 2560x1600 和设置页那格 384x240 都是 1.6）
uniform float aspect = 1.6;
// 视差位移（UV 单位）。幅度很小，见 os_wall_live.gd 的 PAR_MAX
uniform vec2 par = vec2(0.0);
// 横向多少列
uniform float density : hint_range(8.0, 60.0) = 30.0;
// 整体快慢
uniform float speed : hint_range(0.0, 4.0) = 1.0;
// 数据列的亮度倍率
uniform float gain : hint_range(0.0, 2.0) = 1.0;
// 网格有多明显
uniform float grid_a : hint_range(0.0, 0.3) = 0.05;
// 扫描带几秒扫一趟
uniform float scan_period : hint_range(2.0, 60.0) = 13.0;
uniform float vign : hint_range(0.0, 2.0) = 0.55;

float h11(float n) {
	return fract(sin(n * 78.233) * 43758.5453);
}

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	float t = TIME * speed;

	// ---- 底：竖直渐变 + 正中偏上一团很淡的光（像屏幕自己在发光）
	vec3 c = mix(bg_hi, bg_lo, smoothstep(0.0, 1.0, uv.y));
	vec2 d0 = (uv - vec2(0.5, 0.42)) * vec2(aspect, 1.0);
	c += ink * 0.030 * (1.0 - smoothstep(0.0, 0.75, length(d0)));

	// ---- 网格：视差最浅的一层（0.35 倍），几乎看不见，只是让平面有个"底"
	vec2 gp = (uv + par * 0.35) * vec2(aspect * 16.0, 16.0);
	vec2 gd = 0.5 - abs(fract(gp) - 0.5);          // 到最近一条格线的距离
	float g = max(smoothstep(0.015, 0.0, gd.x), smoothstep(0.015, 0.0, gd.y));
	c += ink * grid_a * g;

	// ---- 数据列：一列一列往下淌的短横杠
	vec2 p = vec2(uv.x * aspect, uv.y) + par;
	float col = floor(p.x * density);
	float cs = h11(col);
	float sp = 0.35 + 0.55 * cs;                   // 每列自己的速度。**都很慢**
	float rows = density * 0.55;                   // 格子比列宽高一点
	float y = p.y * rows + t * sp + cs * 53.0;
	float row = floor(y);
	vec2 cell = vec2(fract(p.x * density), fract(y));

	// 大多数格子是空的 —— 0.86 这条线定的是"整屏有多满"，调高就更空
	float on = step(0.86, h21(vec2(col, row)));
	// 一小段短横杠：横向占 0.18~0.55，纵向中间薄薄一条
	float dash = step(0.18, cell.x) * step(cell.x, 0.55)
			* smoothstep(0.22, 0.12, abs(cell.y - 0.5));
	float b = on * dash * (0.45 + 0.55 * h21(vec2(col, row + 7.0)));

	// 每列有一团很慢的亮区往下走（一包数据经过）。**不是 codespace 那种亮头**：
	// 那个是 0.06 宽的硬边，这个是 0.35 宽的软坡，扫过去看不出"有条线"
	float head = fract(t * sp * 0.06 + cs);
	float dh = abs(fract(uv.y - head + 0.5) - 0.5);
	b *= 0.25 + 0.95 * smoothstep(0.35, 0.0, dh);

	// 极少数列走琥珀色 —— 全青蓝会死板，但多了就花
	vec3 c_ink = mix(ink, accent, step(0.93, h11(col + 19.0)));
	c += c_ink * b * 0.22 * gain;

	// ---- 扫描带：十几秒一趟，淡到"注意到了才看得见"
	float s = fract(t / scan_period);
	c += ink * 0.045 * smoothstep(0.10, 0.0, abs(uv.y - s));

	// ---- 暗角。四角压下去，桌面图标和窗口才浮得起来
	vec2 vd = uv - vec2(0.5);
	c *= 1.0 - vign * dot(vd, vd) * 1.1;

	COLOR = vec4(c, 1.0);
}
