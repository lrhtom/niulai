shader_type canvas_item;
render_mode unshaded;

// 值班室监控屏上的两件事，一层里做完：
//
//   1. **丢行同步** —— 一条横带整条**往右跳**，y 随机（用户令 2026-09-06，
//      两条：「那种条纹画面偏移(并且 y 坐标随机)」+ 看了图之后指定
//      「我指这种向右抽动」）。**偶发**，
//      频率跟摄像头等级挂钩，由 `code/cam.gd` 每次现摇了灌进来。
//   2. **循环向下的条纹** —— 一道带细纹的亮带一直从上往下滚
//      （用户令 2026-09-06：「b1 的监控添加循环向下条纹效果」
//      「循环向下条纹效果和等级无关」）。**常驻**，走 TIME 自己跑，
//      一个 CPU 参数都不用喂 —— 跟等级无关这件事就是这么保证的。
//
// ## 为什么是后处理，不是给房间图上着色器
//
// 平板画面是**好几层叠出来的**：房间图 + 五只玩偶各自一张 Sprite2D。
// 只给房间图上着色器的话，撕开的是墙，玩偶还稳稳站在原地 —— 那不是信号坏了，
// 那是穿帮。所以这一层是一块**盖在画面上的 ColorRect**，读 `hint_screen_texture`
// 把底下已经画完的东西整片取回来再挪，玩偶自然跟着一起跳。
//
// 挂在 `display_screen` 里、**排在玩偶之后、机位按钮之前**（`cam.gd::_build_tear`）：
// 所以撕的是画面，不撕那 15 个按钮和地图 —— 按钮跟着跳的话点起来会飘。
//
// ## 两件事都没碰到的像素**输出全透明**
//
// 让底下那一层原样显出来，一个像素都不动。
// （被碰到的那些用 `SCREEN_UV` 取回来是**逐像素对齐**的 —— SCREEN_UV 就是这个
//  片元自己在屏幕上的位置，采样回来就是它底下那一个像素，不会糊。）

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;

// ---------------------------------------------------------------- 丢行同步
// 最多同时几条。3 条够了：再多就成了满屏噪声，读不出"一条带子跳了一下"。
const int MAX_BAND = 3;

// 这一帧真正有几条（0 = 不撕）。
uniform int band_n = 0;
// 每条一个 vec3：x = 带子中心（本块 UV 的 y，0..1）
//                y = 带子半高（同上）
//                z = 采样时往哪边挪多远（SCREEN_UV 的 x）。
//                    **符号是反的**：往**左**取像素，画面就往**右**跳 ——
//                    所以 `cam.gd` 灌进来的是负数（见那边 `_roll_bands`）。
uniform vec3 band[MAX_BAND];
// 撕开那条略微提亮。信号跳的那一下本来就会过冲，全按原亮度画会看着像
// "有人把画面剪了一刀"，而不是"信号抖了"。
uniform float lift : hint_range(0.0, 1.0) = 0.18;

// ---------------------------------------------------------------- 循环条纹
// 一趟从上滚到下用多久（秒）。**慢** —— 它是这块屏幕一直在呼吸的底噪，
// 不是事件；快了会抢玩家看玩偶的注意力。
uniform float roll_sec : hint_range(1.0, 30.0) = 5.6;
// 亮带半高（UV）。
uniform float roll_h : hint_range(0.0, 0.5) = 0.11;
// 最亮的地方加多少。压得很低：这块屏本来就暗，加多了玩偶就看不清了。
uniform float roll_amt : hint_range(0.0, 1.0) = 0.11;
// 亮带里有多少道细纹。**必须有细纹**：一团纯亮的雾读作"屏幕脏了"，
// 一组横纹才读作"这是根扫描出来的画面"。
uniform float roll_lines : hint_range(0.0, 600.0) = 170.0;

void fragment() {
	// ---- 丢行同步：这个片元落在哪条带子里？
	float sh = 0.0;
	bool torn = false;
	for (int i = 0; i < MAX_BAND; i++) {
		if (i >= band_n) {
			break;
		}
		if (abs(UV.y - band[i].x) < band[i].y) {
			sh = band[i].z;
			torn = true;
		}
	}

	// ---- 循环向下的条纹。走 TIME，不吃任何 CPU 参数（跟等级无关）。
	float ry = fract(TIME / roll_sec);
	float d = abs(UV.y - ry);
	d = min(d, 1.0 - d);                  // 绕回来，滚到底再从顶上出来时不断
	float env = smoothstep(roll_h, 0.0, d);
	float lines = 0.5 + 0.5 * sin((UV.y - ry) * roll_lines * 6.2831853);
	float roll = env * mix(0.45, 1.0, lines) * roll_amt;

	if (!torn && roll < 0.002) {
		COLOR = vec4(0.0);                // 两件事都没碰到：一个像素都不动
	} else {
		vec3 c = texture(screen_tex, vec2(SCREEN_UV.x + sh, SCREEN_UV.y)).rgb;
		if (torn) {
			c *= 1.0 + lift;
		}
		COLOR = vec4(c + roll, 1.0);
	}
}
