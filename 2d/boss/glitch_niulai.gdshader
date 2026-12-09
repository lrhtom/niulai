shader_type canvas_item;
render_mode unshaded, blend_mix;

// agent 牛来的**动态乱码形象**（用户令 2026-09-11「牛来 agent 形象就是牛来乱码形象」「动态乱码」）
//
// 挂在一块画着 `2d/boss/niulai_core.png`（牛来全身抠图）的 TextureRect 上。
// 不直接画那张图 —— 把它按 `cell` 像素切成格子，每一格：
//   · 有没有：看那一格中心的 alpha（轮廓）；轮廓边上再按 `leak` 的概率往外漏一圈碎块
//   · 画什么：一个伪字形（3x5 点阵，哈希出来的），每格按自己的节拍换字（`rate`）—— **动态**就在这
//   · 什么色：原图那一格的颜色往青绿里推，少数格子发红；`hot_mix` 越大红的越多（剩余时间越少越红）
// 外加：整行整行地横向撕（`tear`）、亮度按格子各自闪、偶尔一整格是实心块。
//
// 底图只提供轮廓和大致颜色，分辨率无所谓 —— 乱码本来就是把图打碎。
// 跟 `codespace.gdshader` 是同一套字形语言（3x5 伪字形），核心和它站的空间才像一回事。

uniform float cell : hint_range(4.0, 40.0) = 20.0;      // 一格多少贴图像素（14 太碎、读作雪花；20 一格一个字看得清）
uniform float rate : hint_range(0.0, 30.0) = 7.0;       // 每秒换几次字
uniform float leak : hint_range(0.0, 1.0) = 0.35;       // 轮廓外漏碎块的比例
uniform float tear : hint_range(0.0, 2.0) = 0.6;        // 横向撕裂幅度（格）
uniform float hot_mix : hint_range(0.0, 1.0) = 0.15;    // 发红的格子比例
uniform float gain : hint_range(0.0, 3.0) = 1.35;
uniform float alive : hint_range(0.0, 1.0) = 1.0;       // 整体不透明度
uniform vec3 ink = vec3(0.502, 0.941, 0.847);
uniform vec3 hot = vec3(1.0, 0.36, 0.30);

float h11(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float glyph(vec2 cell_uv, float id) {
	vec2 g = (cell_uv - vec2(0.14, 0.08)) / vec2(0.72, 0.84);
	if (g.x < 0.0 || g.x >= 1.0 || g.y < 0.0 || g.y >= 1.0) {
		return 0.0;
	}
	vec2 gi = floor(g * vec2(3.0, 5.0));
	return step(0.5, h21(gi + vec2(id * 7.3, id * 3.9)));
}

void fragment() {
	vec2 ts = vec2(textureSize(TEXTURE, 0));
	vec2 px = UV * ts;
	float t = TIME;

	// ---- 整行撕：三格高一条带，每条带按自己的节拍决定这一下要不要错开、错多少
	float band = floor(px.y / (cell * 3.0));
	float bt = floor(t * 3.5);
	float want = step(0.70, h11(band * 3.3 + bt * 1.7));
	float amt = (h11(band + bt * 7.1) - 0.5) * 2.0;
	px.x += want * amt * tear * cell * 3.0;

	vec2 cid = floor(px / cell);
	vec2 cuv = fract(px / cell);
	float tick = floor(t * rate * (0.4 + 0.9 * h21(cid)));

	// ---- 这一格在不在轮廓里（采格子中心）；不在的话看它挨不挨着轮廓（漏）
	vec2 suv = (cid + 0.5) * cell / ts;
	vec4 src = texture(TEXTURE, suv);
	float a = src.a;
	float an = 0.0;
	vec2 d = cell / ts;
	an = max(an, texture(TEXTURE, suv + vec2(d.x, 0.0)).a);
	an = max(an, texture(TEXTURE, suv - vec2(d.x, 0.0)).a);
	an = max(an, texture(TEXTURE, suv + vec2(0.0, d.y)).a);
	an = max(an, texture(TEXTURE, suv - vec2(0.0, d.y)).a);
	an = max(an, texture(TEXTURE, suv + vec2(d.x * 2.0, 0.0)).a);
	an = max(an, texture(TEXTURE, suv - vec2(d.x * 2.0, 0.0)).a);
	float inside = step(0.45, a);
	float edge = step(0.45, an) * (1.0 - inside);
	float leaked = edge * step(1.0 - leak, h21(cid * 0.7 + vec2(tick, -tick)));
	float show = max(inside, leaked);
	// 轮廓里也偶尔缺一格（在"掉数据"）
	show *= step(0.06, h21(cid * 1.9 + vec2(tick * 0.5)));

	// ---- 画什么：字形；少数格子整格实心
	float g = glyph(cuv, h21(cid) + tick * 0.013);
	float solid = step(0.88, h21(cid * 1.7 + vec2(tick)));
	float m = max(g, solid * 0.85);

	// ---- 颜色：原图色往青绿推，一部分格子发红，逐格闪
	float k = h21(cid + vec2(3.0 * tick, 1.0));
	vec3 base = mix(src.rgb, vec3(0.6), 1.0 - inside);      // 漏出去的那些没有原图色，给个灰
	// 原图色只往青绿推一点：牛来的橙皮 / 白口鼻要留着，不然只剩一团青色噪点、认不出是谁
	vec3 col = mix(base * 1.45, ink, 0.22);
	col = mix(col, hot, step(1.0 - hot_mix, k));
	float flick = 0.55 + 0.45 * sin(t * 6.0 + k * 21.0);
	col *= gain * (0.7 + 0.3 * flick);

	COLOR = vec4(col, show * m * alive * (0.75 + 0.25 * flick));
}
