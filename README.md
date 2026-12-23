# insideFM-local-zh

**GTA VI 实时中英字幕叠加层 — VODKA 模组版**

把 [fishsub](https://github.com/yiiyaahaa/fishsub) 打包成一个 VODKA 模组：游戏启动时字幕自动出现，游戏退出时自动关闭。不需要手动开启动器、不注入游戏内存。

> 本项目与上游 fishsub 已大不相同：重写为 ASI 宿主 + 一次性安装器，并对显示层做了内存重构（见下）。

`portwatch-verify-l4lbqujcpcv2`

---

## 特性

- **随游戏自动启停**：`insidefm.asi` 由 VODKA 在游戏启动前加载，拉起字幕进程；游戏退出（含崩溃）时用 Windows Job Object 自动结束整个进程树，不留后台残留。
- **只运行一次安装器**：下载上游程序包 + 内置 Python runtime、打上本项目补丁、部署到 `mods\`，之后跟随 VODKA 启动。要改设置再跑一次或直接编辑 ini/json。
- **低内存**（本项目的显示层重构）：
  - 叠字层不再保留整屏画布副本，直接映射 DIB 内存、按脏矩形绘制（1080p 省约 8 MB，4K 约 32 MB，三屏最多约 127 MB）。
  - 修复 GDI 字体句柄泄漏（长会话不再攒到句柄上限导致整屏画不出）。
  - 日志真正轮转；事件队列加界；Tk 字体/菜单对象复用。
  - 可选 `unload_disabled`：关掉的通道让识别引擎卸载对应资源库（警情库约 5 GB），显著降内存。

## 安装

### 前置

- [VODKA](https://github.com/) 已安装并能运行 GTA VI（Xbox 1.0.2.1）。
- Windows 10/11，PowerShell 5.1+。
- 想自己重建 ASI 的话：Rust 工具链（`rustup`，GNU 或 MSVC 均可）。

### 一次性安装

```powershell
git clone https://github.com/JoJohanse/insideFM-local-zh.git
cd insideFM-local-zh
powershell -ExecutionPolicy Bypass -File install.ps1
```

安装器会：

1. 找到 `vodka-win64`（自动探测，或用 `-Vodka "路径"` 指定）；
2. 下载上游 FishSub v1.7.9.5 发行包（校验 SHA-256），解压到 `mods\insideFM-local-zh\`；
3. 打上本项目的内存重构补丁；
4. 把 `insidefm.asi` + `insidefm.ini` 放进 `mods\`；
5. 写首次运行的 `config.json`；
6. 从 `packs\` 校验并解压字幕资源包（三个随仓库，Police 需自备），重生成 `resources.available.json`。

前置：三个小包随仓库自带；Police 需要自己去上游下载（见下）。文件名与校验和见
[`packs/README.md`](packs/README.md)。

可选参数：

| 参数 | 作用 |
|---|---|
| `-Vodka <path>` | 指定 vodka-win64 目录 |
| `-PacksDir <path>` | 资源包 zip 所在目录（默认 `packs\`）|
| `-SkipPackHash` | 跳过 zip 的 SHA-256 校验（不推荐）|
| `-Force` | 重新解压/覆盖已有文件 |
| `-DryRun` | 只检查路径，不写文件 |

### 资源包（三个随仓库，Police 去上游下载）

**没有字幕数据库，字幕一句都不会显示**（引擎只会报 `No recognition resources available`）。

| 包 | 来源 | 压缩 | 解压 | 必需 |
|---|---|---|---|---|
| Music（歌词）| 仓库 `packs\` | 51 MB | 71 MB | 是 |
| Radio（电台）| 仓库 `packs\` | 36 MB | 61 MB | 是 |
| NPC（路人对话）| 仓库 `packs\` | 84 MB | 169 MB | 是 |
| Police（警情，`2026.12.8-communications`）| **上游 Veyra 自行下载** | 3.42 GB | 6.0 GB | 否 |

Police 单包 3.4 GB，超仓库单文件 100 MB 限制（也超 Release 单文件 2 GiB 上限），所以本项目
不分发它，请从
[Veyra-LocalizationPlus Releases](https://github.com/liusihang/Veyra-LocalizationPlus/releases)
取 `localizationplus-db-2026.12.8` 里的 `LocalizationPlus-Database-Police-2026.12.8.zip`，
放进 `packs\` 或用 `-PacksDir` 指过去。安装器按整包 SHA-256 校验后才解压。

> 字幕数据库是 **Veyra-LocalizationPlus** 发的，不是 FishSub —— FishSub 只是叠字层与启动器，
> 本身不含识别数据。上游新版本有时只发在网盘，GitHub 上可能还停着旧版本。

Police 只服务警情面板，缺它不影响歌词与对白；没装时 `_packs.py` 会自动把它从
`resources.available.json` 里剔掉。

识别引擎与数据来自上游 [Veyra-LocalizationPlus](https://github.com/liusihang/Veyra-LocalizationPlus)
的 `2026.12.8` 发布（GPL-3.0）。本项目只打包分发，不改数据内容。

## 使用

1. 安装完成、资源补齐后，用 VODKA 正常启动游戏。
2. 字幕自动出现在屏幕上。
3. 游戏里按 **F11** 呼出/收起控制面板（键位可改，见下）：每条字幕的开关、缩放、位置微调（◀ ▶ ▲ ▼ 每次 10 px）、归位，以及基础字号 / 停留 / 延迟，改完即时生效。
4. `Ctrl+F1` 进入全屏拖拽布局（拖动 / 滚轮缩放 / Esc 结束），面板里也有按钮直达。
5. 退出游戏，字幕进程自动结束。

## 配置

`vodka-win64\mods\insidefm.ini`（改完重启游戏生效）：

```ini
enabled = 1                    ; 0 = 关闭本模组
subdir  = insideFM-local-zh    ; 载荷目录
```

`vodka-win64\mods\insideFM-local-zh\config.json`（与上游一致，新增两项）：

```jsonc
{
  "unload_disabled": false,  // true: 关掉的通道会卸载引擎资源，降内存；重开有数秒空窗
  "panel_hotkey": "F11"      // 控制面板热键：F1–F12 / 字母数字，可带 Ctrl、Alt、Shift，如 "Ctrl+F11"
}
```

`panel_hotkey` 解析不了时退回 `F11` 并在 `fishsub.log` 里记一条 `panel hotkey invalid`；
热键被别的程序占用会记 `panel hotkey … FAILED`。热键在进程启动时注册，改完要重启游戏；
面板里的选项（字号 / 缩放 / 位置等）都是即时生效、自动落盘的。

## 卸载

删除 `vodka-win64\mods\` 下的 `insidefm.asi`、`insidefm.ini`、`insideFM-local-zh\` 三项即可。

## 构建（可选）

重建 ASI：

```powershell
cd src\asi
cargo build --release
# 产物 target\release\insidefm_asi.dll -> 改名为 insidefm.asi 放进 mods\
```

## 项目结构

```
insideFM-local-zh\
  install.ps1            一次性安装器
  packs\                 字幕资源包 zip（2026.12.8 数据库；Police 走 Release 分卷）
  dist\
    insidefm.asi         编译好的 ASI 宿主（Rust）
    insidefm.ini         默认配置
  src\
    asi\                 ASI 宿主源码（Rust, MITNC-1.0）
    patch\               应用到上游 fishsub 的内存重构补丁
  LICENSE                MITNC-1.0（本项目）；fishsub 本体仍为 MIT
  LICENSE-GPL-3.0.txt    上游引擎/数据许可证
  THIRD-PARTY.md         第三方来源说明
```

## 许可与致谢

- 本项目（ASI 宿主、安装器、补丁）：**MITNC-1.0**（见 `LICENSE`）。
- 字幕叠加层上游：[fishsub](https://github.com/yiiyaahaa/fishsub) — MIT。
- 识别引擎与字幕数据：[Veyra-LocalizationPlus](https://github.com/liusihang/Veyra-LocalizationPlus) — GPL-3.0，本项目不重新分发。

详见 `THIRD-PARTY.md`。
