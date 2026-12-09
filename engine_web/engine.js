/* engine.js —— FNAF 式网页运行时
 *
 * 读 window.GAME（由 game.js 提供，编辑器导出时生成），在一张 1280x720 的
 * 逻辑画布上跑完整一局：标志 -> 主菜单 -> 每夜（办公室 / 监控 / 门 / 电量 /
 * 电话）-> 6 AM / 跳杀 -> 结算。
 *
 * 设计约束：
 *   · 不用 fetch / XHR —— 双击 index.html（file://）也要能玩。图片走 <img>，
 *     音频走 <audio>，数据走 <script src="game.js">。
 *   · 没有外部依赖，没有构建步骤。
 *   · 所有坐标：办公室里的东西用「办公室图片像素」，房间里的玩偶用
 *     「房间图片像素」（中心点），地图用节点图上的原始坐标再归一化。
 *   · 标志页 / 主菜单 / 夜班画面上那几块 / 跳杀图的**摆放**（用户令 2026-09-10
 *     「显示位置 旋转 大小自定义」）是 1280x720 画布上的 {x, y, s}：
 *     (x, y) = 锚点，s = 大小倍数。**缺字段就用原来写死的那个数**（lay()），
 *     所以旧项目导出的 game.js 画出来一个像素都不变。
 *     锚点每件不同，跟编辑器 code/engine/eng_stage.gd 那份**逐句对应，改一处要改两处**。
 *
 * 数据结构见编辑器 eng_model.gd 的 DEFAULTS —— 两边字段一一对应。
 */
