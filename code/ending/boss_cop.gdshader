shader_type canvas_item;

// 老板结局里踱步的警察（`code/ending/boss_cop.gd`）。一个精灵干三件事：
//
//   1. 两遍光合成   颜色 = amb + key x 当前警灯颜色（key_col）
//                   amb / key 是 Blender 分两遍渲的同一套帧（build_cop.lights），
//                   图集排法一模一样，所以 key 那张直接拿同一个 UV 取
//   2. 被东西挡住   深度图（build_boss_end.depth）里这个像素上最近的遮挡物
//                   比这个人**近**，这个像素就不画 —— 系缆桩、长椅、旗杆、带子
//   3. 带子可开关   带子是第三句才拉上的：它在深度图里单独一个通道（G），
//                   `tape_on` 0..1 跟着带子那一层一起淡进来
//
// ## 为什么在 shader 里做遮挡，不靠画的先后
//
// 警察是在一片广场上随便走的：同一个人一会儿在系缆桩前面、一会儿在后面，
// 带子的两翼还是斜着伸进画面深处的。按"谁先画"排不出来 —— 只有逐像素比远近才对。

// 同一套图集，key 那一遍的
uniform sampler2D key_tex : filter_linear, repeat_disable;
uniform vec3 key_col = vec3(0.0);
uniform float amb_gain = 1.0;

// 深度图：R = 固定遮挡物，G = 带子；0.25 米一档（post_boss_end.depth）。
// **必须 filter_nearest**：线性插值会把"桩的边"和"背景的 0"插成一圈假的中间深度。
uniform sampler2D depth_tex : filter_nearest, repeat_disable;
uniform vec4 depth_rect = vec4(0.0, 1200.0, 2880.0, 600.0);
uniform float depth_step = 0.25;
uniform float my_depth = 30.0;
uniform float tape_on = 0.0;
// 离遮挡物多近才算"在它后面"（米）。小于这个就当是同一个深度，不挡。
uniform float slack = 0.35;

// 这个精灵在底板上的位置（底板像素）和缩放 —— 由脚本每帧给。
// 精灵是 `bg` 的孙子节点、中间那层是单位变换，所以底板像素 = origin + VERTEX * scl。
uniform vec2 origin = vec2(0.0);
uniform float scl = 1.0;

varying vec2 plate_px;

void vertex() {
	plate_px = origin + VERTEX * scl;
}

void fragment() {
	vec4 tint = COLOR;
	vec4 a = texture(TEXTURE, UV);
	vec3 k = texture(key_tex, UV).rgb;
	float alpha = a.a;
	vec2 duv = (plate_px - depth_rect.xy) / depth_rect.zw;
	if (duv.x >= 0.0 && duv.x <= 1.0 && duv.y >= 0.0 && duv.y <= 1.0) {
		vec2 d = texture(depth_tex, duv).rg * 255.0 * depth_step;
		if (d.r > 0.0 && d.r < my_depth - slack) {
			alpha = 0.0;
		}
		if (d.g > 0.0 && d.g < my_depth - slack) {
			alpha *= 1.0 - tape_on;
		}
	}
	COLOR = vec4(a.rgb * amb_gain + k * key_col, alpha) * tint;
}
