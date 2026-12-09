shader_type canvas_item;
render_mode unshaded;

// agent 牛来 boss 战 —— **扭曲的代码空间**（用户令 2026-09-11
// 「保安室是扭曲的代码空间」）
//
// 值班室的背景和监控里每一间"房"都是它，一套 uniform 换着喂：
//   · 值班室  seed=0、density 低、warp 跟着小时涨 —— 越到后半夜空间越弯
//   · 监控房  seed=房间编号、accent=人格的颜色 —— 每间屋的字流不一样、每个人格一个色
//
// 画的是一列一列往下淌的伪字形（3x5 点阵，哈希出来的，不是任何一种真字），
// 整个坐标场先过一遍正弦域扭曲（"扭曲"就是这一步）。
// 字形用的是 term5x7 那套点阵语言 —— 这游戏里"机器在看"的东西都长这样。
//
// **不要拿真字（screen_texture 里的 Label）来做**：那得先摆几百个 Label，
// 而且它们会被 tr() 翻译 —— 代码空间里的字不该有语言。

// 每一处不一样的种子（房间编号 / 0 = 值班室）
uniform float seed = 0.0;
// 域扭曲幅度 0..1。值班室按小时喂：0 点 0.25，5 点 1.0
uniform float warp : hint_range(0.0, 1.5) = 0.4;
// 字流速度倍率
uniform float speed : hint_range(0.0, 4.0) = 1.0;
// 横向多少列
uniform float density : hint_range(10.0, 120.0) = 44.0;
// 字的主色（青绿 = 全作"机器在看"那个色）/ 点色（人格色）/ 底色
uniform vec3 ink = vec3(0.502, 0.941, 0.847);
uniform vec3 accent = vec3(0.910, 0.659, 0.361);
uniform vec3 bg = vec3(0.012, 0.030, 0.036);
// 整体亮度
uniform float gain : hint_range(0.0, 2.0) = 1.0;
// 切人格那一下整屏闪白，由脚本喂进来再衰减
uniform float flash : hint_range(0.0, 1.0) = 0.0;
// 暗角
uniform float vignette : hint_range(0.0, 2.0) = 0.9;
// 这块矩形的宽高比（列才不会被拉扁）
uniform float aspect = 1.6;
// **叠层模式**（2026-09-11 用户令「场景使用 blender3d 渲染」之后）：底图换成 Blender 渲的图，
// 这层只剩字流本身、底色透明 —— overlay=1 时输出的 alpha = 字的亮度 x alpha_mul，黑的地方全透
uniform float overlay = 0.0;
uniform float alpha_mul : hint_range(0.0, 1.0) = 0.45;

float h11(float n) {
	return fract(sin(n * 127.1 + seed * 17.7) * 43758.5453);
}

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 13.1) * 43758.5453);
}

// 一格里的伪字形：3x5 点阵，每一位由 (格子, id) 哈希决定
float glyph(vec2 cell_uv, float id) {
	vec2 g = (cell_uv - vec2(0.16, 0.10)) / vec2(0.68, 0.80);
	if (g.x < 0.0 || g.x >= 1.0 || g.y < 0.0 || g.y >= 1.0) {
		return 0.0;
	}
	vec2 gi = floor(g * vec2(3.0, 5.0));
	return step(0.5, h21(gi + vec2(id * 7.3, id * 3.9)));
}

void fragment() {
	vec2 uv = UV;
	vec2 p = vec2(uv.x * aspect, uv.y);
	float t = TIME * speed;

	// ---- 域扭曲：三层正弦，幅度全跟 warp 走。这一步就是"扭曲"本身
	float w = warp;
	p.x += w * 0.070 * sin(p.y * 5.0 + t * 0.70 + seed);
	p.y += w * 0.055 * sin(p.x * 4.3 - t * 0.45 + seed * 2.0);
	p.x += w * 0.028 * sin(p.y * 21.0 + t * 2.3);
	p.y += w * 0.020 * sin(p.x * 17.0 + t * 1.7 + 1.3);

	// ---- 一列一列的字流。每列自己的速度和相位
	float col = floor(p.x * density);
	float cs = h11(col);
	float sp = 0.5 + 1.6 * cs;
	float cell_h = density * 0.62;               // 格子比列宽高一点（字是竖长的）
	float y = p.y * cell_h + t * sp * 2.2 + cs * 97.0;
	float row = floor(y);
	vec2 cell = vec2(fract(p.x * density), fract(y));
	float id = h21(vec2(col, row));
	// 偶尔换一个字：按格子自己的节拍
	float tick = floor(t * (0.6 + 2.4 * h21(vec2(col + 3.0, row))));
	float g = glyph(cell, id + tick * 0.013);

	// 亮度：大多数格子很暗，少数亮，亮的那些还在呼吸
	float b = pow(h21(vec2(col, row + 11.0)), 3.2);
	b *= 0.30 + 0.70 * (0.5 + 0.5 * sin(t * 2.6 + id * 21.0));
	// 每列有一个"头"扫过去，扫到的格子提亮一下
	float head = fract(t * sp * 0.13 + cs);
	float dh = abs(fract(uv.y - head + 0.5) - 0.5);
	b += 0.55 * smoothstep(0.06, 0.0, dh);

	// 主色 / 点色：一小部分列用人格色
	vec3 c_ink = mix(ink, accent, step(0.82, h11(col + 41.0)));
	vec3 col_out = bg + c_ink * g * b * gain;
	// 格子背后一层很淡的底光，让"有字"的地方跟纯黑分得开
	col_out += c_ink * 0.035 * (1.0 - g) * b;

	// ---- 暗角
	vec2 d = uv - vec2(0.5);
	float r = length(d) * 1.4142;
	col_out *= 1.0 - vignette * 0.55 * r * r;

	if (overlay > 0.5) {
		// 只有字，底透明；切人格那一下整屏闪白仍然由这一层出
		float a = clamp(g * b * gain * 1.3, 0.0, 1.0) * alpha_mul;
		vec3 c = mix(c_ink * gain * (0.6 + 0.4 * b), vec3(0.86, 0.94, 1.0), flash);
		COLOR = vec4(c, max(a, flash * 0.9));
	} else {
		// ---- 切人格那一下：整屏往白里顶
		col_out = mix(col_out, vec3(0.86, 0.94, 1.0), flash);
		COLOR = vec4(col_out, 1.0);
	}
}