(function () {
'use strict';

var G = window.GAME;
var errBox = document.getElementById('err');
function fatal(msg) {
	if (errBox) { errBox.style.display = 'block'; errBox.textContent = msg; }
	throw new Error(msg);
}
if (!G || typeof G !== 'object') fatal('game.js 没有定义 window.GAME —— 请用编辑器重新导出。');

// ============================================================================
//  文案（运行时自己的字，跟着导出时选的语言走）
// ============================================================================
var LANG = (G.meta && G.meta.lang === 'en') ? 'en' : 'zh';
var STR = {
	zh: {
		night: '第 %d 夜', custom: '自定义夜', power: '剩余电量', usage: '耗电',
		monitor: '▲  监 控  ▲', back: '返回', all20: '全部 20', start: '开始',
		clickcont: '点击继续', quit: '现在可以关闭这个页面了', skip: '挂断',
		extras: '幕后', gameover: 'GAME OVER', sixam: '6 AM', loading: '加载中',
		you: '你', door: '门', nosignal: '无信号', ending: '通关',
		continue_: '继续 · 第 %d 夜', custom_locked: '先打通第 5 夜再来',
		empty: '（空）', cleared: '已打通 %d 夜', ampm: 'AM', cam: 'CAM',
		phone: '来电', reset_hint: '按住 R 键 3 秒重置进度', reset_done: '进度已重置',
		clicktostart: '点击开始',
	},
	en: {
		night: 'Night %d', custom: 'Custom Night', power: 'Power left', usage: 'Usage',
		monitor: '▲  MONITOR  ▲', back: 'Back', all20: 'All 20', start: 'Start',
		clickcont: 'Click to continue', quit: 'You can close this tab now', skip: 'Hang up',
		extras: 'Behind the scenes', gameover: 'GAME OVER', sixam: '6 AM', loading: 'Loading',
		you: 'YOU', door: 'DOOR', nosignal: 'NO SIGNAL', ending: 'THE END',
		continue_: 'Continue · Night %d', custom_locked: 'Clear night 5 first',
		empty: '(empty)', cleared: 'Cleared %d nights', ampm: 'AM', cam: 'CAM',
		phone: 'Incoming call', reset_hint: 'Hold R for 3 s to reset progress', reset_done: 'Progress reset',
		clicktostart: 'Click to start',
	}
};
function S(k) { return (STR[LANG] && STR[LANG][k]) || STR.zh[k] || k; }
function fmt(s, n) { return String(s).replace('%d', n); }

// ============================================================================
//  画布
// ============================================================================
var W = 1280, H = 720;
var canvas = document.getElementById('stage');
var ctx = canvas.getContext('2d');
canvas.width = W; canvas.height = H;
function resize() {
	var sw = window.innerWidth, sh = window.innerHeight;
	var s = Math.min(sw / W, sh / H);
	canvas.style.width = Math.floor(W * s) + 'px';
	canvas.style.height = Math.floor(H * s) + 'px';
	canvas.style.left = Math.floor((sw - W * s) / 2) + 'px';
	canvas.style.top = Math.floor((sh - H * s) / 2) + 'px';
}
window.addEventListener('resize', resize);
resize();

// touch：这一下是手指点的（悬停音不响，见 hoverSfx）
var mouse = { x: W / 2, y: H / 2, inside: false, touch: false };
/** 字体资源 id -> 浏览器里注册好的字体名（loadAssets 填） */
var FNT = {};
function toStage(e) {
	var r = canvas.getBoundingClientRect();
	return { x: (e.clientX - r.left) / r.width * W, y: (e.clientY - r.top) / r.height * H };
}
function inRect(p, r) { return p.x >= r.x && p.y >= r.y && p.x <= r.x + r.w && p.y <= r.y + r.h; }
function clamp(v, a, b) { return v < a ? a : (v > b ? b : v); }
function rnd(range) {
	if (!range || range.length < 2) return 1;
	var lo = Math.min(range[0], range[1]), hi = Math.max(range[0], range[1]);
	return lo + Math.random() * (hi - lo);
}
function lerp(a, b, t) { return a + (b - a) * t; }
/** 数字；没给 / 给坏了就用 d（不能直接 Number()：null 会变成 0）。 */
function num(v, d) { var n = Number(v); return (v == null || v === '' || !isFinite(n)) ? d : n; }
/** 摆放 {x, y, s}：锚点 + 大小倍数。缺哪项补哪项，dx / dy 就是原来写死的那个位置。 */
function lay(o, dx, dy) {
	o = o || {};
	var s = num(o.s, 1);
	return { x: num(o.x, dx), y: num(o.y, dy), s: s > 0 ? s : 1 };
}
/** 点 p 在不在一个**可能转过的**矩形里（r 有 cx, cy, rot）。没转就是普通的 inRect。 */
function inRot(p, r) {
	if (!r.rot) return inRect(p, r);
	var dx = p.x - r.cx, dy = p.y - r.cy, c = Math.cos(r.rot), sn = Math.sin(r.rot);
	var lx = dx * c + dy * sn, ly = -dx * sn + dy * c;
	return Math.abs(lx) <= r.w / 2 && Math.abs(ly) <= r.h / 2;
}

// ============================================================================
//  资源
// ============================================================================
var IMG = {}, AUD = {};
var loadProgress = 0;
var MISSING = (function () {
	var c = document.createElement('canvas'); c.width = 64; c.height = 64;
	var x = c.getContext('2d');
	x.fillStyle = '#1a1a1a'; x.fillRect(0, 0, 64, 64);
	x.fillStyle = '#c0c0c0'; x.fillRect(0, 0, 32, 32); x.fillRect(32, 32, 32, 32);
	return c;
})();
function loadAssets(done) {
	var ids = Object.keys(G.assets || {});
	var total = ids.length, n = 0;
	if (!total) { loadProgress = 1; done(); return; }
	function step() { n++; loadProgress = n / total; if (n === total) done(); }
	ids.forEach(function (id) {
		var a = G.assets[id];
		if (!a || !a.file) { step(); return; }
		if (a.kind === 'audio') {
			var au = new Audio();
			au.preload = 'auto';
			au.src = a.file;
			AUD[id] = au;
			step();
		} else if (a.kind === 'font') {
			// 字体（用户令 2026-09-12「并且可以设置字体」）。载不进来就当没设过 ——
			// FNT[id] 空着，用到它的地方自己退回默认那套字
			var fam = 'gf_' + id;
			try {
				var ff = new FontFace(fam, 'url("' + a.file + '")');
				ff.load().then(function (f) { document.fonts.add(f); FNT[id] = fam; step(); },
					function () { step(); });
			} catch (e) { step(); }
		} else {
			var im = new Image();
			im.onload = function () { IMG[id] = im; step(); };
			im.onerror = function () { IMG[id] = MISSING; step(); };
			im.src = a.file;
		}
	});
}
function img(id) { return id ? (IMG[id] || null) : null; }

/** 这一块用哪套字画。`id` 是字体资源；没设 / 没载进来 = 原来那套。
 *  **改的是全局 FONT**（text / textW 都读它），画完必须还回去。 */
function withFont(id, fn) {
	var fam = id ? FNT[id] : null;
	if (!fam) { fn(); return; }
	var old = FONT;
	FONT = '"' + fam + '", ' + old;
	try { fn(); } finally { FONT = old; }
}
/** 高度钉死、按原比例的一张图；`align` = 'left'（x 是左边）/ 'right'（x 是右边）。
 *  返回画出来有多宽 —— 「剩余电量」那张图后面还要接着写百分数。 */
function imgH(im, x, y, h, align) {
	if (!im || !im.width || !im.height) return 0;
	var w = im.width * (h / im.height);
	ctx.drawImage(im, align === 'right' ? x - w : x, y - h / 2, w, h);
	return w;
}

/** 图集 = {images:[id...], interval:秒}。多张就按 interval 轮播（用户令：一个场景多张图自动动画）。 */
function frames(set) { return (set && set.images && set.images.length) ? set.images : []; }
function frameImg(set, t) {
	var fr = frames(set);
	if (!fr.length) return null;
	if (fr.length === 1) return IMG[fr[0]] || MISSING;
	var iv = Math.max(0.02, Number(set.interval) || 0.2);
	var i = Math.floor(Math.max(0, t) / iv) % fr.length;
	return IMG[fr[i]] || MISSING;
}
function setDuration(set, fallback) {
	var fr = frames(set);
	if (!fr.length) return fallback;
	return Math.max(fallback, fr.length * Math.max(0.02, Number(set.interval) || 0.2));
}

// ============================================================================
//  声音：有文件用文件，没有就用 WebAudio 合成一个替身，游戏不能是哑的
// ============================================================================
var actx = null;
function audioCtx() {
	if (actx) return actx;
	try { actx = new (window.AudioContext || window.webkitAudioContext)(); } catch (e) { actx = null; }
	return actx;
}
function unlockAudio() {
	var c = audioCtx();
	if (c && c.state === 'suspended') c.resume();
	// **浏览器不许没点过就出声**：主菜单一进来就要放音乐，那一下的 play() 会被拒。
	// 循环着的那几条记在 loops 里、状态是暂停 —— 玩家第一次点下去的时候补一脚
	Object.keys(loops).forEach(function (k) {
		var a = loops[k];
		if (a && a.paused) { try { var p = a.play(); if (p && p.catch) p.catch(function () {}); } catch (e) {} }
	});
}
var loops = {};
function playFile(id, vol, loop, key) {
	var base = AUD[id];
	if (!base) return null;
	// **循环的也拿副本**：原来循环的直接用 AUD[id] 本体，两个地方用同一首（主菜单音乐 = 夜班环境音）
	// 就是同一个 <audio>，一处 stopLoop 两处一起停
	var a = base.cloneNode();
	a.volume = clamp(vol == null ? 1 : vol, 0, 1);
	a.loop = !!loop;
	try { a.currentTime = 0; var p = a.play(); if (p && p.catch) p.catch(function () {}); } catch (e) {}
	if (loop && key) { stopLoop(key); loops[key] = a; }
	return a;
}
function stopLoop(key) {
	var a = loops[key];
	if (a) { try { a.pause(); } catch (e) {} delete loops[key]; }
	if (key === 'music') musicId = null;
}
function stopAllLoops() { Object.keys(loops).forEach(stopLoop); }
var synth = {
	noise: function (dur, vol, lowpass) {
		var c = audioCtx(); if (!c) return;
		var len = Math.floor(c.sampleRate * dur), buf = c.createBuffer(1, len, c.sampleRate);
		var d = buf.getChannelData(0);
		for (var i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * (1 - i / len);
		var src = c.createBufferSource(); src.buffer = buf;
		var g = c.createGain(); g.gain.value = vol || 0.2;
		var node = src;
		if (lowpass) { var f = c.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = lowpass; src.connect(f); node = f; }
		node.connect(g); g.connect(c.destination); src.start();
	},
	tone: function (freq, dur, vol, type) {
		var c = audioCtx(); if (!c) return;
		var o = c.createOscillator(), g = c.createGain();
		o.type = type || 'square'; o.frequency.value = freq;
		g.gain.setValueAtTime(vol || 0.08, c.currentTime);
		g.gain.exponentialRampToValueAtTime(0.0001, c.currentTime + dur);
		o.connect(g); g.connect(c.destination); o.start(); o.stop(c.currentTime + dur);
	},
	thud: function () { synth.noise(0.18, 0.5, 300); synth.tone(70, 0.25, 0.25, 'sine'); },
	click: function () { synth.tone(1400, 0.05, 0.05, 'square'); },
	scream: function () { synth.noise(1.2, 0.8, 2500); synth.tone(180, 0.9, 0.3, 'sawtooth'); synth.tone(95, 1.2, 0.3, 'sawtooth'); },
	chime: function () { [660, 880, 1320].forEach(function (f, i) { setTimeout(function () { synth.tone(f, 0.6, 0.12, 'sine'); }, i * 220); }); },
	ring: function () { synth.tone(440, 0.35, 0.08, 'sine'); setTimeout(function () { synth.tone(480, 0.35, 0.08, 'sine'); }, 400); },
	powerdown: function () { var c = audioCtx(); if (!c) return; var o = c.createOscillator(), g = c.createGain(); o.type = 'sawtooth'; o.frequency.setValueAtTime(220, c.currentTime); o.frequency.exponentialRampToValueAtTime(30, c.currentTime + 1.4); g.gain.value = 0.12; g.gain.exponentialRampToValueAtTime(0.0001, c.currentTime + 1.5); o.connect(g); g.connect(c.destination); o.start(); o.stop(c.currentTime + 1.5); }
};
/**
 * 按用途播一声。**三层往下落**（用户令 2026-09-12「自定义点击或者交互效果音效」）：
 *   own    这个东西**自己的**那一声（某颗按钮的 sound / sound_hover / 门的 sound_open ……）
 *   slot   第 6 步「音效」里那个全局槽
 *   合成   都没设，用 WebAudio 合成的替身 —— 游戏不能是哑的
 * 跟 eng_model.AUDIO_SLOTS 那段说明是同一套。
 */
function sfx(slot, vol, own) {
	var A = G.audio || {};
	var v = vol == null ? 1 : vol;
	if (own && AUD[own]) { playFile(own, v, false); return; }
	if (A[slot] && AUD[A[slot]]) { playFile(A[slot], v, false); return; }
	// 开门没单独设 -> 还是关门那一声（原来开关门就是同一声，老作品听起来不变）
	if (slot === 'door_open') { sfx('door', vol); return; }
	switch (slot) {
		case 'door': synth.thud(); break;
		case 'click': case 'cam_switch': synth.click(); break;
		case 'cam_open': case 'cam_close': synth.noise(0.12, 0.15, 1200); break;
		case 'jumpscare': synth.scream(); break;
		case 'six_am': synth.chime(); break;
		case 'power_out': synth.powerdown(); break;
		case 'phone_ring': synth.ring(); break;
		case 'static': synth.noise(0.3, 0.12, 4000); break;
		case 'blocked': synth.thud(); break;
	}
}
/** 悬停音：没设就不响（原来就没有这一声，老作品不会突然多出来）。手指点的时候不响 —— 点一下就是移过去 + 按下，会连响两声 */
function hoverSfx(own) {
	if (mouse.touch) return;
	var A = G.audio || {};
	if ((own && AUD[own]) || (A.hover && AUD[A.hover])) sfx('hover', 0.45, own);
}
function ambientStart() {
	var A = G.audio || {};
	if (A.ambient && AUD[A.ambient]) playFile(A.ambient, 0.6, true, 'ambient');
}
// ---- 背景音乐（用户令 2026-09-12）：**同一时间只有一首**，每一屏进来的时候说一声「我这屏放哪首」。
// 跟上一屏是同一首就**接着放、不从头来**（从幕后点回主菜单，音乐不该重新开头）。
var musicId = null;
function setMusic(id) {
	id = (id && AUD[id]) ? id : null;
	if (id && id === musicId && loops.music) return;
	stopLoop('music');
	if (id) { playFile(id, 0.6, true, 'music'); musicId = id; }
}
/** 主菜单那首。老作品存在 audio.menu_music 里（编辑器打开会搬到 menu.music，没重新导出的照样认） */
function menuMusic() {
	var A = G.audio || {};
	return A.menu_music || (G.menu && G.menu.music) || null;
}
/** 背景音乐表里的一首（eng_model.BGM_SLOTS） */
function bgm(key) {
	var B = G.bgm || {};
	return B[key] || null;
}

// ============================================================================
//  画图小零件
// ============================================================================
var FONT = (G.ui && G.ui.font) || '"Segoe UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", sans-serif';
var C = {
	ink: (G.ui && G.ui.ink) || '#e8e8e8',
	key: (G.ui && G.ui.key) || '#e9a85c',
	dim: '#8a8a8a',
	bad: '#d9483f',
	good: '#7fd6a0',
};
function fitRect(iw, ih, x, y, w, h) {
	var s = Math.min(w / iw, h / ih);
	var dw = iw * s, dh = ih * s;
	return { x: x + (w - dw) / 2, y: y + (h - dh) / 2, w: dw, h: dh, s: s };
}
function drawFit(im, x, y, w, h) {
	if (!im) return null;
	var r = fitRect(im.width, im.height, x, y, w, h);
	ctx.drawImage(im, r.x, r.y, r.w, r.h);
	return r;
}
function drawCover(im, x, y, w, h) {
	if (!im) return;
	var s = Math.max(w / im.width, h / im.height);
	var dw = im.width * s, dh = im.height * s;
	ctx.drawImage(im, x + (w - dw) / 2, y + (h - dh) / 2, dw, dh);
}
/** 以 (cx, cy) 为中心画一张 dw x dh 的图，可转（度，顺时针）可左右翻。
 *  **不转不翻时就是原来那一句 drawImage** —— 旧项目画出来一模一样。 */
function drawTurned(im, cx, cy, dw, dh, rotDeg, flip) {
	var rot = Number(rotDeg) || 0;
	if (!rot && !flip) { ctx.drawImage(im, cx - dw / 2, cy - dh / 2, dw, dh); return; }
	ctx.save();
	ctx.translate(cx, cy);
	if (rot) ctx.rotate(rot * Math.PI / 180);
	if (flip) ctx.scale(-1, 1);
	ctx.drawImage(im, -dw / 2, -dh / 2, dw, dh);
	ctx.restore();
}
function text(s, x, y, size, color, align, weight, alpha) {
	ctx.save();
	if (alpha != null) ctx.globalAlpha = clamp(alpha, 0, 1);
	ctx.font = (weight || 'bold') + ' ' + size + 'px ' + FONT;
	ctx.fillStyle = color || C.ink;
	ctx.textAlign = align || 'left';
	ctx.textBaseline = 'middle';
	ctx.shadowColor = 'rgba(0,0,0,0.85)';
	ctx.shadowBlur = 6;
	ctx.fillText(s, x, y);
	ctx.restore();
}
function textW(s, size, weight) {
	ctx.font = (weight || 'bold') + ' ' + size + 'px ' + FONT;
	return ctx.measureText(s).width;
}
/** 折行：中文按字、英文按词。 */
function wrapText(s, size, maxW) {
	var out = [], lines = String(s).split('\n');
	for (var li = 0; li < lines.length; li++) {
		var line = lines[li];
		var hasSpace = line.indexOf(' ') >= 0 && !/[㐀-鿿]/.test(line);
		var units = hasSpace ? line.split(' ') : line.split('');
		var cur = '';
		for (var i = 0; i < units.length; i++) {
			var cand = cur ? (hasSpace ? cur + ' ' + units[i] : cur + units[i]) : units[i];
			if (textW(cand, size) > maxW && cur) { out.push(cur); cur = units[i]; }
			else cur = cand;
		}
		out.push(cur);
	}
	return out;
}
function roundRect(x, y, w, h, r, fill, stroke, lw) {
	ctx.beginPath();
	ctx.moveTo(x + r, y); ctx.lineTo(x + w - r, y); ctx.quadraticCurveTo(x + w, y, x + w, y + r);
	ctx.lineTo(x + w, y + h - r); ctx.quadraticCurveTo(x + w, y + h, x + w - r, y + h);
	ctx.lineTo(x + r, y + h); ctx.quadraticCurveTo(x, y + h, x, y + h - r);
	ctx.lineTo(x, y + r); ctx.quadraticCurveTo(x, y, x + r, y); ctx.closePath();
	if (fill) { ctx.fillStyle = fill; ctx.fill(); }
	if (stroke) { ctx.strokeStyle = stroke; ctx.lineWidth = lw || 2; ctx.stroke(); }
}
var NOISE = (function () {
	var arr = [];
	for (var k = 0; k < 6; k++) {
		var c = document.createElement('canvas'); c.width = 256; c.height = 256;
		var x = c.getContext('2d'), d = x.createImageData(256, 256);
		for (var i = 0; i < d.data.length; i += 4) {
			var v = (Math.random() * 255) | 0;
			d.data[i] = d.data[i + 1] = d.data[i + 2] = v; d.data[i + 3] = 255;
		}
		x.putImageData(d, 0, 0);
		arr.push(c);
	}
	return arr;
})();
var noiseT = 0;
function drawNoise(alpha) {
	if (alpha <= 0.003) return;
	var c = NOISE[Math.floor(noiseT * 24) % NOISE.length];
	ctx.save();
	ctx.globalAlpha = clamp(alpha, 0, 1);
	var ox = (Math.random() * 256) | 0, oy = (Math.random() * 256) | 0;
	for (var y = -oy; y < H; y += 256) for (var x = -ox; x < W; x += 256) ctx.drawImage(c, x, y);
	ctx.restore();
}
var SCAN = (function () {
	var c = document.createElement('canvas'); c.width = 4; c.height = 4;
	var x = c.getContext('2d'); x.fillStyle = 'rgba(0,0,0,0.28)'; x.fillRect(0, 0, 4, 2);
	return c;
})();
var scanPattern = null;
function drawScanlines(alpha) {
	if (!scanPattern) scanPattern = ctx.createPattern(SCAN, 'repeat');
	ctx.save(); ctx.globalAlpha = alpha == null ? 1 : alpha; ctx.fillStyle = scanPattern; ctx.fillRect(0, 0, W, H); ctx.restore();
}
function vignette(strength) {
	var g = ctx.createRadialGradient(W / 2, H / 2, H * 0.35, W / 2, H / 2, H * 0.95);
	g.addColorStop(0, 'rgba(0,0,0,0)'); g.addColorStop(1, 'rgba(0,0,0,' + (strength == null ? 0.7 : strength) + ')');
	ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
}
/** 把整张画布切成横条错位 —— 故障效果。 */
function glitchSlices(strength) {
	var n = 4 + Math.floor(Math.random() * 6);
	for (var i = 0; i < n; i++) {
		var y = Math.floor(Math.random() * H), h = 4 + Math.floor(Math.random() * 40);
		var dx = Math.floor((Math.random() * 2 - 1) * 60 * strength);
		try { ctx.drawImage(canvas, 0, y, W, h, dx, y, W, h); } catch (e) {}
	}
	ctx.save(); ctx.globalCompositeOperation = 'lighter'; ctx.fillStyle = 'rgba(255,0,60,' + (0.08 * strength) + ')';
	ctx.fillRect(Math.random() * 8, 0, W, H); ctx.restore();
}

// ============================================================================
//  特效预设（编辑器里那几个下拉的实现都在这儿）
// ============================================================================
var FX = {
	/** 标志 / 图片出场。drawFn(alpha, scale, clipFrac) 由调用方画东西。 */
	entrance: function (name, t, drawFn) {
		var a = 1, sc = 1, clip = 1;
		switch (name) {
			case 'fade': a = clamp(t / 1.2, 0, 1); break;
			case 'flicker': a = flickerA(t); break;
			case 'zoom': var k = clamp(t / 1.4, 0, 1); k = 1 - Math.pow(1 - k, 3); sc = lerp(1.25, 1, k); a = clamp(t / 0.6, 0, 1); break;
			case 'typewriter': clip = clamp(t / 1.6, 0, 1); break;
			case 'static': a = clamp(t / 0.5, 0, 1); break;
			case 'glitch': a = t < 0.25 ? (Math.random() > 0.5 ? 1 : 0.3) : 1; break;
			case 'none': default: break;
		}
		drawFn(a, sc, clip);
		if (name === 'static') drawNoise(clamp(1.0 - t / 2.2, 0, 0.9));
		if (name === 'glitch' && (t < 0.6 || (t % 2.4) < 0.12)) glitchSlices(t < 0.6 ? 1 : 0.5);
	},
	/** 按钮点击过场：返回是否已经到了「切换」的时刻，并画叠加层。 */
	clickOverlay: function (name, t, dur) {
		var k = clamp(t / dur, 0, 1);
		switch (name) {
			case 'flash': ctx.fillStyle = 'rgba(255,255,255,' + (1 - k) + ')'; ctx.fillRect(0, 0, W, H); break;
			case 'static': drawNoise(1 - k); break;
			case 'glitch': if (k < 0.85) glitchSlices(1 - k); break;
			case 'shake': break;   // 抖动在 scene 绘制前处理
			case 'fade': ctx.fillStyle = 'rgba(0,0,0,' + (k < 0.5 ? k * 2 : (1 - k) * 2) + ')'; ctx.fillRect(0, 0, W, H); break;
			case 'zoom': break;
			case 'none': default: break;
		}
	},
	clickDuration: function (name) {
		switch (name) {
			case 'none': return 0.05;
			case 'fade': return 0.9;
			case 'zoom': return 0.7;
			default: return 0.55;
		}
	},
	clickSwitchAt: function (name) { return name === 'fade' ? 0.5 : (name === 'none' ? 0 : 0.4); },
	/** 电话字幕：返回本次实际要画的字符串 + 透明度 + 抖动。 */
	caption: function (name, line, lt) {
		var out = { s: line, a: 1, jx: 0, jy: 0, noise: 0 };
		switch (name) {
			case 'typewriter': out.s = line.substr(0, Math.floor(lt * (LANG === 'zh' ? 14 : 34))); break;
			case 'fade': out.a = clamp(lt / 0.5, 0, 1); break;
			case 'glitch':
				if (lt < 0.35) {
					var chars = line.split('');
					for (var i = 0; i < chars.length; i++) if (Math.random() < 0.25) chars[i] = String.fromCharCode(0x2591 + Math.floor(Math.random() * 3));
					out.s = chars.join(''); out.jx = (Math.random() - 0.5) * 6;
				}
				break;
			case 'static': out.noise = 0.35; break;
			case 'none': default: break;
		}
		return out;
	}
};
function flickerA(t) {
	// 一段固定的抖动表：亮 -> 闪几下 -> 稳
	var seq = [0, 1, 0.2, 1, 0, 0, 1, 0.5, 1, 0.1, 1, 1, 0.3, 1, 1, 1];
	if (t > 1.6) return 1;
	return seq[Math.floor(t * 10) % seq.length];
}

// ============================================================================
//  存档（localStorage）
// ============================================================================
var SAVE_KEY = 'fnafengine:' + ((G.meta && G.meta.name) || 'game');
function loadSave() {
	try { var s = JSON.parse(localStorage.getItem(SAVE_KEY) || '{}'); return (s && typeof s === 'object') ? s : {}; } catch (e) { return {}; }
}
function writeSave(s) { try { localStorage.setItem(SAVE_KEY, JSON.stringify(s)); } catch (e) {} }
var save = loadSave();
if (!save.night) save.night = 1;
if (!save.cleared) save.cleared = 0;
if (!save.custom) save.custom = {};

// ============================================================================
//  场景机 + 过场
// ============================================================================
var scene = null;
var fx = null;              // {name, t, dur, then, done}
var shake = 0;
function go(next) {
	if (scene && scene.exit) scene.exit();
	scene = next;
	scene.t = 0;
	if (scene.enter) scene.enter();
}
/**
 * 点击特效过场：先播特效，到 switchAt 那一刻执行 then。
 * `own` = 这颗按钮自己的点击音。
 *
 * 那一声怎么挑 [假设]：按钮自己的 > 全局「点击」 > 原来那套（雪花 / 故障特效配雪花声，别的配合成的咔哒）。
 * **设了点击音就只响点击音**，不再叠雪花声 —— 不然「开始游戏」默认是雪花特效，
 * 作者换了点击音点下去还是一阵沙沙，像是没换上（2026-09-12 之前就是这样）。
 */
function transition(effect, then, own) {
	effect = effect || 'none';
	fx = { name: effect, t: 0, dur: FX.clickDuration(effect), then: then, done: false, at: FX.clickSwitchAt(effect) };
	var A = G.audio || {};
	if ((own && AUD[own]) || (A.click && AUD[A.click])) sfx('click', 0.6, own);
	else if (effect === 'static' || effect === 'glitch') sfx('static', 0.5);
	else sfx('click', 0.6);
}
function busy() { return !!fx; }

var NIGHTS = 5;
var toyIds = Object.keys(G.toys || {});
var roomIds = (G.room_order && G.room_order.length) ? G.room_order.slice() : Object.keys(G.rooms || {});
roomIds = roomIds.filter(function (id) { return G.rooms && G.rooms[id]; });
function firstCam() {
	for (var i = 0; i < roomIds.length; i++) if (G.rooms[roomIds[i]].camera !== false) return roomIds[i];
	return roomIds[0] || null;
}
function nightLevels(n) {
	var lv = {};
	toyIds.forEach(function (id) {
		var t = G.toys[id];
		var arr = t.levels || [];
		lv[id] = clamp(Math.round(Number(arr[n - 1]) || 0), 0, 20);
	});
	return lv;
}

// ---------------------------------------------------------------- 加载
function Loading() {
	this.draw = function () {
		ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, H);
		text(S('loading'), W / 2, H / 2 - 30, 26, C.dim, 'center');
		roundRect(W / 2 - 200, H / 2 + 10, 400, 14, 4, '#151515', '#333');
		roundRect(W / 2 - 200, H / 2 + 10, 400 * loadProgress, 14, 4, C.key);
	};
}

// ---------------------------------------------------------------- 标志
function Logo() {
	var L = G.logo || {};
	var LY = L.layout || {};
	// 摆放：标志图锚在图框中心，标题 / 副标题是居中的字、锚在中心（见 eng_model.logo_layout）
	var lImg = lay(LY.image, W / 2, H * 0.4), lTitle = lay(LY.title, W / 2, H * 0.42), lSub = lay(LY.subtitle, W / 2, H * 0.74);
	var dur = Math.max(0.5, Number(L.duration) || 3);
	var self = this;
	var started = false;   // 第一次点击既是"跳过"也是解锁音频
	this.enter = function () {};
	this.update = function (dt) {
		if (started && self.t >= dur && !busy()) go(new Menu());
	};
	this.draw = function () {
		ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, H);
		var bg = frameImg(L.bg, self.t);
		if (bg) drawCover(bg, 0, 0, W, H);
		var im = frameImg(L, self.t);
		// 第一次点击之前不放特效：静态地把标志摆着 + 「点击开始」。
		// 这一下点击同时也是浏览器解锁音频的手势，缺了它后面全是哑的。
		var eff = started ? (L.effect || 'fade') : 'none';
		FX.entrance(eff, started ? self.t : 0, function (a, sc, clip) {
			ctx.save();
			ctx.globalAlpha = a;
			if (im) {
				// 图框 = 原来那块 W*0.6 x H*0.56，按 s 放大缩小、跟着锚点走
				var bw = W * 0.6 * lImg.s, bh = H * 0.56 * lImg.s;
				var r = fitRect(im.width, im.height, lImg.x - bw / 2, lImg.y - bh / 2, bw, bh);
				ctx.translate(r.x + r.w / 2, r.y + r.h / 2); ctx.scale(sc, sc);
				if (clip < 1) { ctx.beginPath(); ctx.rect(-r.w / 2, -r.h / 2, r.w * clip, r.h); ctx.clip(); }
				ctx.drawImage(im, -r.w / 2, -r.h / 2, r.w, r.h);
			} else {
				var title = L.title || (G.meta && G.meta.name) || 'FNAF';
				ctx.translate(lTitle.x, lTitle.y); ctx.scale(sc, sc);
				var shown = clip < 1 ? title.substr(0, Math.ceil(title.length * clip)) : title;
				text(shown, 0, 0, 72 * lTitle.s, C.ink, 'center');
			}
			ctx.restore();
			if (L.subtitle) text(L.subtitle, lSub.x, lSub.y, 26 * lSub.s, C.dim, 'center', 'normal', a);
		});
		if (!started) text(S('clicktostart'), W / 2, H * 0.9, 22, C.dim, 'center', 'normal', 0.6 + 0.4 * Math.sin(self.t * 4));
	};
	this.click = function () {
		unlockAudio();
		if (!started) { started = true; self.t = 0; return; }
		if (L.skip !== false && !busy()) go(new Menu());
	};
	this.key = function (e) { if (e.key === ' ' || e.key === 'Enter' || e.key === 'Escape') self.click(); };
}

// ---------------------------------------------------------------- 主菜单
function Menu() {
	var M = G.menu || {};
	var B = M.buttons || {};
	var self = this;
	var items = [
		{ id: 'start', label: (B.start && B.start.label) || (LANG === 'zh' ? '开始游戏' : 'START'), effect: B.start && B.start.effect, icon: img(B.start && B.start.icon) },
		{ id: 'custom', label: (B.custom && B.custom.label) || (LANG === 'zh' ? '自定义夜' : 'CUSTOM NIGHT'), effect: B.custom && B.custom.effect, icon: img(B.custom && B.custom.icon) },
		{ id: 'extras', label: (B.extras && B.extras.label) || (LANG === 'zh' ? '幕后' : 'EXTRAS'), effect: B.extras && B.extras.effect, icon: img(B.extras && B.extras.icon) },
		{ id: 'quit', label: (B.quit && B.quit.label) || (LANG === 'zh' ? '退出' : 'QUIT'), effect: B.quit && B.quit.effect, icon: img(B.quit && B.quit.icon) },
	];
	var hover = -1;
	var resetHold = 0, resetMsg = 0;
	var rects = [];
	// 摆放：标题左对齐、锚在第一行左端中线；四颗按钮左对齐、锚在字的左端中线（eng_model.menu_layout）
	var ML = M.layout || {};
	var lTitle = lay(ML.title, 80, 110);
	// **用图代替字**（用户令 2026-09-11）：放了图就只画图。图的左边中点 = 原来那行字的左端中线，
	// 按比例塞进框里 —— 标题框 = 原来折行的宽 x 160，按钮框 = 480 x 52（都乘 s）。
	// 跟 eng_stage.gd 的 _menu_title_img_rect / _menu_btn_rect 逐句对应，改一处要改两处。
	var titleIm = img(M.title_image);
	function fitIn(im, bw, bh) {
		if (!im.width || !im.height) return { w: bw, h: bh };
		var k = Math.min(bw / im.width, bh / im.height);
		return { w: im.width * k, h: im.height * k };
	}
	function titleRect() {
		var ts = lTitle.s, tw = Math.max(120, Math.min(W * 0.55 * ts, W - lTitle.x - 20));
		var sz = fitIn(titleIm, tw, 160 * ts);
		return { x: lTitle.x, y: lTitle.y - sz.h / 2, w: sz.w, h: sz.h };
	}
	function layout() {
		rects = [];
		var y0 = H * 0.42, gap = 62;
		for (var i = 0; i < items.length; i++) {
			var b = lay(ML[items[i].id], 80, y0 + i * gap);
			if (items[i].icon) {
				// 能点的那一条照旧 52 高；宽 = 图画出来的宽（至少 52，太窄的图也点得中）
				var sz = fitIn(items[i].icon, 480 * b.s, 52 * b.s);
				rects.push({ x: b.x, y: b.y - 26 * b.s, w: Math.max(sz.w, 52 * b.s), h: 52 * b.s, s: b.s, iw: sz.w, ih: sz.h });
				continue;
			}
			var w = Math.max(240 * b.s, textW(items[i].label, 40 * b.s) + 60 * b.s);
			rects.push({ x: b.x, y: b.y - 26 * b.s, w: w, h: 52 * b.s, s: b.s });
		}
	}
	this.enter = function () { layout(); setMusic(menuMusic()); };
	this.exit = function () {};
	this.update = function (dt) {
		if (keys['r'] || keys['R']) { resetHold += dt; if (resetHold >= 3) { resetHold = 0; save = { night: 1, cleared: save.cleared, custom: save.custom }; writeSave(save); resetMsg = 2.5; } }
		else resetHold = 0;
		if (resetMsg > 0) resetMsg -= dt;
	};
	this.draw = function () {
		ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, H);
		var bg = frameImg(M.bg, self.t);
		if (bg) drawCover(bg, 0, 0, W, H); else { ctx.fillStyle = '#050505'; ctx.fillRect(0, 0, W, H); }
		if ((M.ambient || 'static') === 'static') { drawNoise(0.06 + (Math.random() < 0.03 ? 0.25 : 0)); }
		vignette(0.55);
		if (titleIm) {
			var tr = titleRect();
			ctx.drawImage(titleIm, tr.x, tr.y, tr.w, tr.h);
		} else {
			var title = (G.meta && G.meta.name) || 'FNAF';
			// 折行宽跟着一起放大（整块等比缩放），但别让它伸出画布右边
			var ts = lTitle.s, tw = Math.max(120, Math.min(W * 0.55 * ts, W - lTitle.x - 20));
			var lines = wrapText(title, 54 * ts, tw);
			for (var i = 0; i < lines.length; i++) text(lines[i], lTitle.x, lTitle.y + i * 62 * ts, 54 * ts, C.ink, 'left');
		}
		for (var j = 0; j < items.length; j++) {
			var r = rects[j], bs = r.s;
			var on = hover === j;
			if (on) text('>>', r.x - 46 * bs, r.y + r.h / 2, 32 * bs, C.key, 'left');
			if (items[j].icon) {
				var iy = r.y + r.h / 2 - r.ih / 2;
				ctx.drawImage(items[j].icon, r.x, iy, r.iw, r.ih);
				// 悬停：同一张图用「变亮」再叠一遍（只亮有画的地方，透明处不会冒出一块框）
				if (on) { ctx.save(); ctx.globalCompositeOperation = 'lighter'; ctx.globalAlpha = 0.35; ctx.drawImage(items[j].icon, r.x, iy, r.iw, r.ih); ctx.restore(); }
			} else {
				text(items[j].label, r.x, r.y + r.h / 2, 40 * bs, on ? C.key : C.ink, 'left');
			}
			if (items[j].id === 'start' && save.night > 1) text(fmt(S('continue_'), save.night), r.x + 6 * bs, r.y + r.h + 4 * bs, 18 * bs, C.dim, 'left', 'normal');
		}
		if (save.cleared > 0) text(fmt(S('cleared'), save.cleared), W - 30, H - 30, 18, C.dim, 'right', 'normal');
		text(S('reset_hint'), 30, H - 30, 16, resetHold > 0 ? C.key : '#555', 'left', 'normal');
		if (resetMsg > 0) text(S('reset_done'), W / 2, H - 60, 22, C.good, 'center');
		if (M.ambient === 'glitch' && Math.random() < 0.02) glitchSlices(0.6);
	};
	// 悬停音：**换到另一颗上**才响一声，在同一颗上挪不响
	function hoverTo(i) {
		if (i !== hover && i >= 0) hoverSfx(B[items[i].id] && B[items[i].id].sound_hover);
		hover = i;
	}
	this.move = function (p) { var h = -1; for (var i = 0; i < rects.length; i++) if (inRect(p, rects[i])) h = i; hoverTo(h); };
	this.click = function (p) {
		if (busy()) return;
		self.move(p);
		if (hover < 0) return;
		var it = items[hover];
		unlockAudio();
		transition(it.effect || 'none', function () {
			if (it.id === 'start') startNight(save.night || 1);
			else if (it.id === 'custom') go(new CustomNight());
			else if (it.id === 'extras') go(new Extras());
			else if (it.id === 'quit') go(new Quit());
		}, B[it.id] && B[it.id].sound);
	};
	this.key = function (e) {
		if (e.key === 'ArrowDown') hoverTo((hover + 1) % items.length);
		else if (e.key === 'ArrowUp') hoverTo((hover - 1 + items.length) % items.length);
		else if (e.key === 'Enter' && hover >= 0) self.click({ x: rects[hover].x + 5, y: rects[hover].y + 5 });
	};
}

