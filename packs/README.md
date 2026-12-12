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
既超仓库限制也超 Release 单文件 2 GiB 上限，所以切成 **7 个 512 MiB 分片**挂在
**Releases → `packs-2026.12.8`** 下：

| 分片 | 字节 | SHA-256 |
|---|---|---|
| `...zip.part1` | 536,870,912 | `4f69ca451904ea8618b7b91cbd0db8eb858630e1a3574777b1abd47c4ce07d0d` |
| `...zip.part2` | 536,870,912 | `d2acce4efd80ea1d633be0615285dc5c24effae458d66b8018584b219b2f152e` |
| `...zip.part3` | 536,870,912 | `000c242c2f09b50c28ae1008f7e10f5f20f8a2de6300191885b04f70b2e57859` |
| `...zip.part4` | 536,870,912 | `91164730298fca54289168b5084a986146e9d0025c142d4a2cfe371135003663` |
| `...zip.part5` | 536,870,912 | `7b9a3a7bbe7135a091333d575286e5c7f6ec97f838f4dcce317605ac8876a88c` |
| `...zip.part6` | 536,870,912 | `ae9866a6262de676efb7136501ef5338c423e8ffe9d3a621eef12dbbabb22e49` |
| `...zip.part7` | 205,788,872 | `51daacf1389e7b0cf3140e6a2210c80e78d7cf0532949d1f6594b52f0e2dacba` |

分 7 片是为了上传能断点续传（断了只重传那一片），下载时也可以并发拉。

把所有分片和三个 zip 一起放进 `packs\`（或任意目录，用 `-PacksDir` 指过去），跑安装器：

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```

安装器会：识别整包，或**按 `.part1/.part2/...` 顺序把所有分片拼成 zip** → 校验整包
SHA-256 → 解压到 `mods\insideFM-local-zh\GameSub\` → 用 `_packs.py` 重生成
`resources.available.json`。缺任何一片，分片合计就对不上整包字节数，安装器会直接报错。
拼出来的临时文件在 `%TEMP%` 里，用完自动删。

Police 也可以不装：安装器会提示跳过，警情通道自动从清单里剔掉，歌词/电台/对白照常。

## 手动拼接（不想用安装器时）

```powershell
# cmd：按顺序拼所有分片
copy /b packs\LocalizationPlus-Database-Police-2026.12.8.zip.part1+ ^
        packs\LocalizationPlus-Database-Police-2026.12.8.zip.part2+ ^
        packs\LocalizationPlus-Database-Police-2026.12.8.zip.part3+ ^
        packs\LocalizationPlus-Database-Police-2026.12.8.zip.part4+ ^
        packs\LocalizationPlus-Database-Police-2026.12.8.zip.part5+ ^
        packs\LocalizationPlus-Database-Police-2026.12.8.zip.part6+ ^
        packs\LocalizationPlus-Database-Police-2026.12.8.zip.part7 ^
        packs\LocalizationPlus-Database-Police-2026.12.8.zip

# 或 bash
cat packs/LocalizationPlus-Database-Police-2026.12.8.zip.part{1..7} > \
    packs/LocalizationPlus-Database-Police-2026.12.8.zip
```

拼完对一下整包校验和：`7e6d325e5579ee6ebb2fc5bf75ab71c960794a442598738a6ba7895b65bc28af`。

## 校验和

| 文件 | 字节 | SHA-256 |
|---|---|---|
| Music zip | 50,949,074 | `383f99b24c1be4315c1b39a69e5cd73c2afee4be04132114bca7837d610b2732` |
| Radio zip | 36,441,395 | `0b1bb778d84c2927bf6808e51ea54fc7be068c56bfdd8bc89a16c8ec980cfece` |
| NPC zip | 84,064,908 | `014c461b040190d6259bc4d580749918b1f3439824ed3425978504afe9326f7b` |
| Police zip（完整） | 3,427,014,344 | `7e6d325e5579ee6ebb2fc5bf75ab71c960794a442598738a6ba7895b65bc28af` |

单片的 SHA-256 见上面分片表。安装器校验的是**拼接出的整包**，所以少下一片、下错版本都会
直接报错，不会静默装进去。

## 重新切分（换新版本时）

```bash
split -b 512M -d --numeric-suffixes=1 -a 1 pack.zip "pack.zip.part"
sha256sum pack.zip.part* > SHA256SUMS.txt
# 校验：拼回来要和原包一致
cat pack.zip.part* | sha256sum
sha256sum pack.zip
```

分片大小可以在 1 MiB–2 GiB 之间随便选，安装器按 `.part1/.part2/...` 一直找到断号为止；
只要合计字节数等于整包就能拼对。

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
