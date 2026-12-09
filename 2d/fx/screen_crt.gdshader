shader_type canvas_item;
render_mode unshaded;

// 「这是一块屏幕」—— 盖在**工位显示器**玻璃上的那一层
// （用户令 2026-09-09：「给 3 楼的 wolf 和 2 楼修理室的监控上面添加屏幕效果」）
//
// 用在两处，两处都是**人凑到跟前看的一台机器**，不是监控画面：
//
//   floor_scene/f3/wolf_fix.tscn   狼维修台那块升降监控（code/floor3/wolf_mon.gd）
//   floor_scene/fix_room.tscn      维修室那台云雀平板（code/floor2/cam_yunque.gd）
//
// ## 跟值班室那层（2d/fx/cam_tear.gdshader）是什么关系
//
// 语汇是同一套 —— 一道**循环向下的亮带 + 带里有细纹**，两边的默认值
// （roll_sec / roll_h）都照抄那边，让"屏幕"在全作里是同一种东西。
//
// 但那一层是**监控信号**：会丢行同步、会整条带子往右跳，因为那是从远处
// 摄像头传过来的画面。这一层是**本机显示器**：信号不会丢，所以只有常驻的
// 电子质感 —— 细扫描线、暗角、噪点、玻璃斜反光、一点点亮度呼吸。
//
// ## **一个像素都不许挪**（这是硬规矩，不是审美）
//
// 这一层底下压着按钮：狼那块屏有三个页签 + 训练小游戏的一堆键，
// 云雀平板有侧栏三个页签 + 五行修理键。任何几何位移（桶形畸变、撕裂、
// 抖动）都会让**看到的位置 ≠ 点到的位置** —— 全作已经为这件事栽过一次，
// 铺开的透视热点最后只剩值班室留着（memory/perspective-pan-hotspots-flat）。
//
// 所以这里**只做明暗**：采样永远是 `SCREEN_UV` 原位取回，不加任何偏移。
// 想加撕裂的话，得像 cam.gd 那样把层排到按钮**下面**去，那是另一件事。
//
// ## 为什么用 screen_texture 而不是给内容上 material
//
// 屏上的东西是十几个节点叠出来的（页签、Label、ProgressBar、TextureButton）。
// 一个个上 material 既漏又不一致，而且 Control 的 material 不影响子节点。
// 读一次屏，底下叠什么都吃这一层。
//
// **调用方必须自己补一份 BackBufferCopy**（整屏，COPY_MODE_VIEWPORT）：
// 两个场景里都已经有别的读屏 Shader（perspective_pan），Godot 只为第一个
// 自动拷贝，不补的话这一层读到的是"监控升起来之前"的那一帧。
// 同 cam.gd::_build_tear 那段注释，代码在 code/screen_crt.gd。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;

// ---------------------------------------------------------------- 扫描线
// **按设备像素锁周期，不按 UV。** 项目是 canvas_items 拉伸：玩家的窗口多大
// 就渲多大，`SCREEN_PIXEL_SIZE` 量的正是设备像素。
//
// 按 UV 走（"一块屏上固定 N 道线"）在这儿是错的 —— 同一块面板在 1920 宽的
// 显示器上周期 3px、在 4K 上 6px，一个打摩尔纹一个成了百叶窗。
// 锁死设备像素之后，换谁的机器看都是同一条纹路。
uniform float line_px : hint_range(2.0, 16.0) = 5.0;    // 一明一暗一共几个像素
uniform float line_depth : hint_range(0.0, 0.6) = 0.14;

// ---------------------------------------------------------------- 循环亮带
// 一趟从上滚到下用多久（秒）。**慢**：它是这块屏一直在呼吸的底噪，不是事件。
uniform float roll_sec : hint_range(1.0, 30.0) = 5.6;
uniform float roll_h : hint_range(0.0, 0.5) = 0.11;
uniform float roll_amt : hint_range(0.0, 0.5) = 0.075;
// 亮带里的细纹。**必须有**：一团纯亮的雾读作"屏幕脏了"，
// 一组横纹才读作"这是根扫描出来的画面"（同 cam_tear）。
// 同样锁设备像素，而且**故意跟 line_px 不成整数倍** —— 成倍数的话两组纹路
// 会拍出低频摩尔纹，那道带子扫过去时会一鼓一鼓的。
uniform float roll_px : hint_range(2.0, 40.0) = 9.0;

// ---------------------------------------------------------------- 其余质感
uniform float vignette : hint_range(0.0, 1.5) = 0.36;
uniform float noise_amt : hint_range(0.0, 0.2) = 0.016;
// 玻璃斜反光：一条从左上斜到右下的很淡的亮带，**不动**。
// 它是"这块玻璃在反屋里的灯"，动起来就成了扫描线的第二个主角。
uniform float glare : hint_range(0.0, 0.3) = 0.055;
uniform float glare_w : hint_range(0.05, 1.0) = 0.42;
// 整块的亮度呼吸。压得极低 —— 看得出"活着"，看不出"在闪"。
uniform float flicker : hint_range(0.0, 0.1) = 0.010;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	// **原位取回，不加偏移。** 见文件头「一个像素都不许挪」。
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;

	// 这个片元落在第几行**设备像素**上 —— 扫描线和亮带里的细纹都按它走
	float row = SCREEN_UV.y / max(SCREEN_PIXEL_SIZE.y, 1e-6);

	// ---- 细扫描线：一亮一暗，只压暗不提亮（提亮会把黑底的屏冲成灰底）
	float line = 0.5 + 0.5 * cos(row / line_px * 6.2831853);
	c *= 1.0 - line_depth * line;

	// ---- 循环向下的亮带（写法同 cam_tear）
	float ry = fract(TIME / roll_sec);
	float d = abs(UV.y - ry);
	d = min(d, 1.0 - d);              // 绕回来：滚到底再从顶上出来时不断
	float env = smoothstep(roll_h, 0.0, d);
	float rl = 0.5 + 0.5 * sin(row / roll_px * 6.2831853);
	c += env * mix(0.45, 1.0, rl) * roll_amt;

	// ---- 玻璃斜反光。x 压扁一点，斜率就出来了
	float g = smoothstep(glare_w, 0.0, abs(UV.x * 0.55 + UV.y - 0.62));
	c += g * glare;

	// ---- 噪点：每帧换种子
	c += (hash(UV * vec2(1920.0, 1080.0) + fract(TIME) * 97.0) - 0.5) * noise_amt;

	// ---- 亮度呼吸 + 暗角（暗角以**这块屏**为中心，不是以视口为中心）
	c *= 1.0 + flicker * sin(TIME * 11.0);
	vec2 q = UV - vec2(0.5);
	c *= 1.0 - vignette * dot(q, q);

	COLOR = vec4(c, 1.0);
}
