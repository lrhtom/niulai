extends Object

## 制作名单的**唯一一份数据**
##
## 用户令 2026-09-12：「os里面的制作名单和结局那份名单使用同一份数据」。
##
## 两处在读它，**只管怎么摆，不管摆什么**：
##
##     code/os/credits_roll.gd    牛来 OS 浏览器里那份，从下往上**循环**滚
##     code/ending/opinion_end.gd 舆论结局片尾，滚**一遍**、「感谢游玩」停在正中
##
## ## 合并之前两份哪儿不一样（2026-09-12 以前）
##
##     署名    结局那份美术 / 建模 / 动画 / 灯光四行多一个 claude opus 5，OS 那份全是 lrhtom
##     收尾    OS 那份「感谢观看」，结局那份「感谢游玩」
##
## 两份是**分头长歪的**：职位表本来就共用（结局 preload 了 OS 那份的 `CREW`），
## 但 2026-09-11 用户令「最后鸣谢里面 美术 建模 动画 灯光后面加上claude opus 5」
## 只落在了结局那份的一张本地表上，收尾那句也是各写各的 key。
## 合并之后都按结局那份来：claude opus 5 两边都有；收尾统一成「感谢游玩」——
## 那是用户的原话（舆论结局用户令「然后播放滚动列表+感谢游玩」），
## 而 `CR_THANKS` 的英文本来就是 THANKS FOR PLAYING，只有中文写成了「感谢观看」，自己跟自己都对不上。
##
## ## 以后改名单只改这一个文件
##
## 加一个职位 = `CREW` 加一行 + ui.csv 加一个 `CR_*`；给某一行多署一个名字 = `EXTRA` 加一条。
## **两处界面都不用动**，也就不会再有"只改了一份"这回事。

## 主署名。**全部是 lrhtom 是内容，不是占位**（用户令 2026-09-07「全部是 lrhtom」）——
## 跟《牛来》两个人手工做五年是一个梗，见 NIULAI.md。别"帮忙"往里补别人的名字。
const NAME := "lrhtom"

## 职位的翻译 key，顺序 = 滚出来的顺序。照电影片尾的惯例：先导演编剧，再各工种，制作人收尾。
const CREW: Array[String] = [
	"CR_DIRECT", "CR_WRITE", "CR_DESIGN", "CR_LEVEL",
	"CR_ART", "CR_MODEL", "CR_LIGHT", "CR_ANIM",
	"CR_UI", "CR_CODE", "CR_SOUND", "CR_I18N",
	"CR_TEST", "CR_PROD",
]

## 这几行除了 `NAME` 还署谁（用户令 2026-09-11「最后鸣谢里面 美术 建模 动画 灯光后面加上claude opus 5」）。
## 名字**不翻译、不换字体档** —— 人名两门语言下都是这几个字母。
const EXTRA := {
	"CR_ART": "claude opus 5",
	"CR_MODEL": "claude opus 5",
	"CR_ANIM": "claude opus 5",
	"CR_LIGHT": "claude opus 5",
}

## 名单末尾那两句。**顺序就是上下顺序**：先「感谢游玩」，最后一句是致敬。
const THANKS := "CR_THANKS"
## 用户令 2026-09-12：「鸣谢字幕最后加一句 向全部给我们带来快乐的游戏作者 致敬」。
const TRIBUTE := "CR_TRIBUTE"

## 左右两栏各多宽（职位右对齐贴中线、名字左对齐贴中线 —— 电影片尾那个版式）。
const COL_W := 460


## 这一行署的名字。多个名字**一行一个**（`\n` 连起来），界面那边按顶对齐排。
static func names_of(role_key: String) -> String:
	if EXTRA.has(role_key):
		return NAME + "\n" + String(EXTRA[role_key])
	return NAME
