# 中文 | [English](https://github.com/Siriling/istoreos-actions/blob/main/EngLish.md)

# iStoreOS 定制固件

[![iStore使用文档](https://img.shields.io/badge/使用文档-iStore%20OS-brightgreen?style=flat-square)](https://doc.linkease.com/zh/guide/istoreos) [![最新固件下载](https://img.shields.io/github/v/release/Siriling/istoreos-actions?style=flat-square&label=最新固件下载)](../../releases)

![支持设备](https://img.shields.io/badge/支持设备:-blueviolet.svg?style=flat-square) ![X86-64](https://img.shields.io/badge/X86--64-blue.svg?style=flat-square) ![iStoreOS 25.12](https://img.shields.io/badge/iStoreOS-25.12-blue.svg?style=flat-square) ![5G 模组](https://img.shields.io/badge/5G%20模组-Quectel%20%2F%20Fibocom%20%2F%20Meig-blue.svg?style=flat-square)

# 目录

[一、简介](#一简介)

[二、源代码地址 ](#二源代码地址)

[三、固件](#三固件)

[四、资源](#四资源)

[五、展示](#五展示)

[六、鸣谢](#六鸣谢)

# 一、简介

该项目从[draco-china/istoreos-actions](https://github.com/draco-china/istoreos-actions)进行定制，添加5G模块官方支持和一些常用插件

> **本仓库已裁剪为只编译 `x86-64`（iStoreOS 25.12）**：`rk33xx` / `rk35xx` 等 ARM 架构的编译目标、对应 `.config`、相关 workflow 与 rockchip 设备资料均已移除。
> 配置（`x86-25.12/.config`、`feeds.conf`）随仓库版本管理：iStoreOS 25.12 尚未在 `fw0.koolcenter.com` 发布 `config.buildinfo`，因此原来的 `Sync Files` 自动同步任务已删除，避免每天 404 失败；官方发布后可按旧写法加回。
> 5G 模组支持来自 [Siriling/5G-Modem-Support](https://github.com/Siriling/5G-Modem-Support)，已**全量收录**（Quectel / Fibocom / Meig 的驱动、拨号工具、LuCI 面板、短信与 AT 工具），默认只在 `.config` 里启用 Quectel QMI 主流方案，其余包在源码里待选。

# 二、源代码地址

- iStoreOS：https://github.com/istoreos/istoreos

# 三、固件

## 功能特性

- 基础系统跟随最新版本：workflow 每次构建都 `git clone -b istoreos-25.12` 拉取 iStoreOS 最新提交，不固定旧 tag
  （当前最新基于 OpenWrt 25.12.6 / 内核 6.12.112，分支最新 commit `c9b0d807`；上游 OpenWrt v25.12.7 尚待 iStoreOS 合并）
- 移除 ddnsto
- 移除 bootstrap 主题
- 移除 OAF（`luci-app-oaf` / `appfilter` / `kmod-oaf`）、Socat（`luci-app-socat`）
- 保留 Docker 引擎（`docker` / `dockerd` / `containerd` / `docker-compose`），并恢复 Dockerman 面板（`luci-app-dockerman` + 中文包）
- 默认代理插件选用 mihomo（Nikki：`mihomo-meta` + `nikki` + `luci-app-nikki` + 中文语言包），不启用 OpenClash
- 性能优化：默认开启软件 flow offload，启动时将 CPU governor 设为 `performance`
- 网络栈优化：`kmod-tcp-bbr` + `fq_codel`（`/etc/sysctl.d/99-network-tuning.conf`），并开启 `tcp_mtu_probing=1`
- 无线默认优化：MT7925 5GHz 默认信道 149 / HE80 / 国家 CN / `ieee80211d=1`，AP 默认 `dtim_period=2`、`disassoc_low_ack=1`、`multicast_to_unicast_all=1`（不保存个人 SSID/密码）
- MT7925 Tx-Power 显示修复：默认构建打入 `patches/mt76-txpower-reporting.patch`，只修正 `iw`/`iwinfo` 的 3 dBm 上报值，不改变实际发射功率
- 5G 模组：全量收录 Quectel / Fibocom / Meig 驱动 + 拨号工具 + LuCI 面板 + 短信/AT 工具
- 默认启用的 5G 组件（移远 Quectel 方案，美格默认关闭）
  - `luci-app-modem`（拨号 + AT + 信息面板）
  - `kmod-qmi_wwan_q` + `quectel-cm`（移远厂商 QMI 驱动 + 拨号）
  - `cdc_mbim` + `umbim`（MBIM 拨号，用 OpenWrt 自带的 `mbim` 协议）
  - `sms-tool` + `luci-app-sms-tool`（短信收发）
  - `ndisc6`（模组 IPv6）
  - `qmi-utils`（qmicli）+ `mbim-utils`（mbimcli）：没有 AT 口的模组靠它们查 SIM / 注册 / 信号
- 默认启用的常用插件
  - Eqos、Poweroff、FileAssistant、Dockerman、Nikki（mihomo 透明代理）
- 已收录但默认关闭（改 `scripts/diy-part2.sh` 里的配置块即可打开）
  - ADGuardHome、OpenClash、解锁网易云音乐、UU 游戏加速器、Guest WiFi
  - 美格 `kmod-qmi_wwan_m`、Fibocom / Meig 驱动与拨号器、PCIe/MHI 面板、HyperModem、luci-app-cpe、sendat



## 无线网卡（MT7925）

镜像已内置 MT7925 全套支持，并预置无线优化配置：

- 驱动：`kmod-mt7925e`（PCIe）/ `kmod-mt7925u`（USB）+ `kmod-mt7925-common` + `kmod-mt7925-firmware`
- 用户态：`hostapd-openssl`（AP）、`wpa-supplicant-openssl`（STA）、`wifi-scripts`、`iw`、`iwinfo`
- 已开启 802.11be（WiFi 7）编译开关
- 无线默认优化（`scripts/diy-part2.sh` 注入 `mac80211.uc`，不包含个人 SSID/密码）：
  - `wifi-device`：5GHz 默认信道 149、`HE80`（Wi-Fi 6）、`country='CN'`、`ieee80211d='1'`
  - `wifi-iface`：默认 `dtim_period='2'`、`disassoc_low_ack='1'`、`multicast_to_unicast_all='1'`
- 进一步调优建议：
  - `multicast_to_unicast_all='1'` 已开启，将 Wi-Fi 组播转单播，改善组播/唤醒类流量的空口效率
  - 信道 149 / HE80 为默认；如现场 5GHz 干扰大，可在 LuCI 换成 36/44/157 等较空信道（保持 HE80）
  - 客户端全部支持 Wi-Fi 7 时，可自行测试把 `htmode` 改为 `EHT80`；默认仍用兼容性最好的 `HE80`
- **公开仓库不保存个人 WiFi 信息**：镜像默认不带 SSID/密码。刷机后进 LuCI「网络 → 无线」设置，
  或 SSH 执行（把示例改成自己的值）：

  ```sh
  uci set wireless.default_radio0.ssid='你的SSID'
  uci set wireless.default_radio0.encryption='sae-mixed'
  uci set wireless.default_radio0.key='你的密码'
  uci set wireless.default_radio0.ieee80211w='1'
  uci -q del wireless.default_radio0.disabled
  uci commit wireless
  wifi reload
  ```

- 手动运行 workflow 时把「启用WiFi」选成 true 可直接启用默认无线接口（默认 SSID 为 `OpenWrt`，
  未设置密码；建议刷入后立即设置 SSID 和 WPA2/WPA3 密码）
- 性能优化：默认开启软件 flow offload（`/etc/uci-defaults/99-istoreos-tuning` 设置
  `flow_offloading=1`、`flow_offloading_hw=0`），开机由 `/etc/rc.local` 把 CPU governor 设为 `performance`
- **Tx-Power 上报修复已并入默认构建**：`scripts/diy-part2.sh` 会把
  `patches/mt76-txpower-reporting.patch` 注入 `package/kernel/mt76/patches/`，并把 mt76 的
  `PKG_RELEASE` 从 3 升到 4。补丁等价于上游 openwrt/mt76 的 `1e05654e6a` + `994443de60`：
  只新增 `mt76_connac_get_rate_power_limit()`（调用现有只读功率计算函数）和
  `mt792x_get_txpower()` 查询回调，从请求的 vif/link chanctx 推导 `*dbm`。
  它不修改 `mt76_connac_mcu_rate_txpower_band()`、EEPROM/SAR 表或任何固件下发路径，
  因此**只修正 `iw`/`iwinfo` 的 3 dBm 显示，不改变实际发射功率**。
  已验证补丁可干净应用到 iStoreOS mt76 `39c960c3`（含已有 97 个补丁）源码；本地 SDK 用内核
  6.12.112 交叉编译通过，`mt792x-lib.ko` 导出 `mt792x_get_txpower`、`mt7925-common.ko`
  引用它、`mt76-connac-lib.ko` 导出 `mt76_connac_get_rate_power_limit`，模块 vermagic 为
  `6.12.112 SMP mod_unload`

## 网络性能调优（BBR / fq_codel）

- `.config` 默认选中 `kmod-tcp-bbr`
- `/etc/sysctl.d/99-network-tuning.conf` 默认设置：
  ```ini
  net.core.default_qdisc=fq_codel
  net.ipv4.tcp_congestion_control=bbr
  net.ipv4.tcp_mtu_probing=1
  net.ipv4.tcp_slow_start_after_idle=0
  ```
- `fq_codel` 在该内核配置中已内置（`CONFIG_NET_SCH_FQ_CODEL=y`、`CONFIG_DEFAULT_FQ_CODEL=y`）
- 软件 flow offload 已默认开启；如果以后要上 SQM/CAKE 做精细限速，请先关闭 flow offloading
  （两者不要同时开启）

## 25.12 打包格式变更（apk）

25.12 起 OpenWrt 用 **apk** 打包，包版本必须形如 `1.0-r4`。第三方 feed 里有些包写成
`PKG_VERSION:=1.0-4` + 空的 `PKG_RELEASE`，`apk mkpkg` 会报 `package version is invalid` 并中断构建
（`luci-app-fileassistant` 就栽在这）。`diy-part2.sh` 会在 feeds 安装后统一扫描并归一化这类版本号
（只处理「纯数字.数字-数字」且 `PKG_RELEASE` 为空的，带字母后缀如 `1.0-rc1` 不受影响）。

## 宇阁（Yuge）MBIM 模组

实测 `05c6:9085`（固件 `WG920_NC5`）工作在 MBIM 组合：接口 0 是 DIAG、1 是 ADB、2/3 是 MBIM。
内核自带 `cdc_mbim` 直接绑定，生成 `/dev/cdc-wdm0` 和 `wwan0`，不需要额外驱动。

- **这个组合没有 AT 口**：`luci-app-modem` 按 VID `05c6` 把它当成美格，把 DIAG/ADB 口当 AT 口用，
  所以面板里的信息、短信、AT 调试都不可用
- **拨号**：用 OpenWrt 自带的 `mbim` 协议（电信 APN `ctnet`，移动 `cmnet`，联通 `3gnet`）：

  ```sh
  uci set network.wwan=interface
  uci set network.wwan.proto='mbim'
  uci set network.wwan.device='/dev/cdc-wdm0'
  uci set network.wwan.apn='ctnet'
  uci set network.wwan.pdptype='ipv4v6'
  uci commit network
  uci add_list firewall.@zone[1].network='wwan' && uci commit firewall
  ifup wwan
  ```
- **查 SIM / 信号**：`qmicli -p -d /dev/cdc-wdm0 --device-open-mbim --uim-get-card-status`
  （QMI-over-MBIM），或 `mbimcli -p -d /dev/cdc-wdm0 --query-subscriber-ready-status`

## 移远（Quectel）模组

默认启用移远厂商 QMI 方案：

- 驱动：`kmod-qmi_wwan_q`（`quectel_QMI_WWAN`），已由仓库补丁适配内核 6.12：
  `patches/quectel-qmi-wwan-6.12.patch`（`strlcpy` → `strscpy`、旧 `.ndo_do_ioctl` 改用
  `.ndo_siocdevprivate`、`qma_setting_store` 改 static 避免 `-Wmissing-prototypes`）
- 拨号：`quectel-cm`（面板 `luci-app-modem` 默认调用 `quectel-CM`）
- 树内通用 `kmod-usb-net-qmi-wwan` 与美格 `kmod-qmi_wwan_m` 默认关闭，避免同 VID/PID 驱动抢占绑定
- 静态 ID 表已补充 `2c7c:0307`（EM06-E / EM12-G，接口 4，mdm9x40 RawIP，补丁
  `patches/quectel-qmi-wwan-add-2c7c-0307.patch`）。若模组仍处于 Windows MSFT 组合且只暴露 AT 口，
  需要先用 AT 命令切到含 QMI 接口的正常 USB 组合，驱动才能绑定
- 若其它模组 PID 不在 `qmi_wwan_q` 源码 `products[]` 静态表里，需要为其追加 ID 或动态绑定后才能自动接管
- 进一步稳定性/性能优化：
  - `luci-app-modem` 自带 `modem_network_task.sh`，每 5 秒检查 `AT+CGPADDR`，无 IPv4 或
    `0.0.0.0` 时自动重拨/`ifup`（默认 `enable_dial=1`），无需额外看门狗
  - `files/etc/hotplug.d/usb/90-wwan-no-autosuspend` 在 USB 模组枚举时，
    对 Quectel `2c7c` / Fibocom `2cb7` / MeiG `2dee` / Qualcomm-Yuge `05c6` 关闭 USB autosuspend，
    避免空闲后模组掉线或 QMI/MBIM 设备节点消失
  - 内核网络栈默认 `tcp_mtu_probing=1`、`tcp_slow_start_after_idle=0`，缓解蜂窝链路 MTU 黑洞、
    避免空闲后 TCP 吞吐重新慢启动

## 美格（MeiG）模组（默认关闭）

默认不安装 `kmod-qmi_wwan_m` 与树内 `kmod-usb-net-qmi-wwan`。要重新使用美格 SRM815 等模组时：

1. 在 `scripts/diy-part2.sh` 的 5G 配置块把 `# CONFIG_PACKAGE_kmod-qmi_wwan_m is not set` 改为
   `CONFIG_PACKAGE_kmod-qmi_wwan_m=y`，并关闭 `CONFIG_PACKAGE_kmod-qmi_wwan_q`，避免同 VID/PID 抢绑定；
2. 如需树内通用驱动备选，再把 `# CONFIG_PACKAGE_kmod-usb-net-qmi-wwan is not set` 改成 `=y`，
   并在设备上执行 `echo 'blacklist qmi_wwan' > /etc/modprobe.d/meig-qmi.conf && reboot`，让厂商驱动优先接管；
3. 驱动源码与 6.12 补丁（`patches/meig-qmi-wwan-6.12.patch`，修原型、`usb_cdc_wdm_register` 新参数、
   `dev_addr` 只读、注释嵌套）都保留，构建时自动打补丁，打不上会终止构建。

| 驱动 | 覆盖 | 说明 |
|---|---|---|
| `kmod-qmi_wwan_m`（美格厂商，默认关闭） | `0x2dee/0x4d22`（SRM815 / SRM825L）+ `0x05c6/0xf601`（SLM750 / SLM730） | 含 SRM815 的 workaround：强制 RawIP、CDC DTR 激活数据口、NDIS 口识别 |
| `kmod-usb-net-qmi-wwan`（树内通用，默认关闭） | `0x2dee/0x4d22` 及其它厂商 QMI 模组 | 被美格厂商驱动抢占绑定时可加 blacklist 屏蔽 |

## 已知限制（25.12 线）

1. **部分 5G 厂商驱动在 6.12 上仍编不过**：`pcie_mhi` / `sprd_pcie` 依赖旧 MHI 接口，默认关闭；
   `qmi_wwan_q` 与 `qmi_wwan_m` 已由仓库补丁适配 6.12（默认启用移远 `qmi_wwan_q`）。源码全量收录在
   `package/community/`，其余驱动等上游适配 6.12 后再逐个打开。
2. **`CONFIG_ALL_KMODS` 已关闭**：否则上面那些驱动会被强制编译并拖垮构建。镜像只带 `.config` 选中的模块，
   其余 kmod 走 iStoreOS 官方源按需安装。
3. **Intel 核显 SR-IOV 已关闭**：`i915-sriov-dkms`（外部构建整颗 i915 驱动）在 25.12 上静默失败，
   且它是给虚拟机核显直通用的，5G 路由用不到；`diy-part2.sh` 里关掉了 `kmod-drm-i915-coex` /
   `kmod-drm-xe-sriov` / `kmod-intel-sriov-compat`，上游修好后删掉那三行即可
4. **kiddin9/kwrt-packages 已被 DMCA 下架**（HTTP 451，2026-04）：`luci-app-onliner` / `ramfree` / `netdata` /
   `rtbwmon` / `guest-wifi` 因此无法带上（`.config` 里已注释说明）；`luci-app-adguardhome` 可改用 luci 官方源。

## 默认配置

- IP: `http://192.168.10.1` or `http://iStoreOS.lan/`
  - 单网口 x86 机器：25.12 的 `rescan_nic.sh` 默认把唯一网口设成 `lan=dhcp`（旁路由思路），
    会导致没有固定 IP、访问不了。`diy-part2.sh` 已打补丁改成静态 LAN；想换网段就改 workflow
    里的 `lan_ip` 输入（或构建后 `uci set network.lan.ipaddr=...`）
- 用户名: `root`
- 密码: `password`
- 如果设备只有一个网口，则此网口就是 `LAN` , 如果大于一个网口, 默认第一个网口是 `WAN` 口, 其它都是 `LAN`
- 如果要修改 `LAN` 口 `IP` , 首页有个内网设置，或者用命令 `quickstart` 修改
- 北京时间每周日 `0:00` 定时编译（也可在 Actions 里手动 Run workflow）, `Release` 中只保留 x86-64 的最新版本
- 历史版本在 `Actions` 中选择一个已经运行完成且成功的 `workflow` 在页面底部可以看到 `Artifacts`, `Artifacts` 需要登录 Github 才能下载

## 支持架构

- x86-64（仅此一个）

## 架构对应的镜像包名称

### x86-64 架构

| 启动       | 包名称                                              |
| ---------- | --------------------------------------------------- |
| X86-64     | istoreos-x86-64-generic-squashfs-combined.img.gz    |
| X86-64-EFI | istoreos-x86-64-generic-squashfs-combined-efi.img.gz |
| LiveCD ISO | istoreos-x86-64-generic-*.iso（约 300MB，可放 Ventoy 或 dd 到小 U 盘） |

# 四、资源

- 5G模组拨号脚本：[点击查看](https://github.com/Siriling/istoreos-actions/tree/main/tools/5G%E6%A8%A1%E7%BB%84%E6%8B%A8%E5%8F%B7%E8%84%9A%E6%9C%AC)
- 5G模组使用教程：[点击查看](https://blog.siriling.com:1212/2023/03/18/openwrt-5g-modem/)

# 五、展示

暂无


# 六、鸣谢

- [istoreos](https://github.com/istoreos/istoreos)
- [P3TERX/Actions-OpenWrt](https://github.com/P3TERX/Actions-OpenWrt)
- [Microsoft Azure](https://azure.microsoft.com)
- [GitHub Actions](https://github.com/features/actions)
- [OpenWrt](https://github.com/openwrt/openwrt)
- [Lean&#39;s OpenWrt](https://github.com/coolsnowwolf/lede)
- [tmate](https://github.com/tmate-io/tmate)
- [mxschmitt/action-tmate](https://github.com/mxschmitt/action-tmate)
- [csexton/debugger-action](https://github.com/csexton/debugger-action)
- [Cowtransfer](https://cowtransfer.com)
- [WeTransfer](https://wetransfer.com/)
- [Mikubill/transfer](https://github.com/Mikubill/transfer)
- [softprops/action-gh-release](https://github.com/softprops/action-gh-release)
- [ActionsRML/delete-workflow-runs](https://github.com/ActionsRML/delete-workflow-runs)
- [dev-drprasad/delete-older-releases](https://github.com/dev-drprasad/delete-older-releases)
- [peter-evans/repository-dispatch](https://github.com/peter-evans/repository-dispatch)