function startNight(n) {
	save.night = n; writeSave(save);
	go(new Intro(n, nightLevels(n)));
}

// ---------------------------------------------------------------- 每夜开场
function Intro(n, levels) {
	var self = this;
	var SC = (G.screens && G.screens.intro) || {};
	var sec = Math.max(0.5, Number(SC.seconds) || 3);
	this.enter = function () { setMusic(bgm('intro')); };
	this.update = function () { if (self.t >= sec) go(new Night(n, levels)); };
	this.draw = function () {
		ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, H);
		var im = frameImg(SC, self.t);
		if (im) drawFit(im, 0, 0, W, H);
		var label = n > 0 ? fmt(S('night'), n) : S('custom');
		var a = clamp(self.t / 0.8, 0, 1) * clamp((sec - self.t) / 0.6, 0, 1);
		text(label, W - 90, H * 0.42, 54, C.ink, 'right', 'bold', a);
		text((hourLabel(0)), W - 90, H * 0.42 + 64, 40, C.ink, 'right', 'normal', a);
	};
	this.click = function () { go(new Night(n, levels)); };
}
function hourLabel(h) {
	var N = G.night || {};
	var labels = N.hour_labels && N.hour_labels.length ? N.hour_labels : ['12 AM', '1 AM', '2 AM', '3 AM', '4 AM', '5 AM', '6 AM'];
	return labels[Math.min(h, labels.length - 1)] || (h + ' ' + S('ampm'));
}

