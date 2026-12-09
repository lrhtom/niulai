shader_type canvas_item;
render_mode unshaded;

// 把 Camera2D 已经画好的线性横移重新投影到一段弯曲的柱面上。
// 物体经过屏幕中心时相对稳定，越靠左右边缘移动越快，读起来更像转头。
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;

// 广角大小。数值越大，中心和边缘的速度差越明显。
uniform float fov_deg : hint_range(30.0, 120.0, 0.5) = 72.0;
// 0 = 原画面，1 = 完整柱面重投影。办公室先用中等强度，避免眩晕。
uniform float warp : hint_range(0.0, 1.0, 0.01) = 0.58;
// 两侧额外的纵向透视；让边缘不只是横向橡皮拉伸。
uniform float vertical_perspective : hint_range(0.0, 1.0, 0.01) = 0.35;


void fragment() {
	// SCREEN_UV 是 0..1；换成以屏幕中心为原点的 -1..1。
	vec2 p = SCREEN_UV * 2.0 - 1.0;
	float half_fov = radians(fov_deg) * 0.5;

	// 平面横坐标 -> 观察角。这一步产生真正的非线性速度。
	float theta = atan(p.x * tan(half_fov));
	float curved_x = theta / half_fov;

	vec2 source = p;
	source.x = mix(p.x, curved_x, warp);
	// 柱面投影的竖向修正：越靠两侧，采样越向水平中线收。
	source.y *= mix(1.0, cos(theta), warp * vertical_perspective);

	vec2 source_uv = source * 0.5 + 0.5;
	// 留半个采样余量，避免某些显卡在画面最外沿取到边界外。
	source_uv = clamp(source_uv, vec2(0.001), vec2(0.999));
	COLOR = textureLod(screen_tex, source_uv, 0.0);
}
