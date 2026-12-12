# 资源包

字幕识别要用的数据库。**没有它们字幕一句都不会显示**（引擎只会报
`No recognition resources available`）。

| 包 | 内容 | 分发方式 | 压缩 | 解压 |
|---|---|---|---|---|
| `LocalizationPlus-Database-Music-2026.12.8.zip` | 歌词 | 本仓库 `packs\` | 51 MB | 71 MB |
| `LocalizationPlus-Database-Radio-2026.12.8.zip` | 电台 | 本仓库 `packs\` | 36 MB | 61 MB |
| `LocalizationPlus-Database-NPC-2026.12.8.zip` | 路人对话 | 本仓库 `packs\` | 84 MB | 169 MB |
| Police `2026.12.8-communications` | 警情面板（可选） | **Release 分卷** | 3.42 GB | 6.0 GB |

三个小包随仓库走（各自都低于 GitHub 单文件 100 MB 限制）。Police 一个包就 3.4 GB，
既超仓库限制也超 Release 单文件 2 GiB 上限，所以切成两卷挂在
**Releases → `packs-2026.12.8`** 下：

```
LocalizationPlus-Database-Police-2026.12.8.zip.part1   1,713,507,172 字节
LocalizationPlus-Database-Police-2026.12.8.zip.part2   1,713,507,172 字节
```

把两卷和三个 zip 一起放进 `packs\`（或任意目录，用 `-PacksDir` 指过去），跑安装器：

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```

安装器会：识别整包，或**自动把 `.part1/.part2` 拼接成 zip** → 校验整包 SHA-256 →
解压到 `mods\insideFM-local-zh\GameSub\` → 用 `_packs.py` 重生成
`resources.available.json`。拼出来的临时文件在 `%TEMP%` 里，用完自动删。

Police 也可以不装：安装器会提示跳过，警情通道自动从清单里剔掉，歌词/电台/对白照常。

## 手动拼接（不想用安装器时）

```powershell
# PowerShell
$p = 'packs\LocalizationPlus-Database-Police-2026.12.8.zip'
[IO.File]::WriteAllBytes($p, [IO.File]::ReadAllBytes("$p.part1") + [IO.File]::ReadAllBytes("$p.part2"))
# 或 cmd
copy /b "%p%.part1"+"%p%.part2" "%p%"
```

拼完对一下整包校验和：`7e6d325e5579ee6ebb2fc5bf75ab71c960794a442598738a6ba7895b65bc28af`。

## 校验和

| 文件 | 字节 | SHA-256 |
|---|---|---|
| Music zip | 50,949,074 | `383f99b24c1be4315c1b39a69e5cd73c2afee4be04132114bca7837d610b2732` |
| Radio zip | 36,441,395 | `0b1bb778d84c2927bf6808e51ea54fc7be068c56bfdd8bc89a16c8ec980cfece` |
| NPC zip | 84,064,908 | `014c461b040190d6259bc4d580749918b1f3439824ed3425978504afe9326f7b` |
| Police zip（完整） | 3,427,014,344 | `7e6d325e5579ee6ebb2fc5bf75ab71c960794a442598738a6ba7895b65bc28af` |
| Police `.part1` | 1,713,507,172 | `f33f250b62a1f5953139f01b66bdeca2415385f1fc27f5a5f62d847ad2e83f19` |
| Police `.part2` | 1,713,507,172 | `9e9ba2f4be30ba4ad4cef53c49a5aeba923a7d6e083beb953ab11027db9c617e` |

安装器校验收到的整包（含拼接结果），所以少下一卷、下错版本都会直接报错，不会静默装进去。

## 重新切分（换新版本时）

```bash
SZ=$(stat -c %s pack.zip); PART=$(( (SZ + 1) / 2 ))
split -b $PART -d --numeric-suffixes=1 -a 1 pack.zip "pack.zip.part"
sha256sum pack.zip.part* > SHA256SUMS.txt
```

切完记得把 `install.ps1` 里 `$Packs` 的 `Name` / `Bytes` / `Sha256` 一并更新。

## 包内结构

每个 zip 根下就是 `GameSub/`，直接铺到 payload 根目录，别多套一层：

```
GameSub/resources.json          <- 资源清单（四份 zip 内容一致）
GameSub/music|radio|npc/*.sqlite  *.npy  engine.json
GameSub/police/2026.12.8-communications/*.sqlite  *.npy  *.bin  *.json
```

2026.12.8 版的 Music / Radio / NPC 数据与 12.7 逐字节相同，只有 `resources.json` 更新；
真正换内容的是 Police（113 万条音频指纹 / 111 万条字幕）。

## 来源与许可

数据库来自上游 [Veyra-LocalizationPlus](https://github.com/liusihang/Veyra-LocalizationPlus)
的 `2026.12.8` 发布（`localizationplus-db-2026.12.8`），**GPL-3.0**，见仓库根
`LICENSE-GPL-3.0.txt` 与 `THIRD-PARTY.md`。本项目只做打包与安装，未修改数据内容。