// ---------------------------------------------------------------- 夜班（核心）
// 夜班画面上能挪的那几块（eng_model.hud_layout）。锚点：
//   clock 右端中线 / power「剩余电量」左端中线 / monitor 条子中心 / phone 框中心 /
//   map 框中心 / cam_label 左端中线 / rec 红点圆心
var HUDL = G.hud || {};
// 这几块**长什么样**（画字还是画图 + 字体）—— eng_model.hud_style()。
// 规矩只有一条：**说了画图、可图没放，就退回画字**，所以「3 点用图、别的点用字」也成立。
var HUDS = G.hud_style || {};
function hudSt(k) { return HUDS[k] || {}; }
function stPic(st, i) {
	var pics = st && st.pics;
	if (!pics || i < 0 || i >= pics.length) return null;
	var e = pics[i];
	var id = (e && typeof e === 'object') ? e.icon : e;
	return (st.mode === 'image' && id) ? (IMG[id] || null) : null;
}
function stIcon(st) {
	var id = st && st.icon;
	return (st && st.mode === 'image' && id) ? (IMG[id] || null) : null;
}
var L_CLOCK = lay(HUDL.clock, W - 30, 70), L_POWER = lay(HUDL.power, 30, H - 96),
	L_MON = lay(HUDL.monitor, W / 2, H - 25), L_PHONE = lay(HUDL.phone, W / 2, H - 117),
	L_MAP = lay(HUDL.map, W - 212, H - 185), L_CAM = lay(HUDL.cam_label, 30, 38),
	L_REC = lay(HUDL.rec, W - 40, 38);
function isDoorNode(id) { return id === 'door_L' || id === 'door_R'; }
function doorSide(id) { return id === 'door_L' ? 'L' : 'R'; }
function findDoor(room, side) {
	var ds = G.doors || [];
	for (var i = 0; i < ds.length; i++) if (ds[i].room === room && ds[i].side === side) return ds[i];
	return null;
}
/* ---------------------------------------------------------------- 地图
 * 平面图（用户令 2026-09-08：「几个监控比较近就画一个大房间放这几个监控；比较远就画走廊；
 * 像部落冲突进攻前显示的不可放兵区域一样」）。
 *
 * 做法 = 栅格化：每个监控点周围撑一块矩形（房间），页 4 的连线刷成一条带子（走廊），
 * 门线刷成通向保安室的带子（门廊），全部落到一张小网格上；矩形挨得近就自然并成一块大房间。
 * 然后把「有」和「没有」的交界描成墙：房间墙 WALL、走廊墙 INK、门廊墙 KEY、保安室 RED。
 * 配色抄 art/svg/gen_map.py。编辑器 page_rooms.gd 的预览是同一套算法（逐句对应）。 */
var MAPC = { bg: 'rgba(7,10,12,0.88)', ink: 'rgb(150,205,210)', wall: 'rgb(168,218,222)',
	hair: 'rgb(44,74,80)', dim: 'rgb(74,104,110)', key: 'rgb(232,168,92)', red: 'rgb(208,96,74)' };
var K_CORR = 1, K_DOOR = 2, K_ROOM = 3, K_OFFICE = 4;
/** 布局 + 栅格化。返回 {nodes: {id:{cx,cy,w,h}}, segs: [{x0,y0,x1,y1,k}], cell}。 */
function mapLayout(box) {
	var pts = [];
	var O = G.office || {};
	var opos = O.pos || { x: 0, y: 0 };
	pts.push({ id: 'office', x: Number(opos.x) || 0, y: Number(opos.y) || 0 });
	roomIds.forEach(function (id) { var r = G.rooms[id]; var p = r.pos || { x: 0, y: 0 }; pts.push({ id: id, x: Number(p.x) || 0, y: Number(p.y) || 0 }); });
	var minx = Infinity, miny = Infinity, maxx = -Infinity, maxy = -Infinity;
	pts.forEach(function (p) { minx = Math.min(minx, p.x); maxx = Math.max(maxx, p.x); miny = Math.min(miny, p.y); maxy = Math.max(maxy, p.y); });
	var bw = Math.max(1, maxx - minx), bh = Math.max(1, maxy - miny);
	// 最近邻距离（图单位）：中位数和最小值折中 —— 挨得最近的那一对会并成一间，别的分开
	var nn = [];
	for (var i = 0; i < pts.length; i++) {
		var best = Infinity;
		for (var j = 0; j < pts.length; j++) if (i !== j) best = Math.min(best, Math.hypot(pts[i].x - pts[j].x, pts[i].y - pts[j].y));
		if (isFinite(best)) nn.push(best);
	}
	nn.sort(function (a, b) { return a - b; });
	var cell = nn.length ? Math.min(nn[Math.floor(nn.length / 2)], nn[0] * 1.6) : 200;
	if (!(cell > 1)) cell = 200;
	// 房间块的尺寸 = **融合范围**：两块碰上了就并成一间大屋。
	// 用户令 2026-09-08 两道：先「扩大一倍」（1.0/0.74 -> 2.0/1.48），
	// 再「减小 20%」（x0.8 -> 1.60/1.184）。办公室那块同步。
	var rwU = cell * 1.60, rhU = cell * 1.184, owU = cell * 1.84, ohU = cell * 1.36, corU = cell * 0.30;
	var pad = 22;
	var s = Math.min((box.w - pad * 2) / (bw + owU), (box.h - pad * 2) / (bh + ohU));
	var ox = box.x + (box.w - bw * s) / 2, oy = box.y + (box.h - bh * s) / 2;
	var nodes = {};
	pts.forEach(function (p) {
		var isO = p.id === 'office';
		nodes[p.id] = { cx: ox + (p.x - minx) * s, cy: oy + (p.y - miny) * s, w: (isO ? owU : rwU) * s, h: (isO ? ohU : rhU) * s };
	});
	// ---- 栅格
	var gs = Math.max(3, cell / 6 * s);
	var nx = Math.max(1, Math.ceil(box.w / gs)), ny = Math.max(1, Math.ceil(box.h / gs));
	var mask = new Uint8Array(nx * ny);
	function fillRect(r, k) {
		var i0 = Math.max(0, Math.floor((r.cx - r.w / 2 - box.x) / gs)), i1 = Math.min(nx - 1, Math.floor((r.cx + r.w / 2 - box.x) / gs));
		var j0 = Math.max(0, Math.floor((r.cy - r.h / 2 - box.y) / gs)), j1 = Math.min(ny - 1, Math.floor((r.cy + r.h / 2 - box.y) / gs));
		for (var j = j0; j <= j1; j++) for (var i = i0; i <= i1; i++) {
			var cx = box.x + (i + 0.5) * gs, cy = box.y + (j + 0.5) * gs;
			if (Math.abs(cx - r.cx) <= r.w / 2 && Math.abs(cy - r.cy) <= r.h / 2 && mask[j * nx + i] < k) mask[j * nx + i] = k;
		}
	}
	function fillSpan(x0, y0, x1, y1, k) {
		var i0 = Math.max(0, Math.floor((Math.min(x0, x1) - box.x) / gs)), i1 = Math.min(nx - 1, Math.floor((Math.max(x0, x1) - box.x) / gs));
		var j0 = Math.max(0, Math.floor((Math.min(y0, y1) - box.y) / gs)), j1 = Math.min(ny - 1, Math.floor((Math.max(y0, y1) - box.y) / gs));
		for (var j = j0; j <= j1; j++) for (var i = i0; i <= i1; i++) if (mask[j * nx + i] < k) mask[j * nx + i] = k;
	}
	/* 走廊：**横一段 + 竖一段**，拐点上只有一个直角（用户令 2026-09-08）。
	 * 斜着拉一条带子的话，栅格化出来的墙是一级一级的台阶 —— 那就是"锯齿"。
	 * 全部走水平/垂直之后，整张图的墙只有横线和竖线。
	 * 先走长的那条轴：走廊从房间的长边出去，看着才像是从门口接出来的。 */
	function fillBand(a, b, width, k) {
		var hw = width / 2;
		var horizFirst = Math.abs(b.cx - a.cx) >= Math.abs(b.cy - a.cy);
		var ex = horizFirst ? b.cx : a.cx, ey = horizFirst ? a.cy : b.cy;   // 拐点
		fillSpan(a.cx - hw, a.cy - hw, ex + hw, ey + hw, k);
		fillSpan(ex - hw, ey - hw, b.cx + hw, b.cy + hw, k);
	}
	(G.edges || []).forEach(function (e) { if (nodes[e.a] && nodes[e.b]) fillBand(nodes[e.a], nodes[e.b], corU * s, K_CORR); });
	(G.doors || []).forEach(function (d) { if (nodes[d.room] && nodes.office) fillBand(nodes[d.room], nodes.office, corU * s, K_DOOR); });
	roomIds.forEach(function (id) { fillRect(nodes[id], K_ROOM); });
	fillRect(nodes.office, K_OFFICE);
	// ---- 描外墙：网格线两侧一边有一边没有就是墙，颜色跟着有的那一侧；同色连续段合并
	var segs = [];
	var j, i, a, b, run, runK, x0;
	for (j = 0; j <= ny; j++) {
		run = -1; runK = 0;
		for (i = 0; i <= nx; i++) {
			a = (j > 0 && i < nx) ? mask[(j - 1) * nx + i] : 0;
			b = (j < ny && i < nx) ? mask[j * nx + i] : 0;
			var k = ((a > 0) !== (b > 0)) ? (a || b) : 0;
			if (k !== runK) {
				if (runK) segs.push({ x0: box.x + run * gs, y0: box.y + j * gs, x1: box.x + i * gs, y1: box.y + j * gs, k: runK });
				run = i; runK = k;
			}
		}
	}
	for (i = 0; i <= nx; i++) {
		run = -1; runK = 0;
		for (j = 0; j <= ny; j++) {
			a = (i > 0 && j < ny) ? mask[j * nx + i - 1] : 0;
			b = (i < nx && j < ny) ? mask[j * nx + i] : 0;
			var k2 = ((a > 0) !== (b > 0)) ? (a || b) : 0;
			if (k2 !== runK) {
				if (runK) segs.push({ x0: box.x + i * gs, y0: box.y + run * gs, x1: box.x + i * gs, y1: box.y + j * gs, k: runK });
				run = j; runK = k2;
			}
		}
	}
	return { nodes: nodes, segs: segs, cell: cell * s, gs: gs };
}
var mapLayCache = null;
function mapLayoutCached(box) {
	if (!mapLayCache || mapLayCache.key !== box.x + ',' + box.y + ',' + box.w + ',' + box.h) {
		mapLayCache = mapLayout(box);
		mapLayCache.key = box.x + ',' + box.y + ',' + box.w + ',' + box.h;
	}
	return mapLayCache;
}
/** 画整张地图。cur = 当前机位；hover = 鼠标压着的房间。返回可点的矩形列表。 */
// 地图上那颗机位按钮（用户令 2026-09-12「每个监控地图每个房间应该是都有一个按钮
// 并且可以自定义材质」）。**跟 eng_map.gd 的 `_btn_rect` / `_draw_cam_btn` 逐句对应，改一处要改两处。**
//
// 尺寸：塞进那一格里（留 3 px 边），最大 CAMBTN.w x CAMBTN.h —— 地图整块才 376x270，
// 按钮再大就把墙线全盖住了。
var CAMBTN = { w: 52, h: 20, pad: 3, bar: 4, r: 3 };

function camBtnRect(r) {
	var w = Math.min(CAMBTN.w, Math.max(16, r.w - CAMBTN.pad * 2));
	var h = Math.min(CAMBTN.h, Math.max(10, r.h - CAMBTN.pad * 2));
	return { x: Math.round(r.cx - w / 2), y: Math.round(r.cy - h / 2), w: Math.round(w), h: Math.round(h) };
}

