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
5. 写首次运行的 `config.json`。

可选参数：

| 参数 | 作用 |
|---|---|
| `-Vodka <path>` | 指定 vodka-win64 目录 |
| `-Force` | 重新解压/覆盖已有文件 |
| `-DownloadResources` | 顺带自动下载并解压四个字幕资源包（约 2.2 GB）|
| `-DryRun` | 只检查路径，不写文件 |

### 资源包（必需，体积大，不随仓库分发）

**发行包与上游一样不含字幕数据库。没有它们，字幕一句都不会显示**（引擎只会报 `No recognition resources available`）。

推荐让安装器一次下完：

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -DownloadResources
```

会依次下载并解压 Music（48 MB）/ Radio（35 MB）/ NPC（79 MB）/ Police（约 2 GB，可选）到 `GameSub\`。Police 只是警情面板用，缺它不影响歌词与对白。

也可以手动补：打开一次

```
vodka-win64\mods\insideFM-local-zh\FishSub启动器.exe
```

点【下载】。补齐后即可关闭，之后由 VODKA 自动拉起，不用再开启动器。

资源与识别引擎来自上游 [Veyra-LocalizationPlus](https://github.com/liusihang/Veyra-LocalizationPlus)（GPL-3.0），本项目不重新分发这些数据。

## 使用

1. 安装完成、资源补齐后，用 VODKA 正常启动游戏。
2. 字幕自动出现在屏幕上；`Ctrl+F1` 进入布局编辑（拖动 / 滚轮缩放 / Esc 结束）。
3. 退出游戏，字幕进程自动结束。

## 配置

`vodka-win64\mods\insidefm.ini`（改完重启游戏生效）：

```ini
enabled = 1                    ; 0 = 关闭本模组
subdir  = insideFM-local-zh    ; 载荷目录
```

`vodka-win64\mods\insideFM-local-zh\config.json`（与上游一致，新增一项）：

```jsonc
{
  "unload_disabled": false   // true: 关掉的通道会卸载引擎资源，降内存；重开有数秒空窗
}
```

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
  dist\
    insidefm.asi         编译好的 ASI 宿主（Rust）
    insidefm.ini         默认配置
  src\
    asi\                 ASI 宿主源码（Rust, MIT）
    patch\               应用到上游 fishsub 的内存重构补丁
  LICENSE                MIT（本项目与 fishsub 本体）
  LICENSE-GPL-3.0.txt    上游引擎/数据许可证
  THIRD-PARTY.md         第三方来源说明
```

## 许可与致谢

- 本项目（ASI 宿主、安装器、补丁）：**MIT**。
- 字幕叠加层上游：[fishsub](https://github.com/yiiyaahaa/fishsub) — MIT。
- 识别引擎与字幕数据：[Veyra-LocalizationPlus](https://github.com/liusihang/Veyra-LocalizationPlus) — GPL-3.0，本项目不重新分发。

详见 `THIRD-PARTY.md`。
