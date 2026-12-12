# 资源包

字幕识别要用的数据库。**没有它们字幕一句都不会显示**（引擎只会报
`No recognition resources available`）。

| 包 | 内容 | 来源 | 压缩 | 解压 |
|---|---|---|---|---|
| `LocalizationPlus-Database-Music-2026.12.8.zip` | 歌词 | 本仓库 `packs\` | 51 MB | 71 MB |
| `LocalizationPlus-Database-Radio-2026.12.8.zip` | 电台 | 本仓库 `packs\` | 36 MB | 61 MB |
| `LocalizationPlus-Database-NPC-2026.12.8.zip` | 路人对话 | 本仓库 `packs\` | 84 MB | 169 MB |
| `LocalizationPlus-Database-Police-2026.12.8.zip` | 警情面板（可选） | **上游 Veyra 自行下载** | 3.42 GB | 6.0 GB |

三个小包随仓库走（各自都低于 GitHub 单文件 100 MB 限制），克隆下来就有。

## Police：需要自己去上游下载

Police 一个包 3.4 GB，既超仓库单文件 100 MB 限制，也超 GitHub Release 单文件 2 GiB
上限，所以**本项目不随仓库、也不随 Release 分发它**，请自行从上游取：

> [Veyra-LocalizationPlus Releases](https://github.com/liusihang/Veyra-LocalizationPlus/releases)
> → 找 `localizationplus-db-2026.12.8` 那个发布
> → 下载 `LocalizationPlus-Database-Police-2026.12.8.zip`

> ⚠️ 注意：字幕数据库是 **Veyra-LocalizationPlus** 发的，不是 FishSub。FishSub 只是
> 叠字层 + 启动器，它本身不含任何识别引擎数据；本项目也只是把 Veyra 的库接进游戏。

上游有时只把新版本发在网盘（12.8 就是），GitHub Releases 上可能还停留在旧版本；
只要你手里是同一份 `2026.12.8`，文件名对上就能用。

拿到之后，把 zip 放进本目录（`packs\`），或者在安装时用 `-PacksDir` 指向它所在的目录：

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -PacksDir "D:\你的下载目录"
```

安装器会校验整包 SHA-256（`7e6d325e5579ee6ebb2fc5bf75ab71c960794a442598738a6ba7895b65bc28af`，
3,427,014,344 字节），对上才解压；文件名或版本不对会直接报错，不会静默装进去。

Police 也可以不装：安装器会提示跳过，警情通道自动从清单里剔掉，歌词/电台/对白照常。

## 分片（可选）

如果你的下载渠道不适合单文件 2 GiB 以上，可以自己把 zip 切成 `.part1`、`.part2`……
安装器会按顺序拼回去、再校验整包：

```bash
split -b 256M -d --numeric-suffixes=1 -a 1 pack.zip "pack.zip.part"   # 9 片以内
cat pack.zip.part* | sha256sum                                        # 应等于整包哈希
```

片数超过 9 时 `-a 1` 不够用（数字后缀只有一位），`-a 2` 又会生成 `part01…`，
而安装器只认不带前导零的 `part1…`——这种情况用脚本按整数名切，或直接把整包给它。

## 校验和

| 文件 | 字节 | SHA-256 |
|---|---|---|
| Music zip | 50,949,074 | `383f99b24c1be4315c1b39a69e5cd73c2afee4be04132114bca7837d610b2732` |
| Radio zip | 36,441,395 | `0b1bb778d84c2927bf6808e51ea54fc7be068c56bfdd8bc89a16c8ec980cfece` |
| NPC zip | 84,064,908 | `014c461b040190d6259bc4d580749918b1f3439824ed3425978504afe9326f7b` |
| Police zip | 3,427,014,344 | `7e6d325e5579ee6ebb2fc5bf75ab71c960794a442598738a6ba7895b65bc28af` |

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
`LICENSE-GPL-3.0.txt` 与 `THIRD-PARTY.md`。本项目只做打包与安装，未修改数据内容；
Police 那份不随本项目分发，请直接从上游获取。
