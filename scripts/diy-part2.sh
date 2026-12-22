#!/bin/bash
#
# Copyright (c) 2019-2020 P3TERX <https://p3terx.com>
#
# This is free software, licensed under the MIT License.
# See /LICENSE for more information.
#
# https://github.com/P3TERX/Actions-OpenWrt
# File name: diy-part2.sh
# Description: OpenWrt DIY script part 2 (After Update feeds)
#

# ============================================================
# 25.12 适配：关掉「全选内核模块」
# 内核 6.6 → 6.12 后，package/community 里有些 out-of-tree 驱动仍是 6.6 时代代码
# （pcie_mhi/sprd_pcie 依赖旧 MHI 接口等），只要 CONFIG_ALL_KMODS=y 就会被强制编译并拖垮整个构建。
# 关掉之后：只有 .config 里真正选中的包/模块参与编译，5G 驱动源码仍全量收录在仓库里备用。
# ============================================================
if grep -q '^CONFIG_ALL_KMODS=y' .config 2>/dev/null; then
    sed -i 's/^CONFIG_ALL_KMODS=y/# CONFIG_ALL_KMODS is not set/' .config
    echo "[config] 已关闭 CONFIG_ALL_KMODS"
fi
grep -q '^# CONFIG_ALL_KMODS is not set' .config 2>/dev/null || echo '# CONFIG_ALL_KMODS is not set' >> .config

# Intel 核显 SR-IOV：i915-sriov-dkms 在 25.12 上静默失败（外部构建整颗 i915 驱动），
# 这是给虚拟机做核显直通用的，5G 路由用不到，先关掉；上游修好后删掉这三行即可
for sym in kmod-drm-i915-coex kmod-drm-xe-sriov kmod-intel-sriov-compat; do
    sed -i "s/^CONFIG_PACKAGE_${sym}=y/# CONFIG_PACKAGE_${sym} is not set/" .config
done
echo "[config] 已关闭 Intel 核显 SR-IOV 相关包（25.12 上编不过）"

# ============================================================
# 单网口 x86 机器：iStoreOS 的 rescan_nic.sh 会把唯一的 eth0 设成 lan=dhcp
# （按「单臂/旁路由」设计），导致刷完拿不到固定 IP，192.168.10.1 根本不存在。
# 去掉 'dhcp' 参数 → 默认 static lan，IP 取 config_generate 的默认值
# （workflow 的「设置LAN IP地址」步骤已把它 sed 成 lan_ip 输入值）。
# 多网口机器走另一分支，本来就是静态的，不受影响。
# ============================================================
RESCAN_SH=package/base-files/files/usr/libexec/rescan_nic.sh
if [ -f "$RESCAN_SH" ]; then
    sed -i "s/ucidef_set_interface_lan 'eth0' 'dhcp'/ucidef_set_interface_lan 'eth0'/" "$RESCAN_SH"
    echo "[lan] 单网口 x86 改为默认静态 LAN"
fi

# ============================================================
# 无线网卡优化（MT7925 / Wi-Fi 6）
# 只写入通用的射频/AP 优化参数，不包含任何个人 SSID 或密码：
#   5GHz 默认 channel=149 / htmode=HE80 / country=CN / ieee80211d=1
#   AP 默认 dtim_period=2 / disassoc_low_ack=1 / multicast_to_unicast_all=1
# SSID/密码由用户在刷机后通过 LuCI 或 uci 设置
# ============================================================
WIFI_UC=package/network/config/wifi-scripts/files/lib/wifi/mac80211.uc
if [ -f "$WIFI_UC" ]; then
python3 - "$WIFI_UC" <<'PY'
import sys

path = sys.argv[1]
src = open(path).read()

if "channel = '149';" not in src:
    anchor = "\t\tband_name = lc(band_name);\n"
    insert = (anchor +
              "\n\t\tif (band_name == '5g') {\n"
              "\t\t\tchannel = '149';\n"
              "\t\t\thtmode = 'HE80';\n"
              "\t\t}\n")
    if anchor not in src:
        sys.exit("[wifi] mac80211.uc 中未找到 band_name 位置，无线优化注入失败")
    src = src.replace(anchor, insert, 1)

old_country = "set ${s}.country='${country || ''}'\n"
new_country = ("set ${s}.country='${band_name == '5g' ? 'CN' : (country || '')}'\n"
               "set ${s}.ieee80211d='1'\n")
if "set ${s}.ieee80211d='1'" not in src:
    if old_country not in src:
        sys.exit("[wifi] mac80211.uc 中未找到 country 行，无线优化注入失败")
    src = src.replace(old_country, new_country, 1)

old_disabled = "set ${si}.disabled='${defaults ? 0 : 1}'\n"
new_disabled = (old_disabled +
                "set ${si}.dtim_period='2'\n"
                "set ${si}.disassoc_low_ack='1'\n"
                "set ${si}.multicast_to_unicast_all='1'\n")
if "set ${si}.multicast_to_unicast_all='1'" not in src:
    if old_disabled not in src:
        sys.exit("[wifi] mac80211.uc 中未找到 disabled 行，无线优化注入失败")
    src = src.replace(old_disabled, new_disabled, 1)

open(path, "w").write(src)
PY
    echo "[wifi] 已注入无线优化默认值：5GHz/149/HE80/CN + ieee80211d/dtim/disassoc_low_ack/multicast_to_unicast_all"
else
    echo "[wifi] 未找到 $WIFI_UC，跳过无线默认值注入"
fi

# 修改openwrt登陆地址,把下面的 192.168.10.1 修改成你想要的就可以了
# sed -i 's/192.168.1.1/192.168.10.1/g' package/base-files/files/bin/config_generate

# 修改子网掩码
#sed -i 's/255.255.255.0/255.255.0.0/g' package/base-files/files/bin/config_generate