// state: 'cur' 正在看 / 'hover' 鼠标压着 / 'off' 这间没监控 / '' 平时
function drawCamBtn(b, room, state) {
	var mb = room.map_button || {}, on = state === 'cur';
	var pic = img(on && mb.icon_on ? mb.icon_on : mb.icon);
	if (pic) {
		drawFit(pic, b.x, b.y, b.w, b.h);
		// 只给了一张图：正在看的时候盖一层亮色（同门按钮那条规矩）
		if (on && !mb.icon_on) { ctx.save(); ctx.globalCompositeOperation = 'lighter'; ctx.globalAlpha = 0.35; drawFit(pic, b.x, b.y, b.w, b.h); ctx.restore(); }
		if (state === 'hover') { ctx.save(); ctx.globalAlpha = 0.25; ctx.fillStyle = '#fff'; ctx.fillRect(b.x, b.y, b.w, b.h); ctx.restore(); }
		if (state === 'off') { ctx.save(); ctx.globalAlpha = 0.55; ctx.fillStyle = '#000'; ctx.fillRect(b.x, b.y, b.w, b.h); ctx.restore(); }
		return;
	}
	// 默认那颗：深底 + 左边一道色条 + 编号（照本作平板上那套 CAM 按钮）
	var bg = state === 'cur' ? '#123028' : (state === 'hover' ? '#142c34' : (state === 'off' ? '#181a1c' : '#0e1c24'));
	var line = state === 'cur' ? '#78cd78' : (state === 'hover' ? '#78d2cd' : (state === 'off' ? '#424648' : '#347070'));
	ctx.save();
	roundRect(b.x + 0.5, b.y + 0.5, b.w - 1, b.h - 1, CAMBTN.r, bg, line, 1);
	ctx.fillStyle = line; ctx.fillRect(b.x + 1, b.y + 1, CAMBTN.bar, b.h - 2);
	ctx.restore();
	var code = room.code || '';
	if (code) text(code, b.x + CAMBTN.bar + 4, b.y + b.h / 2, Math.max(8, Math.min(12, b.h * 0.62)),
			state === 'cur' ? '#c8f5c8' : (state === 'off' ? MAPC.dim : MAPC.ink), 'left', 'normal');
	// 正在看：右上角一颗红点（照平板上那颗 REC）
	if (state === 'cur') { ctx.save(); ctx.fillStyle = 'rgba(255,64,64,0.85)'; ctx.beginPath(); ctx.arc(b.x + b.w - 4, b.y + 4, 2, 0, Math.PI * 2); ctx.fill(); ctx.restore(); }
}

function drawMapPlan(box, cur, hover) {
	var lay = mapLayoutCached({ x: box.x + 6, y: box.y + 6, w: box.w - 12, h: box.h - 12 });
	var N = lay.nodes;
	ctx.save();
	ctx.fillStyle = MAPC.bg; ctx.fillRect(box.x, box.y, box.w, box.h);
	ctx.strokeStyle = MAPC.hair; ctx.lineWidth = 1; ctx.strokeRect(box.x + 0.5, box.y + 0.5, box.w - 1, box.h - 1);
	var mi = img((G.camera || {}).map_image);
	if (mi) { ctx.globalAlpha = 0.85; drawFit(mi, box.x + 6, box.y + 6, box.w - 12, box.h - 12); ctx.globalAlpha = 1; }
	// 角标：房间数 + 比例尺（照 6F 那张的排法）
	text(roomIds.length + ' ROOM', box.x + box.w - 10, box.y + 12, 10, MAPC.dim, 'right', 'normal');
	var sx = box.x + 12, sy = box.y + box.h - 12, sl = Math.max(24, Math.min(60, lay.cell));
	ctx.strokeStyle = MAPC.hair; ctx.lineWidth = 1;
	ctx.beginPath(); ctx.moveTo(sx, sy); ctx.lineTo(sx + sl, sy);
	for (var k = 0; k <= 4; k++) { ctx.moveTo(sx + sl * k / 4, sy - 3); ctx.lineTo(sx + sl * k / 4, sy + 3); }
	ctx.stroke();
	// 当前机位 / 悬停：那一块地面亮起来
	var rects = [];
	roomIds.forEach(function (id) {
		var r = N[id]; if (!r) return;
		var room = G.rooms[id], hasCam = room.camera !== false;
		if (id === cur) { ctx.fillStyle = 'rgba(150,205,210,0.28)'; ctx.fillRect(r.cx - r.w / 2, r.cy - r.h / 2, r.w, r.h); }
		else if (id === hover) { ctx.fillStyle = 'rgba(150,205,210,0.12)'; ctx.fillRect(r.cx - r.w / 2, r.cy - r.h / 2, r.w, r.h); }
		// **命中区 = 那颗按钮**（看到的就是点到的）；没监控的那间画出来但点不动
		if (hasCam) { var cb = camBtnRect(r); rects.push({ x: cb.x, y: cb.y, w: cb.w, h: cb.h, id: id }); }
	});
	// 墙：按颜色分四批画
	var style = {};
	style[K_CORR] = [MAPC.ink, 1]; style[K_DOOR] = [MAPC.key, 1.5]; style[K_ROOM] = [MAPC.wall, 1.5]; style[K_OFFICE] = [MAPC.red, 2];
	[K_CORR, K_DOOR, K_ROOM, K_OFFICE].forEach(function (kind) {
		ctx.strokeStyle = style[kind][0]; ctx.lineWidth = style[kind][1];
		ctx.beginPath();
		lay.segs.forEach(function (sg) { if (sg.k !== kind) return; ctx.moveTo(Math.round(sg.x0) + 0.5, Math.round(sg.y0) + 0.5); ctx.lineTo(Math.round(sg.x1) + 0.5, Math.round(sg.y1) + 0.5); });
		ctx.stroke();
	});
	// 每间房一颗机位按钮（编号印在按钮上）
	roomIds.forEach(function (id) {
		var r = N[id]; if (!r) return;
		var room = G.rooms[id], hasCam = room.camera !== false;
		var st = !hasCam ? 'off' : (id === cur ? 'cur' : (id === hover ? 'hover' : ''));
		drawCamBtn(camBtnRect(r), room, st);
	});
	var o = N.office;
	if (o) text(S('you'), o.cx, o.cy, Math.max(9, Math.min(13, o.h * 0.38)), MAPC.red, 'center');
	ctx.restore();
	return rects;
}

