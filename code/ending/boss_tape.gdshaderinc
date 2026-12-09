// 老板结局门口那条警戒带的**飘** —— 普通那层和三张加法光（车灯 / 红 / 蓝）共用这一段，
// 所以四层飘得一模一样（`boss_tape.gdshader` / `boss_tape_add.gdshader` 只差混合方式）。
//
// 带子是整条渲进一张图里的（build_boss_end.tape_layers），这里只在 **竖直方向**
// 把取样点挪一两个像素：离桩越远挪得越多、桩上一点不动 —— 带子是系在桩上的。
// 两个频率叠起来，远看是一阵一阵的风，不是一条匀速的正弦。

uniform float amp = 1.1;            // 最多挪几个像素（这张图的像素 = 底板像素）
uniform float posts[12];            // 每根桩在这张图上的 x（像素）
uniform int post_n = 0;
uniform float reach = 55.0;         // 离桩多远才飘到最大

float tape_env(float x) {
	float m = 1e6;
	for (int i = 0; i < post_n; i++) {
		m = min(m, abs(x - posts[i]));
	}
	return smoothstep(0.0, reach, m);
}

void fragment() {
	vec2 px = UV / TEXTURE_PIXEL_SIZE;
	float off = amp * tape_env(px.x)
			* (sin(px.x * 0.019 + TIME * 2.2) + 0.55 * sin(px.x * 0.051 - TIME * 3.4));
	vec2 uv = UV + vec2(0.0, off * TEXTURE_PIXEL_SIZE.y);
	COLOR = texture(TEXTURE, uv) * COLOR;
}
