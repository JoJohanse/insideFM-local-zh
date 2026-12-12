# 第三方组件与来源说明

FishSub 自己没有识别能力。语音识别、字幕检索、警情解析全部来自上游项目，
这里把每一块的来路、许可证、源码位置写清楚。

## 识别引擎（app/gamesub、libs）

| 项 | 内容 |
|---|---|
| 项目 | Veyra-LocalizationPlus |
| 仓库 | https://github.com/liusihang/Veyra-LocalizationPlus |
| 作者 | liusihang |
| 许可证 | **GNU General Public License v3.0**（全文见 `LICENSE-GPL-3.0.txt`） |
| 本包内版本 | **2.2.5.2**（NVIDIA 构建） |
| 版本来源 | 上游以网盘形式发布的 `Veyra-LocalizationPlus-2.2.5.2-NVIDIA.zip` |

**关于源码**：截至本包打包时，上游 GitHub 仓库可查的最新 tag 为
`v2.2.3-RadioSub.2`，release 资产为 `2.2.2-v2` / `2.2.3-RadioSub` 系列；
本文所列的 2.2.5.2 尚未在 GitHub 上打 tag，因此**没有公开可引用的同版本源码**。

按 GPL-3.0 的要求，分发二进制时应能提供对应源码。需要 2.2.5.2 源码的话，
请向上游作者索取；也可以直接使用 GitHub 上带 tag 的 2.2.3 系列自行替换
`app/gamesub` 与 `libs`（FishSub 的进程协议在 2.2.x 各版本间保持兼容）。

想完全避开这一条，把上游 zip 丢进 `GameSub` 点【一键解压】替换成你自己的引擎。

## 字幕数据库（GameSub/*.json 之外的 sqlite 文件）

| 项 | 内容 |
|---|---|
| 项目 | LocalizationPlus-Database |
| 仓库 | https://github.com/liusihang/Veyra-LocalizationPlus/releases |
| 许可证 | 随上游项目，GPL-3.0 |
| 本包内 | **随项目分发**。`localizationplus-db-2026.12.8` 的 Music / Radio / NPC 三个 zip 在仓库 `packs\`；Police 因体积切成两卷挂 Release（`<name>.zip.part1/.part2`）。均原样打包，未修改任何数据。GPL-3.0 意义上，数据本身即其对应源码；许可证全文见 `LICENSE-GPL-3.0.txt`。 |
| 装到哪里 | 安装器校验 SHA-256 后解压到 `mods\insideFM-local-zh\GameSub\`；运行时不再联网取库。 |

## 运行时（runtime/）

Python 3.12 官方 Windows 发行版（python.org），PSF License。
二进制与许可证文本随发行版原样分发，未作修改。

## 引擎依赖的第三方组件（app/licenses/）

`app/licenses/` 下是引擎所依赖各组件的许可证原文，包括但不限于：

- NVIDIA DLSS / RTX SDK、NVIDIA VFG
- AMD FidelityFX
- FFmpeg（LGPL/GPL 部分）、libass、FreeType、FriBidi
- OpenCV、MediaPipe（Apache-2.0）
- Intel XeSS
- libdshowcapture（LGPL）

**这些文件不要删**，删了就不符合各自的再分发条款了。

特别说明：`app/licenses/ANR-NOT-DISTRIBUTED.txt` 声明 ANR 运行时、模型、
配置与程序包**均未包含在本发行包中**，上游 beta 禁止第三方再分发这些内容。
FishSub 的包内确实不含任何 ANR 权重或模型文件。

---

# 汇总

| 部分 | 许可证 | 能否再分发 |
|---|---|---|
| FishSub 本体（启动器、叠字层、打包脚本） | MIT | 可以，保留声明即可 |
| 识别引擎 `app/gamesub`、`libs` | GPL-3.0 | 可以，但须保留声明并提供对应源码 |
| 引擎依赖（`app/licenses/` 所列） | 各自开源许可 | 随包保留许可证文本 |
| 字幕数据库 `packs\*.zip` | GPL-3.0（随上游） | 可以，原样分发并保留 `LICENSE-GPL-3.0.txt` 与来源说明 |
| Python 运行时 `runtime/` | PSF | 可以，保留许可证 |