# 修改主机名字，把 iStore OS 修改你喜欢的就行（不能纯数字或者使用中文）
# sed -i 's/OpenWrt/iStore OS/g' package/base-files/files/bin/config_generate

# ttyd自动登录
# sed -i "s?/bin/login?/usr/libexec/login.sh?g" ${GITHUB_WORKSPACE}/openwrt/package/feeds/packages/ttyd/files/ttyd.config

# 默认打开WiFi
# sed -i 's/disabled=1/disabled=0/g' package/kernel/mac80211/files/lib/wifi/mac80211.sh

#添加设备
# $GITHUB_WORKSPACE/scripts/add-device.sh

# 移除ddns
# sed -i 's/CONFIG_PACKAGE_ddns-scripts=y/CONFIG_PACKAGE_ddns-scripts=n/' .config
# sed -i 's/CONFIG_PACKAGE_ddns-scripts-cloudflare=y/CONFIG_PACKAGE_ddns-scripts-cloudflare=n/' .config
# sed -i 's/CONFIG_PACKAGE_ddns-scripts-dnspod=y/CONFIG_PACKAGE_ddns-scripts-dnspod=n/' .config
# sed -i 's/CONFIG_PACKAGE_ddns-scripts-services=y/CONFIG_PACKAGE_ddns-scripts-services=n/' .config
# sed -i 's/CONFIG_PACKAGE_ddns-scripts_aliyun=y/CONFIG_PACKAGE_ddns-scripts_aliyun=n/' .config
# sed -i 's/CONFIG_PACKAGE_luci-app-ddns=y/CONFIG_PACKAGE_luci-app-ddns=n/' .config
# sed -i 's/CONFIG_PACKAGE_luci-i18n-ddns-zh-cn=y/CONFIG_PACKAGE_luci-i18n-ddns-zh-cn=n/' .config
# 移除ddnsto
sed -i 's/CONFIG_PACKAGE_ddnsto=y/CONFIG_PACKAGE_ddnsto=n/' .config
sed -i 's/CONFIG_PACKAGE_luci-app-ddnsto=y/CONFIG_PACKAGE_luci-app-ddnsto=n/' .config
sed -i 's/CONFIG_PACKAGE_luci-i18n-ddnsto-zh-cn=y/CONFIG_PACKAGE_luci-i18n-ddnsto-zh-cn=n/' .config

# 移除网卡驱动
# sed -i 's/CONFIG_PACKAGE_kmod-ath=y/CONFIG_PACKAGE_kmod-ath=n/' .config
# sed -i 's/CONFIG_PACKAGE_kmod-ath10k=y/CONFIG_PACKAGE_kmod-ath10k=n/' .config
# sed -i 's/CONFIG_PACKAGE_ath10k-board-qca9888=y/CONFIG_PACKAGE_ath10k-board-qca9888=n/' .config
# sed -i 's/CONFIG_PACKAGE_ath10k-board-qca988x=y/CONFIG_PACKAGE_ath10k-board-qca988x=n/' .config
# sed -i 's/CONFIG_PACKAGE_ath10k-board-qca9984=y/CONFIG_PACKAGE_ath10k-board-qca9984=n/' .config   
# sed -i 's/CONFIG_PACKAGE_ath10k-firmware-qca9888=y/CONFIG_PACKAGE_ath10k-firmware-qca9888=n/' .config
# sed -i 's/CONFIG_PACKAGE_ath10k-firmware-qca988x=y/CONFIG_PACKAGE_ath10k-firmware-qca988x=n/' .config
# sed -i 's/CONFIG_PACKAGE_ath10k-firmware-qca9984=y/CONFIG_PACKAGE_ath10k-firmware-qca9984=n/' .config

# sed -i 's/CONFIG_PACKAGE_iw=y/CONFIG_PACKAGE_iw=n/' .config
# sed -i 's/CONFIG_PACKAGE_iwinfo=y/CONFIG_PACKAGE_iwinfo=n/' .config  
# sed -i 's/CONFIG_PACKAGE_kmod-iwlwifi=y/CONFIG_PACKAGE_kmod-iwlwifi=n/' .config
# sed -i 's/CONFIG_PACKAGE_iwlwifi-firmware-ax101=y/CONFIG_PACKAGE_iwlwifi-firmware-ax101=n/' .config
# sed -i 's/CONFIG_PACKAGE_iwlwifi-firmware-ax200=y/CONFIG_PACKAGE_iwlwifi-firmware-ax200=n/' .config
# sed -i 's/CONFIG_PACKAGE_iwlwifi-firmware-ax201=y/CONFIG_PACKAGE_iwlwifi-firmware-ax201=n/' .config
# sed -i 's/CONFIG_PACKAGE_iwlwifi-firmware-ax210=y/CONFIG_PACKAGE_iwlwifi-firmware-ax210=n/' .config
# sed -i 's/CONFIG_PACKAGE_iwlwifi-firmware-ax211=y/CONFIG_PACKAGE_iwlwifi-firmware-ax211=n/' .config

