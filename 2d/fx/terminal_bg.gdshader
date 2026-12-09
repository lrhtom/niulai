shader_type canvas_item;
render_mode unshaded;

// 「安防终端屏」的底噪 —— 七块**平面终端屏**共用的一层
// （用户令 2026-09-12：给全项目的静态画面加动态背景）
//
// 用在（装配在 code/fx/terminal_fx.gd，一屏一档参数）：
//
//   you_win_demo.tscn  撑到 6 点的通关屏      档 report
//   game_over.tscn     死亡结算屏              档 report
//   shift_win/fail/over.tscn 兼职三结算页      档 win / fail / dead
//   custom_night.tscn  自定义夜                档 panel
//   help_pre.tscn      进兼职前那一页          档 help（外加一条 streak 给分隔线）
//
// 这七屏视觉上本来就是同一种东西（安防系统开出来的一张单子 / 一块面板），
// 所以**只有一个 shader、一份参数表**，不许各做各的：改一处七屏一起变。
//
// ## 跟 2d/fx/screen_crt.gdshader 是什么关系
//
// 那一层是「**画面里的一台显示器**」：狼的维修台、云雀的平板，人凑到跟前看，
// 所以它读屏（hint_screen_texture）+ 有玻璃反光 + 有暗角，是一件道具。
//
// 这一层是「**玩家正在看的这块屏本身**」：整幅 UI 就是终端，没有"屏幕边框"
// 这个概念。所以它**不读屏**，只是盖一层极淡的加/减光 ——
//   · 不读屏 = 不用 BackBufferCopy，也就不会跟别处的读屏 shader 抢那一份拷贝
//     （screen_crt 的文件头记着这个坑）；
//   · 一个 ColorRect + 一个材质，无论底下叠多少节点都只多一次全屏混合。
//
// ## **一个像素都不许挪**
//
// 同 screen_crt 那条硬规矩：这七屏底下全压着按钮（MAIN MENU / 加减档 /
// 三颗底部键 / 开始）。任何几何位移都会让「看到的 ≠ 点到的」，
// 全作为这件事栽过一次（memory/perspective-pan-hotspots-flat）。
// 这里只做明暗，采样这回事压根不存在。
//
// ## 为什么时间走 uniform `t` 而不是内置 `TIME`
//
// 无人值守探针是 `--headless` 跑的，截不了图，只能读值。走 `TIME` 的话
// GDScript 这边一个会变的数都没有，探针就只能验「节点在不在」——
// 那证明不了它真的在动（gate 那边学过这一课）。
// 现在 code/fx/terminal_fx.gd 每帧喂一次 `t`，探针读 `elapsed` 就能看出来。
// 代价是每屏每帧一次 set_shader_parameter —— 一个节点，可以忽略。
//
// ## 明暗是怎么算的
//
// 逐像素先分别累出「提亮」(up) 和「压暗」(dn)，再取净值 net：
//   net > 0 → 画 tint 色，alpha = net   （往那一屏的主色走）
//   net < 0 → 画 黑，  alpha = -net    （压暗）
// 一次普通 alpha 混合就同时做到了加光和减光，不用两层节点两种 blend_mode。

// 这一屏的主色。加光往它走 —— 绿的胜利页、锈红的失败页、青蓝的面板各归各的。
uniform vec4 tint : source_color = vec4(0.36, 0.71, 0.65, 1.0);
// 秒。由 GDScript 每帧喂（见文件头）。
uniform float t = 0.0;
// 总闸。进场时 0→1 拉一下，效果自己淡进来，不会"啪"一下出现。
uniform float gain : hint_range(0.0, 1.0) = 1.0;

// ---------------------------------------------------------------- 扫描线
// **按设备像素锁周期，不按 UV**（同 screen_crt 的理由）：工程是 canvas_items
// 拉伸，窗口多大就渲多大。按 UV 走的话同一块面板在 1080p 上周期 3px、
// 在 4K 上 6px，一个打摩尔纹一个成了百叶窗。
uniform float scan_px : hint_range(0.0, 40.0) = 6.0;   // 一明一暗一共几个设备像素；<=1 关掉
uniform float scan_depth : hint_range(0.0, 0.5) = 0.05;
// 整条纹路每秒往下漂几个设备像素。**慢**：这是屏在呼吸，不是画面在滚。
uniform float scan_drift = 18.0;