function Night(n, levels) {
	var self = this;
	var N = G.night || {}, P = G.power || {}, CAM = G.camera || {}, O = G.office || {};
	var hours = Math.max(1, Math.round(Number(N.hours) || 6));
	var hourSec = Math.max(1, Number(N.hour_seconds) || 60);
	var powerOn = P.enabled !== false;
	// 监控怎么翻上来 / 放下去（用户令 2026-09-12「添加监控上下翻动触发条件」）：
	//   click 点那条「监控」（原来的样子） / hover 鼠标碰到就翻（本作正片和 boss 战的手感） / both 两个都算
	// 认不出来的字一律当 click —— 旧作品没有这一项，手改坏的 JSON 也不会把监控变成翻不动的
	var flipBy = (CAM.flip_by === 'hover' || CAM.flip_by === 'both') ? CAM.flip_by : 'click';
	var flipKey = CAM.flip_key !== false;
	this.night = n; this.levels = levels;
	this.hour = 0; this.hourT = 0;
	this.power = powerOn ? clamp(Number(P.start) || 100, 1, 100) : 100;
	// 只有门，**没有灯**（用户令 2026-09-11「删除灯按钮 不需要灯」）：门口的玩偶门开着就看得见
	this.doors = { L: { closed: false }, R: { closed: false } };
	this.camUp = false; this.camId = firstCam();
	this.flip = 0; this.flipping = 0;          // flipping: -1 放下 / 1 举起 / 0 无
	this.pan = 0.5; this.panTarget = 0.5;
	this.toys = {};
	this.blackout = null;
	this.staticT = 0;
	this.over = false;
	this.warn = 0;
	this.doorHit = { L: 0, R: 0 };
	this.mapBox = { x: L_MAP.x - 188 * L_MAP.s, y: L_MAP.y - 135 * L_MAP.s, w: 376 * L_MAP.s, h: 270 * L_MAP.s };
	this.map = null;
	this.phone = new Phone(n);
	this.hoverBtn = null;
	// 悬停翻监控的**武装**：翻完鼠标多半还压在条子上，不先移开的话下一次 mousemove
	// 又翻回去，平板会疯狂上下抽。同 code/cam.gd 的 _armed（那边是 mouse_exited 重新武装）
	this.stripArm = true;

	toyIds.forEach(function (id) {
		var toy = G.toys[id];
		var lv = levels[id] || 0;
		var start = toy.start && (G.rooms[toy.start] || isDoorNode(toy.start)) ? toy.start : null;
		if (!start) {
			// 起点没设：拿路径里第一条边的起点
			if (toy.path && toy.path.length) start = toy.path[0].from;
		}
		if (!start) return;
		self.toys[id] = { node: start, prev: null, edge: null, timer: 0, visited: [start], phase: Math.random() * 10, blockedFlash: 0, level: lv };
		toyEnter(self.toys[id], toy, start, true);
	});

	function toyEnter(ts, toy, node, first) {
		ts.prev = first ? null : ts.node;
		ts.node = node;
		if (ts.visited.indexOf(node) < 0) ts.visited.push(node);
		if (isDoorNode(node)) {
			var d = findDoor(ts.prev, doorSide(node));
			var wait = d ? Number(d.wait) : 5;
			if (!(wait > 0)) wait = 5;
			ts.timer = wait * rnd(d && d.wait_rand);
			ts.edge = null;
		} else {
			pickEdge(ts, toy);
			if (first) ts.timer += Math.random() * 3;   // 别在第 0 秒就全体动身
		}
	}
	function pickEdge(ts, toy) {
		var outs = (toy.path || []).filter(function (e) { return e.from === ts.node; });
		if (!outs.length) { ts.edge = null; ts.timer = 4; return; }
		var sum = 0;
		outs.forEach(function (e) { sum += Math.max(0, Number(e.weight) || 0); });
		var e = null;
		if (sum <= 0) e = outs[Math.floor(Math.random() * outs.length)];
		else {
			var r = Math.random() * sum;
			for (var i = 0; i < outs.length; i++) { r -= Math.max(0, Number(outs[i].weight) || 0); if (r <= 0) { e = outs[i]; break; } }
			if (!e) e = outs[outs.length - 1];
		}
		ts.edge = e;
		var tm = Number(e.time); if (!(tm > 0)) tm = 5;
		ts.timer = Math.max(0.3, tm * rnd(e.rand));
	}
	function blockedTarget(ts, toy) {
		var mode = toy.blocked || 'previous';
		var cand;
		if (mode === 'start' && toy.start && !isDoorNode(toy.start)) cand = toy.start;
		else if (mode === 'random') {
			var rooms = ts.visited.filter(function (v) { return !isDoorNode(v); });
			cand = rooms.length ? rooms[Math.floor(Math.random() * rooms.length)] : null;
		} else cand = ts.prev && !isDoorNode(ts.prev) ? ts.prev : null;
		if (!cand) cand = (toy.start && !isDoorNode(toy.start)) ? toy.start : (ts.visited[0] || ts.node);
		return cand;
	}
	function toyTick(id, ts, toy, dt) {
		var lv = self.blackout && P.blackout_toy === id ? 20 : ts.level;
		if (ts.blockedFlash > 0) ts.blockedFlash -= dt;
		if (lv <= 0 && !isDoorNode(ts.node)) return;
		ts.timer -= dt;
		if (ts.timer > 0) return;
		if (isDoorNode(ts.node)) {
			var side = doorSide(ts.node);
			if (self.doors[side].closed) {
				ts.blockedFlash = 0.8;
				self.doorHit[side] = 0.6;
				sfx('blocked', 0.7);
				toyEnter(ts, toy, blockedTarget(ts, toy));
			} else {
				attack(id);
			}
			return;
		}
		if (!ts.edge) { pickEdge(ts, toy); return; }
		var roll = 1 + Math.floor(Math.random() * 20);
		if (roll <= lv) {
			var to = ts.edge.to;
			if (to === ts.node) { pickEdge(ts, toy); return; }
			if (self.camUp && (self.camId === ts.node || self.camId === to) && (toy.move_effect || 'static') !== 'none') {
				self.staticT = Math.max(self.staticT, 0.5);
				sfx('static', 0.35);
			}
			toyEnter(ts, toy, to);
		} else pickEdge(ts, toy);
	}
	function attack(id) {
		if (self.over) return;
		self.over = true;
		stopAllLoops();
		go(new Jumpscare(id, n));
	}
	function usage() {
		var u = 1;
		if (self.doors.L.closed) u++; if (self.doors.R.closed) u++;
		if (self.camUp) u++;
		return Math.min(5, u);
	}
	function drainPerSec() {
		var D = P.drain || {};
		var d = Number(D.base); if (!(d >= 0)) d = 0.1;
		var dd = Number(D.door); if (!(dd >= 0)) dd = 0.13;
		var dc = Number(D.cam); if (!(dc >= 0)) dc = 0.1;
		return d + dd * ((self.doors.L.closed ? 1 : 0) + (self.doors.R.closed ? 1 : 0)) + dc * (self.camUp ? 1 : 0);
	}
	function startBlackout() {
		self.blackout = { t: 0, until: rnd(P.blackout_seconds || [10, 25]) };
		self.doors.L.closed = self.doors.R.closed = false;
		if (self.camUp) { self.camUp = false; self.flipping = 0; self.flip = 0; }
		self.phone.hangup();
		stopLoop('ambient');
		// 断电 = 整间屋一起没声 [假设]：环境音原来就停，夜班音乐跟着停
		setMusic(null);
		sfx('power_out', 0.9);
	}
	// 夜班音乐：第 n 夜那首；自定义夜（n = 0）用 custom 那首
	this.enter = function () { ambientStart(); setMusic(bgm(n > 0 ? 'night_' + n : 'custom')); };
	// **环境音在这儿停**：原来没停，被抓了之后跳杀、结算、回到主菜单一路都还在响
	this.exit = function () { self.phone.hangup(); stopLoop('ambient'); };
	this.update = function (dt) {
		if (self.over) return;
		self.t += dt;
		// 时钟
		self.hourT += dt;
		if (self.hourT >= hourSec) {
			self.hourT -= hourSec; self.hour++;
			if (self.hour >= hours) { self.over = true; stopAllLoops(); go(new SixAM(n)); return; }
		}
		// 电
		if (powerOn && !self.blackout) {
			self.power -= drainPerSec() * dt;
			if (self.power <= 0) { self.power = 0; startBlackout(); }
		}
		if (self.blackout) {
			self.blackout.t += dt;
			if (self.blackout.t >= self.blackout.until && P.blackout_toy && G.toys[P.blackout_toy]) { attack(P.blackout_toy); return; }
		}
		// 鼠标滑出画布：重新武装。不然贴着底边滑出去再滑回条子上那一下翻不动
		if (!mouse.inside) self.stripArm = true;
		// 平板翻转
		if (self.flipping !== 0) {
			var fs = Math.max(0.05, Number(CAM.flip_seconds) || 0.35);
			self.flip += dt / fs * self.flipping;
			if (self.flip >= 1) { self.flip = 1; self.flipping = 0; self.camUp = true; }
			if (self.flip <= 0) { self.flip = 0; self.flipping = 0; self.camUp = false; }
		}
		// 视角平移
		self.panTarget = mouse.inside ? clamp((mouse.x - W * 0.15) / (W * 0.7), 0, 1) : self.panTarget;
		self.pan += (self.panTarget - self.pan) * Math.min(1, dt * 5);
		// 玩偶
		toyIds.forEach(function (id) { var ts = self.toys[id]; if (ts) toyTick(id, ts, G.toys[id], dt); });
		if (self.over) return;
		if (self.staticT > 0) self.staticT -= dt;
		if (self.doorHit.L > 0) self.doorHit.L -= dt;
		if (self.doorHit.R > 0) self.doorHit.R -= dt;
		self.phone.update(dt);
	};

	// ---- 办公室
	function officeGeom() {
		var fr = frameImg(O, self.t);
		var ow = Number(O.w) || (fr ? fr.width : 1280), oh = Number(O.h) || (fr ? fr.height : 720);
		if (fr) { ow = fr.width; oh = fr.height; }
		var s = H / oh, dw = ow * s;
		var ox = dw <= W ? (W - dw) / 2 : -(dw - W) * (O.pan === false ? 0.5 : self.pan);
		return { fr: fr, w: ow, h: oh, s: s, dw: dw, ox: ox };
	}
	function overlay(set, g, t) {
		var im = frameImg(set, t == null ? self.t : t);
		if (im) ctx.drawImage(im, g.ox, 0, g.dw, H);
	}
	function btnRect(r, g, defW, defH) {
		var w = Number(r && r.w) || defW, h = Number(r && r.h) || defH;
		var cx = Number(r && r.x), cy = Number(r && r.y);
		// cx / cy / rot 给「转过的按钮」用：画的时候绕中心转，点的时候按转过的矩形算（inRot），
		// **看到的就是点得到的**。rot 是弧度（数据里存的是度）。
		return { x: g.ox + cx * g.s - w * g.s / 2, y: cy * g.s - h * g.s / 2, w: w * g.s, h: h * g.s,
			cx: g.ox + cx * g.s, cy: cy * g.s, rot: (Number(r && r.rot) || 0) * Math.PI / 180 };
	}
	function doorButtons(g) {
		var out = [];
		['L', 'R'].forEach(function (side) {
			var d = (O.doors && O.doors[side]) || {};
			var defx = side === 'L' ? g.w * 0.28 : g.w * 0.72;
			var db = d.button || { x: defx, y: g.h * 0.3 };
			out.push({ kind: 'door', side: side, r: btnRect(db, g, 110, 90), icon: db.icon, iconOn: db.icon_on });
		});
		return out;
	}
	function drawToyAtDoor(side, g) {
		toyIds.forEach(function (id) {
			var ts = self.toys[id];
			if (!ts || ts.node !== 'door_' + side) return;
			var toy = G.toys[id];
			var nd = toy.nodes && toy.nodes['door_' + side];
			var im = nd ? frameImg(nd, self.t + ts.phase) : null;
			var sc = nd && Number(nd.scale) > 0 ? Number(nd.scale) : 1;
			var x = nd && nd.x != null ? Number(nd.x) : (side === 'L' ? g.w * 0.16 : g.w * 0.84);
			var y = nd && nd.y != null ? Number(nd.y) : g.h * 0.55;
			if (!im) {
				im = img(toy.icon) || frameImg(toy.jumpscare, 0);
				if (im) sc = (g.h * 0.45) / im.height;
			}
			if (!im) return;
			var dw = im.width * sc * g.s, dh = im.height * sc * g.s;
			drawTurned(im, g.ox + x * g.s, y * g.s, dw, dh, nd && nd.rot, !!(nd && nd.flip));
		});
	}
	function drawOffice() {
		var g = officeGeom();
		ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, H);
		if (self.blackout) {
			var bo = frameImg(O.blackout, self.t);
			if (bo) ctx.drawImage(bo, g.ox, 0, g.dw, H);
			else if (g.fr) { ctx.save(); ctx.globalAlpha = 0.12; ctx.drawImage(g.fr, g.ox, 0, g.dw, H); ctx.restore(); }
			// 断电时门口的家伙偶尔亮一下眼睛（闪烁）
			if (Math.random() < 0.15) { ctx.save(); ctx.globalAlpha = 0.5; drawToyAtDoor('L', g); drawToyAtDoor('R', g); ctx.restore(); }
		} else {
			if (g.fr) ctx.drawImage(g.fr, g.ox, 0, g.dw, H);
			else { ctx.fillStyle = '#111'; ctx.fillRect(0, 0, W, H); text('OFFICE', W / 2, H / 2, 40, '#333', 'center'); }
			['L', 'R'].forEach(function (side) {
				var d = (O.doors && O.doors[side]) || {};
				// 没有灯了：玩偶站到门口就直接画出来；**门关着就不画** —— 不靠关门图去盖：
				// 门口那张图摆得比门洞宽的话（示例工程就是），关门图盖不全，身子会从卷帘旁边露出来
				if (!self.doors[side].closed) drawToyAtDoor(side, g);
				if (self.doors[side].closed) {
					if (frames(d.closed).length) overlay(d.closed, g);
					else {
						// 没给卷帘图就画一块暗板
						var a = d.area || { x: side === 'L' ? g.w * 0.16 : g.w * 0.84, y: g.h * 0.5, w: g.w * 0.16, h: g.h * 0.8 };
						ctx.fillStyle = 'rgba(20,20,24,0.96)';
						ctx.fillRect(g.ox + (a.x - a.w / 2) * g.s, (a.y - a.h / 2) * g.s, a.w * g.s, a.h * g.s);
					}
				}
			});
		}
		// 按钮
		var btns = doorButtons(g);
		btns.forEach(function (b) {
			var on = self.doors[b.side].closed;
			var hot = self.hoverBtn === b.kind + b.side;
			var col = self.blackout ? '#333' : (on ? '#4caf50' : '#a83232');
			var R = b.r;
			ctx.save();
			// 转过的按钮：绕它自己的中心转。没转就一句都不多画（旧项目一模一样）
			if (R.rot) { ctx.translate(R.cx, R.cy); ctx.rotate(R.rot); ctx.translate(-R.cx, -R.cy); }
			// 自己的图标：平时 icon，按下之后 icon_on；只有 icon 的话按下时盖一层颜色
			var ic = img(on && b.iconOn ? b.iconOn : b.icon);
			if (ic) {
				if (self.blackout) ctx.globalAlpha = 0.35;
				ctx.drawImage(ic, R.x, R.y, R.w, R.h);
				ctx.globalAlpha = 1;
				if (on && !img(b.iconOn) && !self.blackout) {
					ctx.fillStyle = 'rgba(76,175,80,0.35)';
					ctx.fillRect(R.x, R.y, R.w, R.h);
					ctx.strokeStyle = col; ctx.lineWidth = 4; ctx.strokeRect(R.x, R.y, R.w, R.h);
				}
				if (hot) { ctx.strokeStyle = '#fff'; ctx.lineWidth = 3; ctx.strokeRect(R.x, R.y, R.w, R.h); }
			} else {
				roundRect(R.x, R.y, R.w, R.h, 8, col, hot ? '#fff' : 'rgba(0,0,0,0.6)', 3);
				text(S('door'), R.x + R.w / 2, R.y + R.h / 2, Math.max(14, R.h * 0.3), '#111', 'center');
			}
			if (b.kind === 'door' && self.doorHit[b.side] > 0) { ctx.fillStyle = 'rgba(255,255,255,' + (self.doorHit[b.side] * 0.5) + ')'; ctx.fillRect(R.x, R.y, R.w, R.h); }
			ctx.restore();
		});
		vignette(0.6);
	}
	// ---- 监控
	function camGeom() {
		var room = self.camId ? G.rooms[self.camId] : null;
		var fr = room ? frameImg(room, self.t) : null;
		var iw = fr ? fr.width : 1280, ih = fr ? fr.height : 720;
		var r = fitRect(iw, ih, 0, 0, W, H);
		r.fr = fr; r.room = room;
		return r;
	}
	function drawToysInRoom(r) {
		toyIds.forEach(function (id) {
			var ts = self.toys[id];
			if (!ts || ts.node !== self.camId) return;
			var toy = G.toys[id];
			var nd = toy.nodes && toy.nodes[self.camId];
			if (!nd) return;
			var im = frameImg(nd, self.t + ts.phase);
			if (!im) return;
			var sc = Number(nd.scale) > 0 ? Number(nd.scale) : 1;
			var dw = im.width * sc * r.s, dh = im.height * sc * r.s;
			var cx = r.x + Number(nd.x || 0) * r.s, cy = r.y + Number(nd.y || 0) * r.s;
			drawTurned(im, cx, cy, dw, dh, nd.rot, !!nd.flip);
		});
	}
	function drawMap() {
		self.mapRects = drawMapPlan(self.mapBox, self.camId, self.hoverBtn === 'map' ? self.hoverMapId : null);
	}
	function drawCamera() {
		var r = camGeom();
		ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, H);
		var room = r.room;
		var dead = !room || room.camera === false;
		if (!dead && r.fr) ctx.drawImage(r.fr, r.x, r.y, r.w, r.h);
		if (!dead) drawToysInRoom(r);
		if (dead) { drawNoise(0.9); text(S('nosignal'), W / 2, H / 2, 48, C.ink, 'center'); }
		else {
			drawNoise(0.07 + (CAM.static === false ? 0 : 0.05) + (self.staticT > 0 ? clamp(self.staticT / 0.5, 0, 1) * 0.85 : 0));
			drawScanlines(0.6);
		}
		// 左上角：机位编号 + 房名
		var label = room ? ((S('cam') + ' ' + (room.code || '')).trim() + '  ' + (room.name || '')) : '';
		text(label, L_CAM.x, L_CAM.y, 26 * L_CAM.s, C.ink, 'left');
		if (Math.floor(self.t * 2) % 2 === 0) { ctx.fillStyle = '#e33'; ctx.beginPath(); ctx.arc(L_REC.x, L_REC.y, 8 * L_REC.s, 0, Math.PI * 2); ctx.fill(); }
		text('REC', L_REC.x - 18 * L_REC.s, L_REC.y, 18 * L_REC.s, C.ink, 'right');
		drawMap();
	}
	function drawHUD() {
		// 右上：时间 + 第几夜。图片模式下那张图**顶着字的位置**画：右边缘对齐锚点、
		// 高度就是字高（44），这样换成图之后摆放台上摆的位置一点不用重调
		var cs = L_CLOCK.s;
		var ck = hudSt('clock');
		withFont(ck.font, function () {
			var pic = stPic(ck, self.hour);
			if (pic) imgH(pic, L_CLOCK.x, L_CLOCK.y, 44 * cs, 'right');
			else text(hourLabel(self.hour), L_CLOCK.x, L_CLOCK.y, 44 * cs, C.ink, 'right');
			text(n > 0 ? fmt(S('night'), n) : S('custom'), L_CLOCK.x, L_CLOCK.y + 46 * cs, 22 * cs, C.dim, 'right', 'normal');
		});
		// 左下：电量
		if (powerOn) {
			var ps = L_POWER.s;
			var pc = Math.max(0, Math.ceil(self.power));
			var u = usage();
			var pw = hudSt('power'), ug = hudSt('usage'), ui = hudSt('usage_icon');
			withFont(pw.font, function () {
				// 百分数永远是字（数字是活的，图钉不住）：图换掉的是它前面那几个字
				var pi = stIcon(pw);
				if (pi) {
					var w = imgH(pi, L_POWER.x, L_POWER.y, 22 * ps, 'left');
					text(' ' + pc + '%', L_POWER.x + w, L_POWER.y, 22 * ps, pc < 20 ? C.bad : C.ink, 'left', 'normal');
				} else {
					text(S('power') + ': ' + pc + '%', L_POWER.x, L_POWER.y, 22 * ps, pc < 20 ? C.bad : C.ink, 'left', 'normal');
				}
			});
			withFont(ug.font, function () {
				var gi = stIcon(ug);
				if (gi) imgH(gi, L_POWER.x, L_POWER.y + 32 * ps, 18 * ps, 'left');
				else text(S('usage') + ':', L_POWER.x, L_POWER.y + 32 * ps, 18 * ps, C.dim, 'left', 'normal');
			});
			// 那排格子：一档一张图（耗 u 格 = pics[u - 1]）。没这一档的图就画默认那几格
			var bar = stPic(ui, u - 1);
			if (bar) imgH(bar, L_POWER.x + 80 * ps, L_POWER.y + 32 * ps, 20 * ps, 'left');
			else for (var i = 0; i < 5; i++) {
				ctx.fillStyle = i < u ? (i >= 3 ? C.bad : (i === 2 ? C.key : C.good)) : 'rgba(255,255,255,0.12)';
				ctx.fillRect(L_POWER.x + (80 + i * 22) * ps, L_POWER.y + 22 * ps, 16 * ps, 20 * ps);
			}
		}
		// 底部：监控条
		if (!self.blackout) {
			var strip = camStrip();
			roundRect(strip.x, strip.y, strip.w, strip.h, 4 * L_MON.s, self.hoverBtn === 'cam' ? 'rgba(255,255,255,0.18)' : 'rgba(255,255,255,0.08)', 'rgba(255,255,255,0.35)', 1);
			text(S('monitor'), strip.x + strip.w / 2, strip.y + strip.h / 2, 18 * L_MON.s, C.ink, 'center', 'normal');
		}
		self.phone.draw();
	}
	function camStrip() { return { x: L_MON.x - 260 * L_MON.s, y: L_MON.y - 15 * L_MON.s, w: 520 * L_MON.s, h: 30 * L_MON.s }; }
	this.draw = function () {
		if (self.camUp && self.flipping === 0) drawCamera();
		else drawOffice();
		// 翻转：一块从下往上的黑
		if (self.flipping !== 0 || (self.flip > 0 && self.flip < 1)) {
			var k = self.flip;
			ctx.fillStyle = '#000';
			ctx.fillRect(0, H - H * k, W, H * k);
			drawNoise(0.4 * k);
		}
		drawHUD();
	};
	// ---- 输入
	function hitTest(p) {
		if (!self.camUp || self.flipping !== 0) {
			var g = officeGeom();
			var btns = doorButtons(g);
			for (var i = 0; i < btns.length; i++) if (inRot(p, btns[i].r)) return { kind: btns[i].kind, side: btns[i].side };
		} else if (self.mapRects) {
			for (var j = 0; j < self.mapRects.length; j++) if (inRect(p, self.mapRects[j])) return { kind: 'map', id: self.mapRects[j].id };
		}
		if (inRect(p, camStrip()) && !self.blackout) return { kind: 'cam' };
		if (self.phone.hit(p)) return { kind: 'phone' };
		return null;
	}
	// 门按钮 / 地图上的机位按钮各自算一颗：从一颗换到另一颗才响
	var hoverKey = null;
	this.move = function (p) {
		var h = hitTest(p);
		self.hoverBtn = h ? (h.kind === 'map' ? 'map' : h.kind + (h.side || '')) : null;
		self.hoverMapId = h && h.kind === 'map' ? h.id : null;
		var hk = h && (h.kind === 'door' || h.kind === 'map') ? h.kind + (h.side || h.id || '') : null;
		if (hk && hk !== hoverKey) hoverSfx();
		hoverKey = hk;
		// 压在条子上没有：走 hitTest 的结果而不是自己再算一遍 inRect，这样断电（条子不画）
		// 和「地图压在条子上面」两种情况都跟点击是同一套判定
		var onStrip = !!h && h.kind === 'cam';
		if (!onStrip) self.stripArm = true;
		else if (flipBy !== 'click' && self.stripArm) { self.stripArm = false; toggleCam(); }
	};
	/** 关 / 开一扇门 + 那一声（门按钮自己的关门音 / 开门音 > 全局 door / door_open > 合成） */
	function toggleDoor(side) {
		var d = self.doors[side];
		d.closed = !d.closed;
		var DB = (O.doors && O.doors[side] && O.doors[side].button) || {};
		if (d.closed) sfx('door', 0.8, DB.sound);
		else sfx('door_open', 0.8, DB.sound_open);
	}
	/** 切到某一台（地图按钮自己的声音 > 全局 cam_switch > 合成） */
	function camSfx(id) {
		var MB = (G.rooms[id] && G.rooms[id].map_button) || {};
		sfx('cam_switch', 0.5, MB.sound);
	}
	function toggleCam() {
		if (self.blackout || self.over) return;
		if (self.flipping !== 0) return;
		self.flipping = self.camUp ? -1 : 1;
		sfx(self.camUp ? 'cam_close' : 'cam_open', 0.6);
	}
	this.click = function (p) {
		if (self.over) return;
		unlockAudio();
		var h = hitTest(p);
		if (!h) return;
		if (h.kind === 'cam') { if (flipBy !== 'hover') toggleCam(); }
		else if (h.kind === 'door') { if (self.blackout) return; toggleDoor(h.side); }
		else if (h.kind === 'map') { if (h.id !== self.camId) { self.camId = h.id; self.staticT = Math.max(self.staticT, 0.25); camSfx(h.id); } }
		else if (h.kind === 'phone') self.phone.hangup();
	};
	this.key = function (e) {
		// 关掉键盘翻监控之后空格照样 preventDefault：不拦的话浏览器会把页面往下滚
		if (e.key === ' ' || e.key === 'c' || e.key === 'C') { if (flipKey) toggleCam(); e.preventDefault(); }
		else if (e.key === 'a' || e.key === 'A') { if (!self.camUp && !self.blackout) toggleDoor('L'); }
		else if (e.key === 'd' || e.key === 'D') { if (!self.camUp && !self.blackout) toggleDoor('R'); }
		else if (e.key === 'Escape') { self.phone.hangup(); }
		else if (self.camUp && /^[1-9]$/.test(e.key)) { var idx = parseInt(e.key, 10) - 1; if (roomIds[idx] && G.rooms[roomIds[idx]].camera !== false && roomIds[idx] !== self.camId) { self.camId = roomIds[idx]; self.staticT = 0.25; camSfx(roomIds[idx]); } }
	};
}

