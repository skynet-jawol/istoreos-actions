# x86-25.12 架构配置

本目录供 `.github/workflows/build-istoreos-25.12.yml` 使用：

- `ARCHITECTURE=x86-25.12` → 取本目录的 `.config` 与 `feeds.conf`
- `REPO_BRANCH=istoreos-25.12` → 每次构建用 `git clone -b istoreos-25.12` 拉取 iStoreOS 该分支的最新提交，不固定 tag
  （当前最新为 25.12.6 / OpenWrt 25.12.6 / 内核 6.12.112，分支最新 commit `c9b0d807`；
  上游 OpenWrt 已发布 v25.12.7，但 iStoreOS 尚未合并，合并后下次构建会自动跟随）

## 配置来源（重要）

iStoreOS 官方目前**只在 `fw0.koolcenter.com` 发布了 24.10 的 `config.buildinfo`**，没有 25.12 的下载地址
（`iStoreOS-25.12/`、`iStoreOS/25.12/` 等路径均为 404）。因此这里的 `.config` 是：

- 以官方 24.10 x86_64 `config.buildinfo` 为基底迁移而来
- 首次构建时，workflow 里的 `make defconfig` 会自动剔除 25.12 已不存在的选项、补上新选项的默认值
- `scripts/diy-part2.sh` 之后再追加本仓库的定制包（含 5G 模组支持）

官方若发布 25.12 的 `config.buildinfo`，直接用它替换本目录的 `.config` 更干净。

## feeds

`feeds.conf` 用 `src-include defaults feeds.conf.default` 引入分支自带的默认源，
所以默认源会自动跟随 `istoreos-25.12`（packages/luci/routing/telephony/video/store/third），
另外 6 个额外源（istore-packages、nas-packages、openwrt-apps、nikki 等）是分支无关的 `main`/`master`，保持不变。
