# 美术源文件云端归档

Blender 工程、原始渲染和完整素材库保留在 `art/blend/`、`art/render/`、`art/lib/`。这些目录中的大型内容采用带版本号的 GitHub Release 分卷归档；制作脚本、主要来源说明和校验清单继续随代码提交。

归档下载入口：<https://github.com/lrhtom/niulai/releases>。选择名称以 `Art source archive` 开头的版本，下载该版本的全部 `.zip` 分卷及 `art-source-manifest.json`。

每个分卷都是独立 ZIP，内部保留 `art/...` 相对路径。分卷由原文件大小分组，单个分卷低于 GitHub Release 单文件上限。

## 恢复

```powershell
python tools/art_archive.py restore --manifest 'C:\downloads\art-source-manifest.json' --archives 'C:\downloads'
```

恢复程序先校验分卷 SHA-256，再校验每个源文件。它拒绝目录越界、未登记文件和覆盖内容不同的已有文件。新克隆仓库里已有的相同说明文件会直接保留。

## 创建新归档

```powershell
python tools/art_archive.py create --output '.build/art-source-2026.12.09'
```

将生成的全部 ZIP 和清单上传到新的美术归档 Release；将同一份清单保存为 `docs/art-source-manifest.json`，再提交代码。源文件留在本地，归档生成过程不删除或移动它们。
