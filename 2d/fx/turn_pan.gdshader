shader_type canvas_item;
render_mode unshaded;

// 值班室**转身**那 0.36 秒画的东西（用户令 2026-09-12「值班室玩家回头我想添加动画」
// +「要有动态模糊特效」）。
//
// 底料是一张 360° 的等距柱状长条（2d/office/turn_strip.png，art/script/build_office_turn.py
// 渲的）：横坐标 = 水平角度。所以「转头」= 在这张长条上**横着滑一个窗口**，
// 而**动态模糊 = 沿横轴的一段平均**，因为全景相机绕竖轴转的时候画面里每个像素
// 都只是横向平移，没有任何形变。
//
// 这个节点排在 player 的 perspective_fx **前面**，所以它画出来的东西会跟背景一样
// 被那张柱面重投影再过一道 —— 转身开始和结束时跟实景严丝合缝，不用自己再算一次透视。

uniform sampler2D strip : filter_linear, repeat_enable;

// 窗口中心在长条上的位置（0..1，可以出界，采样是 repeat 的）
uniform float center = 0.5;
// 窗口在长条上占多宽 / 多高（0..1）
uniform float span_u = 0.216;
uniform float span_v = 0.693;
// 这一帧糊多长（**长条 UV**，不是像素）。0 = 不糊
uniform float blur_u = 0.0;
// 采样多少次。糊得越长取得越多；上限压着，别让一帧几千万次采样卡住
uniform int taps : hint_range(1, 33) = 9;
// 盖多黑：转到身后时游戏本来就是一整块黑（look_back 那层布），这里跟着 heading 压下去
uniform float veil = 0.0;
// 整体不透明度：头尾各淡一下，把「长条里的门是开着的、实景里可能关着」这种
// 对不上的地方藏在最糊的那几帧里
uniform float fade = 1.0;


void fragment() {
	float v = 0.5 + (UV.y - 0.5) * span_v;
	float u0 = center + (UV.x - 0.5) * span_u;
	vec3 c = vec3(0.0);
	int n = max(taps, 1);
	if (n == 1 || blur_u <= 0.00001) {
		c = texture(strip, vec2(u0, v)).rgb;
	} else {
		// 沿横轴取 n 个点平均 —— 快门开着的那一小段时间里画面扫过的那一条
		float half_n = float(n - 1) * 0.5;
		for (int i = 0; i < n; i++) {
			float t = (float(i) - half_n) / half_n;      // -1 .. 1
			c += texture(strip, vec2(u0 + t * blur_u * 0.5, v)).rgb;
		}
		c /= float(n);
	}
	COLOR = vec4(c * (1.0 - veil), fade);
}