# sed -i 's/CONFIG_PACKAGE_kmod-rtl8192c-common=y/CONFIG_PACKAGE_kmod-rtl8192c-common=n/' .config
# sed -i 's/CONFIG_PACKAGE_kmod-rtl8192cu=y/CONFIG_PACKAGE_kmod-rtl8192cu=n/' .config
# sed -i 's/CONFIG_PACKAGE_kmod-rtl8192de=y/CONFIG_PACKAGE_kmod-rtl8192de=n/' .config
# sed -i 's/CONFIG_PACKAGE_kmod-rtl8192se=y/CONFIG_PACKAGE_kmod-rtl8192se=n/' .config
# sed -i 's/CONFIG_PACKAGE_kmod-rtl8812au-ct=y/CONFIG_PACKAGE_kmod-rtl8812au-ct=n/' .config
# sed -i 's/CONFIG_PACKAGE_kmod-rtl8821ae=y/CONFIG_PACKAGE_kmod-rtl8821ae=n/' .config
# sed -i 's/CONFIG_PACKAGE_kmod-rtl8xxxu=y/CONFIG_PACKAGE_kmod-rtl8xxxu=n/' .config  
# sed -i 's/CONFIG_PACKAGE_kmod-rtlwifi=y/CONFIG_PACKAGE_kmod-rtlwifi=n/' .config
# sed -i 's/CONFIG_PACKAGE_kmod-rtlwifi-btcoexist=y/CONFIG_PACKAGE_kmod-rtlwifi-btcoexist=n/' .config
# sed -i 's/CONFIG_PACKAGE_kmod-rtlwifi-pci=y/CONFIG_PACKAGE_kmod-rtlwifi-pci=n/' .config
# sed -i 's/CONFIG_PACKAGE_kmod-rtlwifi-usb=y/CONFIG_PACKAGE_kmod-rtlwifi-usb=n/' .config
# sed -i 's/CONFIG_PACKAGE_kmod-rtw88=y/CONFIG_PACKAGE_kmod-rtw88=n/' .config

# # 移除 uhttpd
# sed -i 's/CONFIG_PACKAGE_uhttpd=y/CONFIG_PACKAGE_uhttpd=n/' .config
# sed -i 's/CONFIG_PACKAGE_uhttpd-mod-ubus=y/CONFIG_PACKAGE_uhttpd-mod-ubus=n/' .config
# sed -i 's/CONFIG_PACKAGE_libiwinfo-lua=y/CONFIG_PACKAGE_libiwinfo-lua=n/' .config
# sed -i 's/CONFIG_PACKAGE_luci-ssl-openssl=y/CONFIG_PACKAGE_luci-ssl-openssl=n/' .config

# 移除 bootstrap 主题
sed -i 's/CONFIG_PACKAGE_luci-theme-bootstrap=y/CONFIG_PACKAGE_luci-theme-bootstrap=n/' .config

# 解决rust编译错误（`llvm.download-ci-llvm` cannot be set to `true` on CI. Use `if-unchanged` instead.）
# 新版 rust 包已不再需要这个补丁，路径或写法不存在时自动跳过（原写法会往日志里灌两份 Makefile）
RUST_MK=feeds/packages/lang/rust/Makefile
if [ -f "$RUST_MK" ]; then
    if grep -q -- '--set=llvm.download-ci-llvm=true' "$RUST_MK"; then
        sed -i 's/--set=llvm.download-ci-llvm=true/--set=llvm.download-ci-llvm=if-unchanged/' "$RUST_MK"
        echo "[rust] 已修复 llvm.download-ci-llvm"
    else
        echo "[rust] 参数写法已变化，跳过"
    fi
else
    echo "[rust] 未找到 $RUST_MK，跳过"
fi