// ---------------------------------------------------------------- 循环亮带
// 一趟扫完用多久（秒）。<=0 关掉。
uniform float band_sec : hint_range(0.0, 60.0) = 0.0;
uniform float band_h : hint_range(0.0, 0.5) = 0.14;    // 带子多宽（占整屏的比例）
uniform float band_amt : hint_range(0.0, 1.0) = 0.03;
// 0 = 从上往下（整屏），1 = 从左往右（给 help_pre 那条分隔线的流光用）。
uniform int band_axis : hint_range(0, 1) = 0;

// ---------------------------------------------------------------- 网格
// 纯色底那几屏（三个结算页 + help_pre）用它撑住画面：一张很淡的网，慢慢漂。
// <=2 或 grid_amt = 0 时整段不算。
uniform float grid_px : hint_range(0.0, 512.0) = 0.0;
uniform float grid_amt : hint_range(0.0, 1.0) = 0.0;
uniform vec2 grid_drift = vec2(5.0, 8.0);              // 每秒漂几个设备像素
uniform float grid_w : hint_range(0.5, 6.0) = 1.6;     // 线多粗（设备像素）

// ---------------------------------------------------------------- 噪点
// **按 noise_hz 跳种子，不是每帧换**：每帧全换一遍读作电视雪花，沙沙的很吵；
// 十来赫兹跳一次才像终端上那层安静的颗粒。
uniform float noise_amt : hint_range(0.0, 0.2) = 0.0;
uniform float noise_hz : hint_range(1.0, 60.0) = 11.0;
uniform float noise_px : hint_range(1.0, 8.0) = 2.0;   // 一颗颗粒几个设备像素

// ---------------------------------------------------------------- 亮度起伏
// 两条周期不成整数比的正弦叠起来 —— 单条读得出节拍，叠两条才读作"随便晃"
// （同 code/home_anim.gd 的呼吸、code/gate_anim.gd 的呼吸光）。
uniform float breathe : hint_range(0.0, 0.2) = 0.0;
uniform float breathe_sec : hint_range(0.5, 60.0) = 7.3;

// 暗角。压住四角，把眼睛往版面中间收。
uniform float edge : hint_range(0.0, 1.5) = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 px = FRAGCOORD.xy;   // 设备像素（canvas_items 拉伸下就是窗口像素）
	float up = 0.0;           // 提亮：往 tint 走
	float dn = 0.0;           // 压暗：往黑走

	// ---- 扫描线：一亮一暗，整条往下漂。**只压暗不提亮** ——
	// 提亮会把黑底的屏冲成灰底，那一下就不像终端了。
	if (scan_px > 1.0) {
		dn += scan_depth * (0.5 + 0.5
				* cos((px.y - t * scan_drift) / scan_px * 6.2831853));
	}

	// ---- 循环亮带
	if (band_sec > 0.0) {
		float u = (band_axis == 0) ? UV.y : UV.x;
		float d = abs(u - fract(t / band_sec));
		d = min(d, 1.0 - d);          // 绕回来：扫到底再从头出来时不断
		up += smoothstep(band_h, 0.0, d) * band_amt;
	}

	// ---- 网格
	if (grid_amt > 0.0 && grid_px > 2.0) {
		vec2 g = fract((px + t * grid_drift) / grid_px) * grid_px;
		vec2 d2 = min(g, grid_px - g);   // 到最近一条线有几个像素
		up += max(smoothstep(grid_w, 0.0, d2.x),
				smoothstep(grid_w, 0.0, d2.y)) * grid_amt;
	}

	// ---- 噪点。有正有负，所以它既提亮也压暗，读作颗粒不是一层雾
	if (noise_amt > 0.0) {
		up += (hash(floor(px / noise_px) + floor(t * noise_hz) * 37.0) - 0.5)
				* 2.0 * noise_amt;
	}

	// ---- 整块亮度起伏（可正可负）
	if (breathe > 0.0) {
		up += breathe * (0.6 * sin(t * 6.2831853 / breathe_sec)
				+ 0.4 * sin(t * 6.2831853 / (breathe_sec * 0.43) + 1.7));
	}

	// ---- 暗角
	if (edge > 0.0) {
		vec2 q = UV - vec2(0.5);
		dn += edge * dot(q, q);
	}

	float net = (up - dn) * gain;
	COLOR = vec4(net >= 0.0 ? tint.rgb : vec3(0.0), clamp(abs(net), 0.0, 1.0));
}