// ---------------------------------------------------------------- 电话
function Phone(n) {
	var self = this;
	var PH = G.phone || {};
	var cfg = (n > 0 && PH.nights && PH.nights[n - 1]) ? PH.nights[n - 1] : null;
	this.lines = cfg ? (cfg.lines || []).map(function (l) { return String(l); }).filter(function (l) { return l.trim().length; }) : [];
	this.effect = cfg ? (cfg.effect || 'typewriter') : 'none';
	this.delay = cfg ? Math.max(0, Number(cfg.delay) || 0) : 0;
	this.audio = cfg ? cfg.audio : null;
	this.lineSec = Math.max(0.5, Number(PH.line_seconds) || 4);
	this.ring = PH.ring !== false;
	this.active = !!(this.lines.length || (this.audio && AUD[this.audio]));
	this.started = false; this.t = 0; this.idx = 0; this.lineT = 0; this.audioEl = null;
	this.ringT = 0;
	function lineDur(s) { return Math.max(self.lineSec, s.length * (LANG === 'zh' ? 0.13 : 0.055)); }
	this.update = function (dt) {
		if (!self.active) return;
		self.t += dt;
		if (!self.started) {
			if (self.ring && self.ringT <= 0 && self.t < self.delay) { sfx('phone_ring', 0.5); self.ringT = 1.4; }
			if (self.ringT > 0) self.ringT -= dt;
			if (self.t >= self.delay) {
				self.started = true; self.idx = 0; self.lineT = 0;
				if (self.audio && AUD[self.audio]) self.audioEl = playFile(self.audio, 1, false);
			}
			return;
		}
		self.lineT += dt;
		if (self.idx < self.lines.length && self.lineT >= lineDur(self.lines[self.idx])) { self.idx++; self.lineT = 0; }
		if (self.idx >= self.lines.length) {
			if (!self.audioEl || self.audioEl.ended || self.audioEl.paused) self.active = false;
		}
	};
	this.hangup = function () {
		self.active = false;
		if (self.audioEl) { try { self.audioEl.pause(); } catch (e) {} self.audioEl = null; }
	};
	// 框子跟着 hud.phone 走（锚在框中心）；里面的字、挂断键都按 s 一起缩放
	var ks = L_PHONE.s;
	this.box = function () { return { x: L_PHONE.x - 440 * ks, y: L_PHONE.y - 59 * ks, w: 880 * ks, h: 118 * ks }; };
	this.hit = function (p) { if (!self.active || !self.started) return false; var b = self.box(); return inRect(p, { x: b.x + b.w - 120 * ks, y: b.y, w: 120 * ks, h: 30 * ks }); };
	this.draw = function () {
		if (!self.active) return;
		var b = self.box();
		if (!self.started) {
			if (self.ringT > 0.7) text('☎ ' + S('phone'), b.x + b.w / 2, b.y + 46 * ks, 22 * ks, C.key, 'center');
			return;
		}
		var line = self.idx < self.lines.length ? self.lines[self.idx] : '';
		if (!line) return;
		var cap = FX.caption(self.effect, line, self.lineT);
		roundRect(b.x, b.y, b.w, b.h, 6 * ks, 'rgba(0,0,0,0.62)', 'rgba(255,255,255,0.18)', 1);
		if (cap.noise > 0) { ctx.save(); ctx.beginPath(); ctx.rect(b.x, b.y, b.w, b.h); ctx.clip(); drawNoise(cap.noise); ctx.restore(); }
		var lines = wrapText(cap.s, 22 * ks, b.w - 60 * ks);
		for (var i = 0; i < Math.min(3, lines.length); i++) text(lines[i], b.x + 30 * ks + cap.jx, b.y + 36 * ks + i * 30 * ks + cap.jy, 22 * ks, C.ink, 'left', 'normal', cap.a);
		text('× ' + S('skip'), b.x + b.w - 20 * ks, b.y + 16 * ks, 15 * ks, C.dim, 'right', 'normal');
	};
}

// ---------------------------------------------------------------- 跳杀 / 结算
function Jumpscare(toyId, n) {
	var self = this;
	var toy = G.toys[toyId] || {};
	var JS = toy.jumpscare || {};
	var dur = Math.max(setDuration(JS, 1.0), Number(JS.duration) || 1.2);
	this.enter = function () {
		setMusic(null);         // 跳杀那一声要干净
		if (JS.sound && AUD[JS.sound]) playFile(JS.sound, 1, false);
		else sfx('jumpscare', 1);
		shake = 1;
	};
	this.update = function () { shake = clamp(1 - self.t / dur, 0, 1); if (self.t >= dur) { shake = 0; go(new GameOver(n)); } };
	this.draw = function () {
		ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, H);
		var im = frameImg(JS, self.t);
		var fit = JS.fit || 'cover';
		if (im && (fit === 'center' || fit === 'custom')) {
			// center = 原大、放正中；custom = 作者自己摆的（x/y 是图中心，s 乘在原尺寸上）
			var jl = fit === 'custom' ? lay(JS, W / 2, H / 2) : { x: W / 2, y: H / 2, s: 1 };
			var jw = im.width * jl.s, jh = im.height * jl.s;
			ctx.drawImage(im, jl.x - jw / 2, jl.y - jh / 2, jw, jh);
		}
		else if (im) drawCover(im, 0, 0, W, H);
		else {
			var ic = img(toy.icon);
			if (ic) drawFit(ic, W * 0.2, H * 0.1, W * 0.6, H * 0.8);
			else text((toy.name || '!!!'), W / 2, H / 2, 96, C.bad, 'center');
		}
		if (Math.random() < 0.3) glitchSlices(0.8);
	};
}
function GameOver(n) {
	var self = this;
	var SC = (G.screens && G.screens.game_over) || {};
	this.enter = function () { setMusic(bgm('game_over')); };
	this.draw = function () {
		ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, H);
		var im = frameImg(SC, self.t);
		if (im) drawFit(im, 0, 0, W, H);
		text(SC.text || S('gameover'), W / 2, im ? H - 70 : H / 2, im ? 34 : 64, C.ink, 'center');
		drawNoise(0.05);
		if (self.t > 1.2) text(S('clickcont'), W / 2, H - 30, 18, C.dim, 'center', 'normal', 0.6 + 0.4 * Math.sin(self.t * 4));
	};
	this.click = function () { if (self.t > 1.2) go(new Menu()); };
	this.key = function (e) { if (e.key === 'Enter' || e.key === ' ' || e.key === 'Escape') self.click(); };
}
function SixAM(n) {
	var self = this;
	var SC = (G.screens && G.screens.six_am) || {};
	var sec = Math.max(1, Number(SC.seconds) || 4);
	var next = null;
	this.enter = function () {
		setMusic(bgm('six_am'));
		sfx('six_am', 0.9);
		if (n > 0) {
			save.cleared = Math.max(save.cleared || 0, n);
			if (n >= NIGHTS) { save.night = 1; next = 'ending'; }
			else { save.night = n + 1; next = 'next'; }
		} else next = 'menu';
		writeSave(save);
	};
	this.update = function () { if (self.t >= sec) self.leave(); };
	this.leave = function () {
		if (next === 'ending') go(new Ending());
		else if (next === 'next') startNight(n + 1);
		else go(new Menu());
	};
	this.draw = function () {
		ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, H);
		var im = frameImg(SC, self.t);
		if (im) drawFit(im, 0, 0, W, H);
		var a = clamp(self.t / 0.6, 0, 1);
		text(SC.text || S('sixam'), W / 2, im ? H - 80 : H / 2, im ? 40 : 96, C.ink, 'center', 'bold', a);
	};
	this.click = function () { if (self.t > 0.8) self.leave(); };
}
function Ending() {
	var self = this;
	var SC = (G.screens && G.screens.ending) || {};
	this.enter = function () { setMusic(bgm('ending')); };
	this.draw = function () {
		ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, H);
		var im = frameImg(SC, self.t);
		if (im) drawFit(im, 0, 0, W, H);
		var lines = wrapText(SC.text || S('ending'), 30, W - 200);
		for (var i = 0; i < lines.length; i++) text(lines[i], W / 2, (im ? H - 100 : H / 2 - lines.length * 20) + i * 40, im ? 26 : 30, C.ink, 'center');
		if (self.t > 1.5) text(S('clickcont'), W / 2, H - 30, 18, C.dim, 'center', 'normal', 0.6 + 0.4 * Math.sin(self.t * 4));
	};
	this.click = function () { if (self.t > 1.5) go(new Menu()); };
	this.key = function (e) { if (e.key === 'Enter' || e.key === 'Escape') self.click(); };
}