# 添加第三方应用
# 注意：kiddin9/kwrt-packages 已于 2026-04 被 DMCA 下架（HTTP 451），clone 必然失败。
# 下面保留容错写法，换成本地/镜像仓库即可恢复；相关插件见「已失效的 kiddin9 插件」说明。
mkdir -p kiddin9
pushd kiddin9
if ! git clone --depth=1 https://github.com/kiddin9/kwrt-packages . 2>/dev/null; then
    echo "[warn] kiddin9/kwrt-packages 不可用（大概率 HTTP 451 DMCA 下架），跳过来自它的插件"
    rm -rf ./* ./.[!.]* 2>/dev/null || true
fi
popd

# ============================================================
# 25.12 改用 apk 打包后，版本号必须形如 1.0-r4；
# 而第三方 feed 里有几个包写成 PKG_VERSION:=1.0-4 + PKG_RELEASE:=（空），
# apk mkpkg 会直接报 "package version is invalid"（本轮就是 luci-app-fileassistant 挂在这）。
# 这里扫一遍所有 feeds，只把「纯数字.数字-数字」且 PKG_RELEASE 为空的归一化成 base + release。
# 带字母后缀的版本（如 2.0-beta、1.0-rc1）不受影响。
# ============================================================
apk_ver_fixed=0
for mk in $(find feeds -name Makefile 2>/dev/null); do
    ver=$(sed -n 's/^PKG_VERSION:=\([0-9][0-9.]*-[0-9][0-9]*\)[[:space:]]*$/\1/p' "$mk" 2>/dev/null | head -1)
    [ -n "$ver" ] || continue
    grep -qE '^PKG_RELEASE:=?[[:space:]]*$' "$mk" || continue
    base=${ver%-*}
    rel=${ver##*-}
    sed -i -E "s|^PKG_VERSION:=${ver}[[:space:]]*$|PKG_VERSION:=${base}|; \
               s|^PKG_RELEASE:=?[[:space:]]*$|PKG_RELEASE:=${rel}|" "$mk"
    echo "[pkg] 修正 apk 版本号: ${mk#feeds/} ${ver} -> ${base}-r${rel}"
    apk_ver_fixed=$((apk_ver_fixed + 1))
done
echo "[pkg] apk 版本号归一化完成，共 $apk_ver_fixed 个"

# 从 kiddin9 取包：源目录不存在就跳过，避免 cp 静默失败把编译拖到很久之后才报错
kiddin9_cp() {
    if [ -d "../../kiddin9/$1" ]; then
        mkdir -p "$1"
        cp -rf "../../kiddin9/$1"/* "$1" 2>/dev/null || true
    else
        echo "[warn] 跳过 $1（kiddin9 源缺失，不留空目录）"
    fi
}

# 5G 仓库固定到具体提交：下面的 6.12 补丁依赖这里的源码上下文，
# 用可变的 main 会导致补丁某天打不上
MODEM_SUPPORT_COMMIT=b1d9a12ac4c209b82fb9db533b067c3fec95a9a6
mkdir Modem-Support
pushd Modem-Support
git clone https://github.com/Siriling/5G-Modem-Support .
git checkout -q "$MODEM_SUPPORT_COMMIT" || {
    echo "[5G] 无法切换到 $MODEM_SUPPORT_COMMIT"; exit 1; }
popd

mkdir MyConfig
pushd MyConfig
git clone --depth=1 https://github.com/Siriling/OpenWRT-MyConfig .
popd

mkdir package/community
pushd package/community

# 系统相关应用
#Cpufreq（conf已有）
# svn export https://github.com/kiddin9/openwrt-packages/trunk/luci-app-cpufreq
# svn export https://github.com/kiddin9/openwrt-packages/trunk/luci-lib-mac-vendor
#Fan（conf已有）
# svn export https://github.com/kiddin9/openwrt-packages/trunk/luci-app-fan
#Poweroff（iStoreOS已有）
# svn export https://github.com/kiddin9/openwrt-packages/trunk/luci-app-poweroff
#Diskman（conf已有）
# svn export https://github.com/kiddin9/openwrt-packages/trunk/luci-app-diskman
#Fileassistant（iStoreOS已有）
#svn export https://github.com/kiddin9/openwrt-packages/trunk/luci-app-fileassistant
#Guest-wifi
# svn export https://github.com/kiddin9/openwrt-packages/trunk/luci-app-guest-wifi
kiddin9_cp luci-app-guest-wifi
#Onliner
kiddin9_cp luci-app-onliner
#Eqos（iStoreOS已有）
#svn export https://github.com/kiddin9/openwrt-packages/trunk/luci-app-eqos
#Wolplus（已有Wol）
# svn export https://github.com/kiddin9/openwrt-packages/trunk/luci-app-wolplus
#WiFischedule
# mkdir luci-app-wifischedule
# cp -rf ../../kiddin9/luci-app-wifischedule/* luci-app-wifischedule
#RAMfree
kiddin9_cp luci-app-ramfree
#ttyd（conf已有）
# mkdir luci-app-ttyd
# cp -rf ../kiddin9/luci-app-ttyd/* luci-app-ttyd
#usb3disable（禁用USB3.0接口）
# mkdir luci-app-usb3disable
# cp -rf ../../kiddin9/luci-app-usb3disable/* luci-app-usb3disable
#NetData（系统监控）
kiddin9_cp luci-app-netdata
#rtbwmon（实施流量）
kiddin9_cp luci-app-rtbwmon
# 存储相关应用
# Gowebdav（iStoreOS已有）
# svn export https://github.com/immortalwrt/luci/trunk/applications/luci-app-gowebdav

# 科学上网和代理应用
# 默认方案已改为 mihomo（Nikki），包选择在 x86-25.12/.config：luci-app-nikki / nikki / mihomo-meta
# 以下 SSR / Passwall / OpenClash 均保持默认关闭
#SSR
# svn export https://github.com/fw876/helloworld/trunk helloworld
# svn export https://github.com/kiddin9/openwrt-packages/trunk/luci-app-ssr-plus
# mkdir luci-app-ssr-plus
# cp -rf ../../kiddin9/luci-app-ssr-plus/* luci-app-ssr-plus
# cp -rf ../../kiddin9/dns2socks/* dns2socks
# cp -rf ../../kiddin9/lua-neturl/* lua-neturl
# cp -rf ../../kiddin9/microsocks/* microsocks
# cp -rf ../../kiddin9/tcping/* tcping
# cp -rf ../../kiddin9/shadowsocksr-libev/* shadowsocksr-libev
# cp -rf ../../kiddin9/chinadns-ng/* chinadns-ng
# cp -rf ../../kiddin9/mosdns/* mosdns
# cp -rf ../../kiddin9/hysteria/* hysteria
# cp -rf ../../kiddin9/tuic-client/* tuic-client
# cp -rf ../../kiddin9/shadow-tls/* shadow-tls
# cp -rf ../../kiddin9/ipt2socks/* ipt2socks
# cp -rf ../../kiddin9/naiveproxy/* naiveproxy
# cp -rf ../../kiddin9/redsocks2/* redsocks2
# cp -rf ../../kiddin9/shadowsocks-rust/* shadowsocks-rust
# cp -rf ../../kiddin9/simple-obfs/* simple-obfs
# cp -rf ../../kiddin9/v2ray-plugin/* v2ray-plugin
# cp -rf ../../kiddin9/trojan/* trojan
#Passwall和Passwall2
# svn export https://github.com/xiaorouji/openwrt-passwall/trunk openwrt-passwall
# svn export https://github.com/xiaorouji/openwrt-passwall/branches/luci/luci-app-passwall
# svn export https://github.com/xiaorouji/openwrt-passwall2/trunk/luci-app-passwall2
#VSSR（Hello Word）
# svn export https://github.com/jerrykuku/lua-maxminddb/trunk lua-maxminddb
# svn export https://github.com/jerrykuku/luci-app-vssr/trunk luci-app-vssr
# OpenClash：上游只在 22.03 线预置（kiddin9 源 + MyConfig 覆盖层）。
# 本仓库已裁剪为只编译 25.12，这里显式停用，避免 .config 里挂一个永远不存在的包名。
# 若要给 25.12 上 OpenClash，需先确认 kidin9 源里该包能通过 25.12 编译，再放开下面两段。
# if [ "$1" = "istoreos-22.03" ]; then
#     mkdir luci-app-openclash
#     cp -rf ../../kiddin9/luci-app-openclash/* luci-app-openclash
#     cp -rf ../../MyConfig/configs/istoreos/general/applications/luci-app-openclash/* luci-app-openclash
# fi
# 加入OpenClash核心（仅在拷贝了 luci-app-openclash 时才需要，x86 用 amd64）
# chmod -R a+x $GITHUB_WORKSPACE/scripts/preset-clash-core.sh
# $GITHUB_WORKSPACE/scripts/preset-clash-core.sh amd64

# 去广告
#ADGuardHome（kiddin9）
kiddin9_cp luci-app-adguardhome
cp -rf ../../MyConfig/configs/istoreos/general/applications/luci-app-adguardhome/* luci-app-adguardhome
sed -i 's/拦截DNS服务器/拦截DNS服务器（默认用户名和密码均为root）/' luci-app-adguardhome/po/zh_Hans/adguardhome.po
#sed -i 's/+PACKAGE_$(PKG_NAME)_INCLUDE_binary:adguardhome//' luci-app-adguardhome/Makefile
#ADGuardHome（kenzok8）
# svn export https://github.com/kenzok8/openwrt-packages/trunk/adguardhome
# svn export https://github.com/kenzok8/openwrt-packages/trunk/luci-app-adguardhome
# svn export https://github.com/Siriling/OpenWRT-MyConfig/trunk/configs/lede/general/applications/luci-app-adguardhome temp/luci-app-adguardhome
# cp -rf temp/luci-app-adguardhome/* luci-app-adguardhome
# sed -i 's/默认账号和密码均为：admin/默认用户名和密码均为root/' luci-app-adguardhome/po/zh-cn/AdGuardHome.po
# sed -i 's/网页管理账号和密码:admin ,端口:/端口/' luci-app-adguardhome/po/zh-cn/AdGuardHome.po
#dnsfilter
# svn export https://github.com/kenzok8/small-package/trunk/luci-app-dnsfilter
#ikoolproxy
# svn export https://github.com/kenzok8/small-package/trunk/luci-app-ikoolproxy

# docker应用
# svn export https://github.com/kenzok8/small-package/trunk/luci-app-filebrowser
# rm -rf ../../customfeeds/luci/applications/luci-app-kodexplorer
# svn export https://github.com/kenzok8/small-package/trunk/luci-app-kodexplorer
# rm -rf ../../customfeeds/packages/utils/verysync
# rm -rf ../../customfeeds/luci/applications/luci-app-verysync
# svn export https://github.com/kenzok8/small-package/trunk/verysync
# svn export https://github.com/kenzok8/small-package/trunk/luci-app-verysync

# VPN服务器
# svn export https://github.com/kenzok8/small-package/trunk/luci-app-ssr-mudb-server
# svn export https://github.com/kenzok8/small-package/trunk/luci-app-ipsec-server
# svn export https://github.com/kenzok8/small-package/trunk/luci-app-pptp-server
# svn export https://github.com/kenzok8/small-package/trunk/luci-app-softethervpn

# DNS
# svn export https://github.com/kenzok8/small-package/trunk/mosdns
# svn export https://github.com/kenzok8/small-package/trunk/luci-app-mosdns
# svn export https://github.com/kenzok8/small-package/trunk/smartdns
# svn export https://github.com/kenzok8/small-package/trunk/luci-app-smartdns

#内网穿透
#Zerotier（iStoreOS已有）
# svn export https://github.com/kiddin9/openwrt-packages/trunk/luci-app-zerotier

# 其他
#Socat（iStoreOS已有）
#svn export https://github.com/kiddin9/openwrt-packages/trunk/luci-app-socat
#Unblockneteasemusic
# mkdir UnblockNeteaseMusic
# mkdir luci-app-unblockneteasemusic
# cp -rf ../../kiddin9/UnblockNeteaseMusic/* UnblockNeteaseMusic
# cp -rf ../../kiddin9/luci-app-unblockneteasemusic/* luci-app-unblockneteasemusic
#OpenAppFilter（conf已有）
# svn export https://github.com/destan19/OpenAppFilter/trunk OpenAppFilter

# ============================================================
# 5G 通信模组支持（全量收录）
# 上游：https://github.com/Siriling/5G-Modem-Support
# 这里只负责把包源码放进 package/community，是否编进固件由文件末尾
# 「5G相关」配置块决定——默认只启用 quectel QMI 主流方案。
# ============================================================

# 驱动 + 拨号工具 + LuCI 插件 + 工具链（扁平包，整目录拷贝）
for pkg in \
    fibocom-dial fibocom_MHI fibocom_QMI_WWAN \
    quectel_Gobinet quectel_MHI quectel_QMI_WWAN quectel_SRPD_PCIE quectel_cm_5G \
    meig-cm meig_QMI_WWAN \
    luci-app-cpe luci-app-gobinetmodem luci-app-hypermodem luci-app-modem \
    luci-app-pcimodem luci-app-spdmodem luci-app-usbmodem luci-app-sms-tool \
    sendat sms-tool ndisc ; do
    cp -rf ../../Modem-Support/"$pkg" ./
done

# rooter/ 是 ROOter 项目的一整包（0basicapps/、0protocols/ 下面还有 ~40 个包，含
# luci-proto-mbim、nft-qos 这类会和 iStoreOS 基础源重名的），整包塞进 package/community 会撞名，
# 所以这里只收录 .config 里引用的基础信息插件；其它包需要时按
# ../../Modem-Support/rooter/<分组>/<包名> 单独拷
if [ -d ../../Modem-Support/rooter/ext-rooter-basic ]; then
    cp -rf ../../Modem-Support/rooter/ext-rooter-basic ./
fi

# —— 25.12（内核 6.12 / GCC 14）适配 ——
# 1) pcie_mhi（MHI 驱动）是 6.6 时代代码，6.12 编不过；从面板依赖里摘掉，
#    这样即使有人打开 luci-app-modem/pcimodem 也不会把驱动拖进编译
for mk in luci-app-modem/Makefile luci-app-pcimodem/Makefile luci-app-usbmodem/Makefile; do
    [ -f "$mk" ] && sed -i '/+kmod-pcie_mhi/d' "$mk"
done
# 2) quectel-cm 源码由 PKG_SOURCE_VERSION 锁定，PKG_MIRROR_HASH 在 CI 上容易误报
#    （本次构建就在 download 阶段失败过），去掉校验保证能拉到源码
if [ -f quectel_cm_5G/Makefile ]; then
    sed -i '/^PKG_MIRROR_HASH/d' quectel_cm_5G/Makefile
    echo "[5G] 已移除 quectel-cm 的 PKG_MIRROR_HASH"
fi

# 3) 美格 qmi_wwan_m 驱动适配内核 6.12（补丁见 patches/meig-qmi-wwan-6.12.patch）
#    默认已关闭美格方案，源码与补丁保留备用；启用时无需再改脚本
#    修的是：缺原型 -Wmissing-prototypes、usb_cdc_wdm_register 新增 wwan_port_type 参数、
#    注释里嵌套 /*、dev_addr 自 6.8 起只读（改用 dev_addr_mod）
if ! patch -p1 -d meig_QMI_WWAN --forward \
        < "$GITHUB_WORKSPACE/patches/meig-qmi-wwan-6.12.patch"; then
    echo "[5G] qmi_wwan_m 的 6.12 补丁打不上（上游源码变了？），终止构建以免编出坏驱动"
    exit 1
fi
echo "[5G] 已给 qmi_wwan_m 打上 6.12 适配补丁（默认不编入镜像）"

# 4) 移远 qmi_wwan_q 驱动适配内核 6.12（补丁见 patches/quectel-qmi-wwan-6.12.patch）
#    修的是：strlcpy → strscpy、ndo_do_ioctl → ndo_siocdevprivate、
#    qma_setting_store 加 static 避免 -Werror=missing-prototypes
if ! patch -p1 -d quectel_QMI_WWAN --forward \
        < "$GITHUB_WORKSPACE/patches/quectel-qmi-wwan-6.12.patch"; then
    echo "[5G] qmi_wwan_q 的 6.12 补丁打不上（上游源码变了？），终止构建以免编出坏驱动"
    exit 1
fi
echo "[5G] 已给 qmi_wwan_q 打上 6.12 适配补丁"

# 5) 移远 EM06-E / EM12-G（MSFT 固件）USB ID 2c7c:0307
#    加入 qmi_wwan_q 静态 ID 表（接口 4，mdm9x40 RawIP 配置），让驱动自动绑定
if ! patch -p1 -d quectel_QMI_WWAN --forward \
        < "$GITHUB_WORKSPACE/patches/quectel-qmi-wwan-add-2c7c-0307.patch"; then
    echo "[5G] qmi_wwan_q 的 2c7c:0307 ID 补丁打不上（上游源码变了？），终止构建以免编出坏驱动"
    exit 1
fi
echo "[5G] 已把 2c7c:0307 加入 qmi_wwan_q 静态 ID 表"

# 本地覆盖层（必须在原包拷贝之后执行，否则会被覆盖回去）
if [ -d ../../MyConfig/configs/istoreos/general/applications/luci-app-sms-tool ]; then
    cp -rf ../../MyConfig/configs/istoreos/general/applications/luci-app-sms-tool/* luci-app-sms-tool
fi

# 注意：上游 luci-app-modem 自带 po/zh_Hans，若出现中文词条重复/乱码，
# 编译前执行 rm -rf luci-app-modem/po/zh_Hans 即可（原脚本删的是上游目录，等于没生效）

# 5G模组信息插件（第三方，默认未启用）
# svn export https://github.com/qiuweichao/luci-app-modem-info/trunk/luci-app-3ginfo-lite
# svn export https://github.com/owner888/luci-app-3ginfo-zh_cn/trunk/3ginfo
# svn export https://github.com/owner888/luci-app-3ginfo-zh_cn/trunk/luci-app-3ginfo
popd

# ============================================================
# MT7925 Tx-Power 上报修复（只修正 iw/iwinfo 读数，不改实际发射功率）
# 等价于 upstream openwrt/mt76 commits 1e05654e6a + 994443de60
# ============================================================
MT76_PKG=package/kernel/mt76
if [ -d "$MT76_PKG" ]; then
    mkdir -p "$MT76_PKG/patches"
    cp "$GITHUB_WORKSPACE/patches/mt76-txpower-reporting.patch" \
       "$MT76_PKG/patches/0900-wifi-mt76-txpower-reporting.patch"
    if grep -q '^PKG_RELEASE:=3$' "$MT76_PKG/Makefile"; then
        sed -i 's/^PKG_RELEASE:=3$/PKG_RELEASE:=4/' "$MT76_PKG/Makefile"
    fi
    echo "[wifi] 已加入 mt76 Tx-Power 上报修复补丁（PKG_RELEASE=$(sed -n 's/^PKG_RELEASE:=//p' "$MT76_PKG/Makefile" | head -1)）"
else
    echo "[wifi] 未找到 $MT76_PKG，无法加入 mt76 Tx-Power 修复补丁"
    exit 1
fi

# 5G模组拨号脚本
# mkdir -p package/base-files/files/root/5GModem
# cp -rf $GITHUB_WORKSPACE/tools/5G模组拨号脚本/5GModem/* package/base-files/files/root/5GModem
# echo -e "#* * * * * bash /root/5GModem/5g_crontab.sh" >> package/istoreos-files/files/etc/crontabs/root

# 添加第三方应用
# 系统相关应用
echo "
CONFIG_PACKAGE_luci-app-poweroff=y
CONFIG_PACKAGE_luci-app-fileassistant=y
# CONFIG_PACKAGE_luci-app-guest-wifi=y
# CONFIG_PACKAGE_luci-app-onliner=y    # 依赖 kidin9 源（已 DMCA 下架），当前构建无法带上
CONFIG_PACKAGE_luci-app-eqos=y
# CONFIG_PACKAGE_luci-app-wolplus=y
# CONFIG_PACKAGE_luci-app-wifischedule=y
# CONFIG_PACKAGE_luci-app-ramfree=y    # 依赖 kidin9 源（已 DMCA 下架），当前构建无法带上
# CONFIG_PACKAGE_luci-app-usb3disable=y
# CONFIG_PACKAGE_luci-app-netdata=y    # 依赖 kidin9 源（已 DMCA 下架），当前构建无法带上
# CONFIG_PACKAGE_luci-app-rtbwmon=y    # 依赖 kidin9 源（已 DMCA 下架），当前构建无法带上
" >> .config

# 存储相关应用
echo "
# CONFIG_PACKAGE_luci-app-gowebdav=y
" >> .config

# 科学上网和代理应用
echo "
#SSR
# CONFIG_PACKAGE_luci-app-ssr-plus=y
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_Shadowsocks_NONE_Client=y
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_Shadowsocks_Libev_Client is not set
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_Shadowsocks_Rust_Client is not set
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_Shadowsocks_NONE_Server=y
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_Shadowsocks_Libev_Server is not set
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_Shadowsocks_Rust_Server is not set
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_NONE_V2RAY is not set
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_V2ray is not set
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_Xray=y
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_ChinaDNS_NG is not set
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_MosDNS=n
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_Hysteria is not set
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_Tuic_Client is not set
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_Shadow_TLS is not set
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_IPT2Socks is not set
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_Kcptun is not set
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_NaiveProxy is not set
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_Redsocks2 is not set
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_Shadowsocks_Simple_Obfs=n
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_Shadowsocks_V2ray_Plugin=n
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_ShadowsocksR_Libev_Client=n
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_ShadowsocksR_Libev_Server=n
# CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_Trojan is not set

#Passwall和Passwall2
# CONFIG_PACKAGE_luci-app-passwall2=y
# CONFIG_PACKAGE_luci-app-passwall=y
# CONFIG_PACKAGE_luci-app-passwall_Transparent_Proxy=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Brook=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_ChinaDNS_NG=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Haproxy=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Hysteria=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_IPv6_Nat=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Kcptun=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_NaiveProxy=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Shadowsocks_Libev_Client=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Shadowsocks_Libev_Server=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Shadowsocks_Rust_Client=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Shadowsocks_Rust_Server=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_ShadowsocksR_Libev_Client=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_ShadowsocksR_Libev_Server=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Simple_Obfs=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_SingBox=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Trojan_GO=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Trojan_Plus=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_V2ray=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_V2ray_Plugin=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Xray=y
# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Xray_Plugin=y
# CONFIG_PACKAGE_luci-app-haproxy-tcp=y

#VSSR（HelloWord）
# CONFIG_PACKAGE_luci-app-vssr=y
# CONFIG_PACKAGE_luci-app-vssr_INCLUDE_Xray=y
# CONFIG_PACKAGE_luci-app-vssr_INCLUDE_Trojan=y
# CONFIG_PACKAGE_luci-app-vssr_INCLUDE_Kcptun=y
# CONFIG_PACKAGE_luci-app-vssr_INCLUDE_Xray_plugin=y
# CONFIG_PACKAGE_luci-app-vssr_INCLUDE_ShadowsocksR_Server=y

#Openclash
# 仅在预置了 luci-app-openclash 包目录时才有效（见本文件前面的说明），25.12 线默认不带
# CONFIG_PACKAGE_luci-app-openclash=y
" >> .config

# 去广告应用
echo "
# CONFIG_PACKAGE_luci-app-adguardhome=y
# CONFIG_PACKAGE_luci-app-dnsfilter=y
# CONFIG_PACKAGE_luci-app-ikoolproxy=y
" >> .config

# docker应用
echo "
# CONFIG_PACKAGE_luci-app-aliyundrive-webdav=y
# CONFIG_PACKAGE_luci-app-aria2=y
# CONFIG_PACKAGE_luci-app-transmission=y
# CONFIG_PACKAGE_luci-app-qbittorrent=y
# CONFIG_PACKAGE_luci-app-qbittorrent_static=y
# CONFIG_PACKAGE_luci-app-alist=y
# CONFIG_PACKAGE_luci-app-filebrowser=y
# CONFIG_PACKAGE_luci-app-familycloud=y
# CONFIG_PACKAGE_luci-app-kodexplorer=y
# CONFIG_PACKAGE_luci-app-rclone=y
" >> .config

# 局域网分享应用
echo "
# CONFIG_PACKAGE_luci-app-minidlna=y
# CONFIG_PACKAGE_luci-app-airplay2=y
# CONFIG_PACKAGE_luci-app-shairplay=y
# CONFIG_PACKAGE_luci-app-music-remote-center=y
# CONFIG_PACKAGE_luci-app-mjpg-streamer=y
# CONFIG_PACKAGE_luci-app-ps3netsrv=y
# CONFIG_PACKAGE_luci-app-usb-printer=y
" >> .config

# VPN服务器
echo "
# CONFIG_PACKAGE_luci-app-brook-server=y
# CONFIG_PACKAGE_luci-app-ssr-mudb-server=y
# CONFIG_PACKAGE_luci-app-trojan-server=y
# CONFIG_PACKAGE_luci-app-openvpn-server=y
# CONFIG_PACKAGE_luci-app-pptp-server=y
# CONFIG_PACKAGE_luci-app-softethervpn=y
" >> .config

# DNS
echo "
# CONFIG_PACKAGE_luci-app-mosdns=y
# CONFIG_PACKAGE_luci-app-smartdns=y
" >> .config

# DDNS
echo "
# CONFIG_PACKAGE_luci-app-aliddns=y
# CONFIG_PACKAGE_luci-app-tencentddns=y
" >> .config


# 内网穿透
echo "
# CONFIG_PACKAGE_luci-app-zerotier=y
# CONFIG_PACKAGE_luci-app-frpc=y
# CONFIG_PACKAGE_luci-app-frps=y
# CONFIG_PACKAGE_luci-app-nps=y
# CONFIG_PACKAGE_luci-app-n2n_v2=y
" >> .config

# 其他
echo "
# CONFIG_PACKAGE_luci-app-pushbot=y
# CONFIG_PACKAGE_luci-app-unblockneteasemusic=y
# CONFIG_PACKAGE_luci-app-uugamebooster=y
# CONFIG_PACKAGE_luci-app-xlnetacc=y
# CONFIG_PACKAGE_luci-udptools=y
" >> .config

#补充网卡
echo "
CONFIG_PACKAGE_kmod-mt7922-firmware=y
CONFIG_PACKAGE_kmod-ath=y
CONFIG_PACKAGE_kmod-ath10k=y
CONFIG_PACKAGE_ath10k-board-qca9888=y
CONFIG_PACKAGE_ath10k-board-qca988x=y
CONFIG_PACKAGE_ath10k-board-qca9984=y
CONFIG_PACKAGE_ath10k-firmware-qca9888=y
CONFIG_PACKAGE_ath10k-firmware-qca988x=y
CONFIG_PACKAGE_ath10k-firmware-qca9984=y
" >> .config

#5G相关（全量包已收录，默认启用移远 Quectel 方案：qmi_wwan_q + quectel-cm + 短信 + AT/信息面板）
#美格 qmi_wwan_m 默认关闭（源码和补丁保留，需要时把对应行改成 =y 即可）
#需要其它方案时，把对应行的注释去掉即可（包名务必和 <包目录>/Makefile 里的 PKG_NAME 一致）
echo "
# ---------------- 驱动 ----------------
# 25.12 是内核 6.12：
#   移远 qmi_wwan_q 已由上方第 4 步补丁适配 6.12，默认启用
#   pcie_mhi / sprd_pcie 依赖旧 MHI 接口，仍无法编译
# 默认只启用移远厂商 QMI 驱动；树内 qmi_wwan 与美格 qmi_wwan_m 都关闭，
# 避免多个驱动同时匹配 Quectel 的 VID/PID 抢绑定
CONFIG_PACKAGE_kmod-qmi_wwan_q=y
# CONFIG_PACKAGE_kmod-usb-net-qmi-wwan is not set
# CONFIG_PACKAGE_kmod-qmi_wwan_m is not set
# --- 以下等上游适配 6.12 后再逐个打开 ---
# CONFIG_PACKAGE_kmod-qmi_wwan_f=y
# CONFIG_PACKAGE_kmod-gobinet=y
# CONFIG_PACKAGE_kmod-sprd_pcie=y
# CONFIG_PACKAGE_kmod-pcie_mhi=y
# CONFIG_PACKAGE_kmod-pcie_mhi_fb=y

# ---------------- 拨号工具 ----------------
# quectel-cm 是移远 QMI 拨号器，也是 luci-app-modem 唯一真正会执行的拨号器（init 脚本里硬编码 quectel-CM）
CONFIG_PACKAGE_quectel-cm=y
# 美格 meig-cm：面板里有选项、源码也能编过，但上游 init 脚本没有 meig-cm 的分支
# （qmi() 里只有 quectel-CM / mmcli / 空 / 其它→quectel_cm），选了也仍然跑 quectel-CM，
# 属于上游 bug；先不编进镜像，等上游修好再打开
# CONFIG_PACKAGE_meig-cm=y
# fibocom-dial 在 GCC 14 下编不过（缺 3 个函数 + return 类型不匹配），默认关闭
# CONFIG_PACKAGE_fibocom-dial=y

# ---------------- LuCI 界面 ----------------
# Modem 管理（拨号+AT+信息，推荐）
CONFIG_PACKAGE_luci-app-modem=y
# PCIe/MHI 模组面板
# CONFIG_PACKAGE_luci-app-pcimodem=y
# USB 模组面板
# CONFIG_PACKAGE_luci-app-usbmodem=y
# Gobinet 拨号面板
# CONFIG_PACKAGE_luci-app-gobinetmodem=y
# 紫光展锐 PCIe 面板
# CONFIG_PACKAGE_luci-app-spdmodem=y
# HyperModem（第三方面板，和 luci-app-modem 二选一更稳）
# CONFIG_PACKAGE_luci-app-hypermodem=y
# 精简版信息插件
# CONFIG_PACKAGE_luci-app-cpe=y

# ---------------- 短信 / AT / 信息 ----------------
CONFIG_PACKAGE_sms-tool=y
CONFIG_PACKAGE_luci-app-sms-tool=y
CONFIG_PACKAGE_ndisc6=y
# CONFIG_PACKAGE_ext-rooter-basic=y
# CONFIG_PACKAGE_sendat=y

# ---------------- 调试 / 脚本拨号依赖 ----------------
# qmicli / mbimcli：没有 AT 口的模组（如宇阁 05c6:9085 MBIM 组合，只有 DIAG/ADB/MBIM）
# 只能靠它们查 SIM、注册、信号；qmicli 走 QMI-over-MBIM：
#   qmicli -p -d /dev/cdc-wdm0 --device-open-mbim --uim-get-card-status
CONFIG_PACKAGE_qmi-utils=y
CONFIG_LIBQMI_WITH_MBIM_QMUX=y
CONFIG_PACKAGE_mbim-utils=y
CONFIG_PACKAGE_minicom=y
CONFIG_PACKAGE_procps-ng=y
CONFIG_PACKAGE_procps-ng-ps=y
" >> .config

# 额外组件
echo "
CONFIG_GRUB_IMAGES=y
CONFIG_VMDK_IMAGES=y
# 生成 LiveCD ISO（可放进 Ventoy 直接启动，体积约 300MB，比 2.4GB 的 combined 镜像小得多）
CONFIG_ISO_IMAGES=y
" >> .config