// ---------------------------------------------------------------- 自定义夜
function CustomNight() {
	var self = this;
	var CN = G.custom_night || {};
	var locked = CN.unlock === 'after_5' && (save.cleared || 0) < NIGHTS;
	var list = toyIds.filter(function (id) { return G.toys[id].custom !== false; });
	var levels = {};
	list.forEach(function (id) { var v = save.custom && save.custom[id]; levels[id] = clamp(Math.round(Number(v) || 0), 0, 20); });
	var cards = [];
	var btns = {};
	function layout() {
		cards = [];
		var cols = Math.min(5, Math.max(1, list.length)), cw = 200, ch = 250, gap = 20;
		var rows = Math.ceil(list.length / cols);
		var totalW = cols * cw + (cols - 1) * gap;
		var x0 = (W - totalW) / 2, y0 = 120;
		for (var i = 0; i < list.length; i++) {
			var cx = x0 + (i % cols) * (cw + gap), cy = y0 + Math.floor(i / cols) * (ch + gap);
			cards.push({ id: list[i], x: cx, y: cy, w: cw, h: ch, minus: { x: cx + 20, y: cy + ch - 56, w: 50, h: 40 }, plus: { x: cx + cw - 70, y: cy + ch - 56, w: 50, h: 40 } });
		}
		var by = Math.min(H - 70, y0 + rows * (ch + gap) + 10);
		btns = { back: { x: 60, y: by, w: 160, h: 48 }, all: { x: W / 2 - 80, y: by, w: 160, h: 48 }, start: { x: W - 220, y: by, w: 160, h: 48 } };
	}
	// 选关页没设音乐就**接着放主菜单那首**（setMusic 同一首不会从头来）
	this.enter = function () { layout(); setMusic(bgm('custom_menu') || menuMusic()); };
	this.draw = function () {
		ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, H);
		var bg = frameImg(CN.bg, self.t); if (bg) { ctx.save(); ctx.globalAlpha = 0.5; drawCover(bg, 0, 0, W, H); ctx.restore(); }
		text(S('custom'), W / 2, 60, 44, C.ink, 'center');
		if (locked) {
			text(S('custom_locked'), W / 2, H / 2, 30, C.dim, 'center');
			drawBtn(btns.back, S('back'));
			return;
		}
		if (!list.length) text(S('empty'), W / 2, H / 2, 30, C.dim, 'center');
		cards.forEach(function (c) {
			var toy = G.toys[c.id];
			roundRect(c.x, c.y, c.w, c.h, 8, 'rgba(255,255,255,0.06)', 'rgba(255,255,255,0.25)', 1.5);
			var ic = img(toy.icon) || firstToyImage(toy);
			if (ic) drawFit(ic, c.x + 20, c.y + 14, c.w - 40, 120);
			else roundRect(c.x + 40, c.y + 20, c.w - 80, 110, 6, '#222');
			text(toy.name || c.id, c.x + c.w / 2, c.y + 154, 20, C.ink, 'center');
			text(String(levels[c.id]), c.x + c.w / 2, c.y + c.h - 36, 34, levels[c.id] >= 20 ? C.bad : C.key, 'center');
			drawBtn(c.minus, '−'); drawBtn(c.plus, '+');
		});
		drawBtn(btns.back, S('back')); drawBtn(btns.all, S('all20')); drawBtn(btns.start, S('start'), true);
	};
	function drawBtn(r, label, key) {
		var hot = inRect(mouse, r);
		roundRect(r.x, r.y, r.w, r.h, 6, hot ? 'rgba(255,255,255,0.2)' : 'rgba(255,255,255,0.08)', key ? C.key : 'rgba(255,255,255,0.35)', 1.5);
		text(label, r.x + r.w / 2, r.y + r.h / 2, 22, key ? C.key : C.ink, 'center');
	}
	this.click = function (p) {
		if (busy()) return;
		unlockAudio();
		if (inRect(p, btns.back)) { sfx('click', 0.5); go(new Menu()); return; }
		if (locked) return;
		if (inRect(p, btns.all)) { list.forEach(function (id) { levels[id] = 20; }); sfx('click', 0.5); return; }
		if (inRect(p, btns.start)) {
			save.custom = levels; writeSave(save);
			transition('fade', function () { go(new Intro(0, levels)); });
			return;
		}
		for (var i = 0; i < cards.length; i++) {
			var c = cards[i];
			if (inRect(p, c.minus)) { levels[c.id] = Math.max(0, levels[c.id] - 1); sfx('click', 0.4); }
			else if (inRect(p, c.plus)) { levels[c.id] = Math.min(20, levels[c.id] + 1); sfx('click', 0.4); }
		}
	};
	var hoverKey = null;
	this.move = function (p) {
		var hk = null;
		if (inRect(p, btns.back)) hk = 'back';
		else if (!locked && inRect(p, btns.all)) hk = 'all';
		else if (!locked && inRect(p, btns.start)) hk = 'start';
		else if (!locked) for (var i = 0; i < cards.length; i++) {
			if (inRect(p, cards[i].minus)) hk = cards[i].id + '-';
			else if (inRect(p, cards[i].plus)) hk = cards[i].id + '+';
		}
		if (hk && hk !== hoverKey) hoverSfx();
		hoverKey = hk;
	};
	this.key = function (e) { if (e.key === 'Escape') go(new Menu()); };
}
function firstToyImage(toy) {
	var nodes = toy.nodes || {};
	var ks = Object.keys(nodes);
	for (var i = 0; i < ks.length; i++) { var fr = frames(nodes[ks[i]]); if (fr.length) return img(fr[0]); }
	return null;
}

// ---------------------------------------------------------------- 幕后
function Extras() {
	var self = this;
	var E = G.extras || {};
	var imgs = (E.images || []).slice(), texts = (E.texts || []).slice();
	var n = Math.max(imgs.length, texts.length);
	var idx = 0;
	var prev = { x: 30, y: H / 2 - 40, w: 60, h: 80 }, next = { x: W - 90, y: H / 2 - 40, w: 60, h: 80 }, back = { x: W / 2 - 80, y: H - 64, w: 160, h: 44 };
	this.enter = function () { setMusic(bgm('extras') || menuMusic()); };
	var hoverKey = null;
	this.move = function (p) {
		var hk = inRect(p, back) ? 'back' : (n > 1 && inRect(p, prev)) ? 'prev' : (n > 1 && inRect(p, next)) ? 'next' : null;
		if (hk && hk !== hoverKey) hoverSfx();
		hoverKey = hk;
	};
	this.draw = function () {
		ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, H);
		text(E.title || S('extras'), W / 2, 44, 34, C.ink, 'center');
		if (!n) text(S('empty'), W / 2, H / 2, 28, C.dim, 'center');
		else {
			var im = img(imgs[idx]);
			var textY = H - 150;
			if (im) drawFit(im, 120, 80, W - 240, H - 260);
			var t = texts[idx] || '';
			var lines = wrapText(t, 22, W - 280);
			for (var i = 0; i < Math.min(3, lines.length); i++) text(lines[i], W / 2, (im ? textY : H / 2 - 30) + i * 30, 22, C.ink, 'center', 'normal');
			text((idx + 1) + ' / ' + n, W / 2, H - 100, 16, C.dim, 'center', 'normal');
			if (n > 1) { btn(prev, '‹'); btn(next, '›'); }
		}
		btn(back, S('back'));
	};
	function btn(r, label) {
		var hot = inRect(mouse, r);
		roundRect(r.x, r.y, r.w, r.h, 6, hot ? 'rgba(255,255,255,0.2)' : 'rgba(255,255,255,0.08)', 'rgba(255,255,255,0.35)', 1.5);
		text(label, r.x + r.w / 2, r.y + r.h / 2, 24, C.ink, 'center');
	}
	this.click = function (p) {
		if (inRect(p, back)) { sfx('click', 0.5); go(new Menu()); return; }
		if (n > 1 && inRect(p, prev)) { idx = (idx - 1 + n) % n; sfx('click', 0.4); }
		if (n > 1 && inRect(p, next)) { idx = (idx + 1) % n; sfx('click', 0.4); }
	};
	this.key = function (e) {
		if (e.key === 'Escape') go(new Menu());
		if (e.key === 'ArrowLeft' && n > 1) idx = (idx - 1 + n) % n;
		if (e.key === 'ArrowRight' && n > 1) idx = (idx + 1) % n;
	};
}

// ---------------------------------------------------------------- 退出
function Quit() {
	var self = this;
	this.enter = function () { stopAllLoops(); setTimeout(function () { try { window.close(); } catch (e) {} }, 900); };
	this.draw = function () {
		ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, H);
		text(S('quit'), W / 2, H / 2, 26, C.dim, 'center', 'normal', clamp(self.t / 0.8, 0, 1));
		text(S('clickcont'), W / 2, H / 2 + 50, 18, '#444', 'center', 'normal', clamp((self.t - 1.5) / 0.8, 0, 1));
	};
	this.click = function () { if (self.t > 1.5) go(new Menu()); };
}

// ============================================================================
//  主循环 + 输入
// ============================================================================
var keys = {};
var last = performance.now();
function frame(now) {
	var dt = Math.min(0.1, (now - last) / 1000);
	last = now;
	step(dt);
	requestAnimationFrame(frame);
}
/** 推进一帧：先更新再画。跟 rAF 拆开是为了让验收脚本能手动推时间
 *  （浏览器把隐藏标签页的 rAF 停掉，靠等是等不到的）。 */
function step(dt) {
	noiseT += dt;
	if (scene) {
		scene.t += dt;
		if (scene.update && !(fx && fx.name === 'fade' && fx.t < fx.dur * 0.5 && false)) scene.update(dt);
	}
	if (fx) {
		fx.t += dt;
		if (!fx.done && fx.t >= fx.dur * fx.at) { fx.done = true; var then = fx.then; fx.then = null; if (then) then(); }
		if (fx.t >= fx.dur) fx = null;
	}
	ctx.save();
	var sh = shake > 0 ? shake : (fx && fx.name === 'shake' ? (1 - fx.t / fx.dur) : 0);
	if (sh > 0) ctx.translate((Math.random() - 0.5) * 24 * sh, (Math.random() - 0.5) * 24 * sh);
	if (fx && fx.name === 'zoom') { var k = fx.t / fx.dur; var z = 1 + 0.18 * (k < 0.4 ? k / 0.4 : (1 - (k - 0.4) / 0.6)); ctx.translate(W / 2, H / 2); ctx.scale(z, z); ctx.translate(-W / 2, -H / 2); }
	ctx.fillStyle = '#000'; ctx.fillRect(-100, -100, W + 200, H + 200);
	if (scene && scene.draw) scene.draw();
	ctx.restore();
	if (fx) FX.clickOverlay(fx.name, fx.t, fx.dur);
}
canvas.addEventListener('mousemove', function (e) { var p = toStage(e); mouse.x = p.x; mouse.y = p.y; mouse.inside = true; mouse.touch = false; if (scene && scene.move) scene.move(p); });
canvas.addEventListener('mouseleave', function () { mouse.inside = false; });
// **任何一下按下都先解锁声音**：主菜单那首音乐进场时多半被浏览器拒放（还没点过），
// 原来只有点中按钮才解锁 —— 点空白处音乐照样不出来
canvas.addEventListener('mousedown', function (e) { if (e.button !== 0) return; unlockAudio(); var p = toStage(e); mouse.x = p.x; mouse.y = p.y; if (scene && scene.click) scene.click(p); });
canvas.addEventListener('touchstart', function (e) { if (!e.touches.length) return; var p = toStage(e.touches[0]); mouse.x = p.x; mouse.y = p.y; mouse.inside = true; mouse.touch = true; unlockAudio(); if (scene && scene.move) scene.move(p); if (scene && scene.click) scene.click(p); e.preventDefault(); }, { passive: false });
canvas.addEventListener('contextmenu', function (e) { e.preventDefault(); });
window.addEventListener('keydown', function (e) { keys[e.key] = true; unlockAudio(); if (scene && scene.key) scene.key(e); });
window.addEventListener('keyup', function (e) { keys[e.key] = false; });

go(new Loading());
loadAssets(function () { go(new Logo()); });
requestAnimationFrame(frame);

// 调试 / 自动化测试用的口子（编辑器验收脚本会用）
window.FNAF = {
	G: G, go: go, scene: function () { return scene; }, save: function () { return save; },
	Menu: Menu, Night: Night, Intro: Intro, CustomNight: CustomNight, Extras: Extras, Logo: Logo,
	Jumpscare: Jumpscare, GameOver: GameOver, SixAM: SixAM,
	startNight: startNight, nightLevels: nightLevels, mapLayout: mapLayout, drawMapPlan: drawMapPlan, roomIds: roomIds, toyIds: toyIds,
	images: IMG,
	/** 手动推进 sec 秒（每步 1/60 s）。验收脚本用；正常游玩不需要。 */
	advance: function (sec, stepDt) {
		stepDt = stepDt || 1 / 60;
		var n = Math.max(1, Math.ceil(sec / stepDt));
		for (var i = 0; i < n; i++) step(stepDt);
		last = performance.now();
	},
	click: function (x, y) { mouse.x = x; mouse.y = y; mouse.inside = true; if (scene && scene.move) scene.move({ x: x, y: y }); if (scene && scene.click) scene.click({ x: x, y: y }); },
	/** 只把鼠标挪过去、不点。验收悬停触发用；x/y 都不给 = 鼠标离开画布 */
	move: function (x, y) {
		if (x === undefined) { mouse.inside = false; return; }
		mouse.x = x; mouse.y = y; mouse.inside = true;
		if (scene && scene.move) scene.move({ x: x, y: y });
	},
	key: function (k) { if (scene && scene.key) scene.key({ key: k, preventDefault: function () {} }); },
	loaded: function () { return loadProgress >= 1; },
};
})();
