#!/bin/bash
set -euo pipefail

# 自动生成：OpenWrt Airoha 补丁部署脚本
# 用法：先安装 feeds，再执行 ../patch-25.12/patch.sh，或显式传入源码根目录

# 获取脚本所在绝对路径，避免相对路径错误
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PROJECT_ROOT="${1:-$(dirname "$SCRIPT_DIR")}"

if [ ! -d "$PROJECT_ROOT/package" ] || [ ! -d "$PROJECT_ROOT/target/linux" ]; then
    echo "错误：目标目录不是完整的 ImmortalWrt 源码树：$PROJECT_ROOT" >&2
    exit 2
fi
if ! grep -Fqx 'KERNEL_PATCHVER:=6.12' "$PROJECT_ROOT/target/linux/airoha/Makefile"; then
    echo "错误：patch-25.12 仅支持 Linux 6.12 源码树。" >&2
    exit 3
fi

# 关键防呆：OpenWrt 的 include/quilt.mk 使用 `PATCH_DIR?=$(CURDIR)/patches`，
# `?=` 对已存在的环境变量不会覆盖。CI 若把 PATCH_DIR 导出为环境变量，
# 所有 host 工具与 package 的 patches/ 目录都会指向不存在的路径，
# 补丁被静默跳过，表现为 tools/lzma 找不到 lzma_alone、elfutils 找不到
# libgnu.a、erofs-utils 缺少 m4 目录等毫无关联的怪问题。
if [ -n "${PATCH_DIR:-}" ] || [ -n "${HOST_PATCH_DIR:-}" ] || [ -n "${FILES_DIR:-}" ]; then
    echo "错误：检测到会污染 OpenWrt 构建的环境变量：" >&2
    echo "  PATCH_DIR=${PATCH_DIR:-<未设置>} HOST_PATCH_DIR=${HOST_PATCH_DIR:-<未设置>} FILES_DIR=${FILES_DIR:-<未设置>}" >&2
    echo "它们会覆盖 quilt.mk 的默认值，导致所有源码补丁被静默跳过。" >&2
    echo "请重命名 CI 工作流中的同名 env（现已改用 DEVICE_PATCH_DIR）。" >&2
    exit 4
fi

echo "正在部署补丁到源码目录：$PROJECT_ROOT"
echo "========================================"

# Ninja 1.13.2 的原始 configure.py 不支持 --no-rebuild。官方源码补丁未生效时，
# 该参数会让 host ninja 在配置阶段直接退出；移除它只会多执行一次自举重编译。
NINJA_MAKEFILE="$PROJECT_ROOT/tools/ninja/Makefile"
NINJA_BUILD_FIX="$SCRIPT_DIR/patches/openwrt/001-tools-ninja-drop-no-rebuild.patch"
if [ -f "$NINJA_MAKEFILE" ] && \
   grep -Fqx 'PKG_VERSION:=1.13.2' "$NINJA_MAKEFILE" && \
   grep -Fq -- '--no-rebuild' "$NINJA_MAKEFILE"; then
    patch --batch --forward -p1 -d "$PROJECT_ROOT" < "$NINJA_BUILD_FIX"
fi
if [ -f "$NINJA_MAKEFILE" ] && \
   grep -Fqx 'PKG_VERSION:=1.13.2' "$NINJA_MAKEFILE" && \
   grep -Fq -- '--no-rebuild' "$NINJA_MAKEFILE"; then
    echo "错误：Ninja 1.13.2 构建兼容补丁未生效。" >&2
    exit 1
fi

LIBTOOL_MAKEFILE="$PROJECT_ROOT/tools/libtool/Makefile"
LIBTOOL_BUILD_FIX="$SCRIPT_DIR/patches/openwrt/002-tools-libtool-preserve-configured-makefile.patch"
if [ -f "$LIBTOOL_MAKEFILE" ] && \
   grep -Fqx 'PKG_VERSION:=2.5.4' "$LIBTOOL_MAKEFILE" && \
   sed -n '/^define Host\/Configure$/,/^endef$/p' "$LIBTOOL_MAKEFILE" | \
       grep -Fq '$(call Host/Uninstall)'; then
    patch --batch --forward -p1 -d "$PROJECT_ROOT" < "$LIBTOOL_BUILD_FIX"
fi
if [ -f "$LIBTOOL_MAKEFILE" ] && \
   grep -Fqx 'PKG_VERSION:=2.5.4' "$LIBTOOL_MAKEFILE" && \
   sed -n '/^define Host\/Configure$/,/^endef$/p' "$LIBTOOL_MAKEFILE" | \
       grep -Fq '$(call Host/Uninstall)'; then
    echo "错误：libtool 2.5.4 构建兼容补丁未生效。" >&2
    exit 1
fi

# OpenWrt 的 SHELL 可能是带参数的 "/usr/bin/env bash"。libtool 2.5.4 会在
# 生成规则中把 CONFIG_SHELL 单引号包裹，导致它被当成一个不存在的可执行路径。
LIBTOOL_SHELL_FIX="$SCRIPT_DIR/patches/openwrt/003-tools-libtool-use-single-path-config-shell.patch"
if [ -f "$LIBTOOL_MAKEFILE" ] && \
   grep -Fqx 'PKG_VERSION:=2.5.4' "$LIBTOOL_MAKEFILE" && \
   ! grep -Fq 'CONFIG_SHELL="/bin/bash"' "$LIBTOOL_MAKEFILE"; then
    patch --batch --forward -p1 -d "$PROJECT_ROOT" < "$LIBTOOL_SHELL_FIX"
fi
if [ -f "$LIBTOOL_MAKEFILE" ] && \
   grep -Fqx 'PKG_VERSION:=2.5.4' "$LIBTOOL_MAKEFILE" && \
   ! grep -Fq 'CONFIG_SHELL="/bin/bash"' "$LIBTOOL_MAKEFILE"; then
    echo "错误：libtool 2.5.4 CONFIG_SHELL 兼容补丁未生效。" >&2
    exit 1
fi

DOSFSTOOLS_MAKEFILE="$PROJECT_ROOT/tools/dosfstools/Makefile"
DOSFSTOOLS_BUILD_FIX="$SCRIPT_DIR/patches/openwrt/005-tools-dosfstools-skip-missing-m4-dir.patch"
if [ -f "$DOSFSTOOLS_MAKEFILE" ] && \
   grep -Fqx 'PKG_VERSION:=4.2' "$DOSFSTOOLS_MAKEFILE" && \
   ! grep -Fqx 'HOST_MACRO_PATHS:=' "$DOSFSTOOLS_MAKEFILE"; then
    patch --batch --forward -p1 -d "$PROJECT_ROOT" < "$DOSFSTOOLS_BUILD_FIX"
fi
if [ -f "$DOSFSTOOLS_MAKEFILE" ] && \
   grep -Fqx 'PKG_VERSION:=4.2' "$DOSFSTOOLS_MAKEFILE" && \
   ! grep -Fqx 'HOST_MACRO_PATHS:=' "$DOSFSTOOLS_MAKEFILE"; then
    echo "错误：dosfstools 4.2 autoreconf 兼容补丁未生效。" >&2
    exit 1
fi

# util-linux 的 host 构建只需要 hexdump 和 libuuid。禁用未使用的 ncurses，
# 避免 Meson 通过隔离的 host pkg-config 查询系统 ncurses 时配置失败。
UTIL_LINUX_MAKEFILE="$PROJECT_ROOT/tools/util-linux/Makefile"
UTIL_LINUX_BUILD_FIX="$SCRIPT_DIR/patches/openwrt/006-tools-util-linux-disable-unused-ncurses.patch"
if [ -f "$UTIL_LINUX_MAKEFILE" ] && \
   grep -Fqx 'PKG_VERSION:=2.41.5' "$UTIL_LINUX_MAKEFILE" && \
   grep -Fqx $'\t-Dncurses=enabled \\' "$UTIL_LINUX_MAKEFILE"; then
    patch --batch --forward -p1 -d "$PROJECT_ROOT" < "$UTIL_LINUX_BUILD_FIX"
fi
if [ -f "$UTIL_LINUX_MAKEFILE" ] && \
   grep -Fqx 'PKG_VERSION:=2.41.5' "$UTIL_LINUX_MAKEFILE" && \
   ! grep -Fqx $'\t-Dncurses=disabled \\' "$UTIL_LINUX_MAKEFILE"; then
    echo "错误：util-linux 2.41.5 ncurses 兼容补丁未生效。" >&2
    exit 1
fi

# gnulib 要求 Autoconf 2.64；失败被忽略后，maintainer-clean 会删掉 elfutils 的 Makefile。
ELFUTILS_MAKEFILE="$PROJECT_ROOT/tools/elfutils/Makefile"
ELFUTILS_BUILD_FIX="$SCRIPT_DIR/patches/openwrt/007-elfutils-require-autoconf-2.64.patch"
ELFUTILS_SOURCE_PATCH="$PROJECT_ROOT/tools/elfutils/patches/999-require-autoconf-2.64.patch"
if [ -f "$ELFUTILS_MAKEFILE" ] && \
   grep -Fqx 'PKG_VERSION:=0.192' "$ELFUTILS_MAKEFILE"; then
    if [ ! -e "$ELFUTILS_SOURCE_PATCH" ]; then
        cp "$ELFUTILS_BUILD_FIX" "$ELFUTILS_SOURCE_PATCH"
    fi
    if ! cmp -s "$ELFUTILS_BUILD_FIX" "$ELFUTILS_SOURCE_PATCH"; then
        echo "错误：elfutils 0.192 Autoconf 兼容补丁未生效。" >&2
        exit 1
    fi
fi

# 上游 Host/Configure 在 configure 之后调用 Host/Uninstall，而 Host/Uninstall 会
# 执行 maintainer-clean，删掉刚生成的 Makefile。
# 另外 configure 若选择 gnulib 自带 argp，链接 elflint 时会引用
# libgnu/.libs/libgnu.a；但 libgnu 不在顶层 Makefile 的 SUBDIRS 中，
# 没有任何规则去构建它，导致 CI 报 cannot find libgnu.a。
# 处理：去掉 Host/Configure 里的 Uninstall 调用，并在 configure 之后直接
# 先编译一次 libgnu，确保 libgnu.a 在链接 elflint 之前已经存在。
ELFUTILS_NOUNINSTALL_FIX="$SCRIPT_DIR/patches/openwrt/008-tools-elfutils-fix-host-configure.patch"
has_elfutils_uninstall_call() {
    [ -f "$ELFUTILS_MAKEFILE" ] || return 1
    awk '
        /^define Host\/Configure$/ { inblock=1; next }
        inblock && /^endef$/ { inblock=0 }
        inblock && /\$\(call Host\/Uninstall\)/ { found=1 }
        END { exit(found ? 0 : 1) }
    ' "$ELFUTILS_MAKEFILE"
}
has_elfutils_libgnu_fix() {
    [ -f "$ELFUTILS_MAKEFILE" ] && \
        grep -Fq '$(MAKE) -C $(HOST_BUILD_DIR)/libgnu' "$ELFUTILS_MAKEFILE"
}
if [ -f "$ELFUTILS_MAKEFILE" ] && \
   grep -Fqx 'PKG_VERSION:=0.192' "$ELFUTILS_MAKEFILE" && \
   { has_elfutils_uninstall_call || ! has_elfutils_libgnu_fix; }; then
    patch --batch --forward -p1 -d "$PROJECT_ROOT" < "$ELFUTILS_NOUNINSTALL_FIX"
fi
if [ -f "$ELFUTILS_MAKEFILE" ] && \
   grep -Fqx 'PKG_VERSION:=0.192' "$ELFUTILS_MAKEFILE" && \
   { has_elfutils_uninstall_call || ! has_elfutils_libgnu_fix; }; then
    echo "错误：elfutils 构建补丁未生效。" >&2
    exit 1
fi

# 本配置未启用 CONFIG_DWARVES，host elfutils 只被 dwarves 依赖，不参与固件构建。
# 其 0.192 在新环境下会因 libgnu.a 构建缺陷失败，直接从 host 工具列表移除。
TOOLS_MK="$PROJECT_ROOT/tools/Makefile"
DROP_HOST_ELFUTILS_FIX="$SCRIPT_DIR/patches/openwrt/009-tools-drop-host-elfutils.patch"
if [ -f "$TOOLS_MK" ] && grep -Fqx 'tools-y += elfutils' "$TOOLS_MK"; then
    patch --batch --forward -p1 -d "$PROJECT_ROOT" < "$DROP_HOST_ELFUTILS_FIX"
fi
if [ -f "$TOOLS_MK" ] && grep -Fqx 'tools-y += elfutils' "$TOOLS_MK"; then
    echo "错误：host elfutils 移除补丁未生效。" >&2
    exit 1
fi

# erofs-utils 1.8.10 的源码包不带 m4 目录，而 configure.ac 声明了
# AC_CONFIG_MACRO_DIR([m4])，autoreconf 的 aclocal -I m4 会直接失败。
EROFS_MK="$PROJECT_ROOT/tools/erofs-utils/Makefile"
EROFS_M4_FIX="$SCRIPT_DIR/patches/openwrt/010-tools-erofs-utils-create-m4.patch"
if [ -f "$EROFS_MK" ] && ! grep -Fq '$(HOST_BUILD_DIR)/m4' "$EROFS_MK"; then
    patch --batch --forward -p1 -d "$PROJECT_ROOT" < "$EROFS_M4_FIX"
fi
if [ -f "$EROFS_MK" ] && ! grep -Fq '$(HOST_BUILD_DIR)/m4' "$EROFS_MK"; then
    echo "错误：erofs-utils 创建 m4 目录的补丁未生效。" >&2
    exit 1
fi

# CI 上出现过 lzma 的 .built 戳记已生成、但 lzma_alone 二进制缺失的情况，
# 导致 Host/Install 直接失败。安装前补一次存在性检查并现场重编。
LZMA_MK="$PROJECT_ROOT/tools/lzma/Makefile"
LZMA_INSTALL_FIX="$SCRIPT_DIR/patches/openwrt/011-tools-lzma-rebuild-on-install.patch"
if [ -f "$LZMA_MK" ] && ! grep -Fq 'lzma_alone ] ||' "$LZMA_MK"; then
    patch --batch --forward -p1 -d "$PROJECT_ROOT" < "$LZMA_INSTALL_FIX"
fi
if [ -f "$LZMA_MK" ] && ! grep -Fq 'lzma_alone ] ||' "$LZMA_MK"; then
    echo "错误：lzma 安装前重编补丁未生效。" >&2
    exit 1
fi

GOLANG_PACKAGE_MK="$PROJECT_ROOT/feeds/packages/lang/golang/golang-package.mk"
GOLANG_BUILD_FIX="$SCRIPT_DIR/patches/openwrt/004-golang-disable-vcs-stamping.patch"
if [ ! -f "$GOLANG_PACKAGE_MK" ]; then
    echo "错误：未找到 golang-package.mk，请先安装 feeds。" >&2
    exit 1
fi
if ! grep -Fqx $'\tGOFLAGS=-buildvcs=false \\' "$GOLANG_PACKAGE_MK"; then
    patch --batch --forward -p1 -d "$PROJECT_ROOT/feeds/packages" < "$GOLANG_BUILD_FIX"
fi
if ! grep -Fqx $'\tGOFLAGS=-buildvcs=false \\' "$GOLANG_PACKAGE_MK"; then
    echo "错误：Go 1.26 VCS stamping 兼容补丁未生效。" >&2
    exit 1
fi

# 1. 删除废弃的旧文件
rm -f "$PROJECT_ROOT/target/linux/airoha/patches-6.12/910-02-v7.0-net-airoha-npu-Add-the-capability-to-read-firmware-n.patch"

# 2. 复制所有修改/新增文件
cp "$SCRIPT_DIR/feeds.conf.default" "$PROJECT_ROOT/feeds.conf.default"
mkdir -p "$PROJECT_ROOT/package/boot/uboot-tools/uboot-envtools/files"
cp "$SCRIPT_DIR/package/boot/uboot-tools/uboot-envtools/files/mediatek_filogic" "$PROJECT_ROOT/package/boot/uboot-tools/uboot-envtools/files/mediatek_filogic"
mkdir -p "$PROJECT_ROOT/package/kernel/linux/files"
cp "$SCRIPT_DIR/package/kernel/linux/files/sysctl-nf-conntrack.conf" "$PROJECT_ROOT/package/kernel/linux/files/sysctl-nf-conntrack.conf"
mkdir -p "$PROJECT_ROOT/package/kernel/linux/modules"
cp "$SCRIPT_DIR/package/kernel/linux/modules/netdevices.mk" "$PROJECT_ROOT/package/kernel/linux/modules/netdevices.mk"
mkdir -p "$PROJECT_ROOT/package/base-files/files/etc/uci-defaults"
cp "$SCRIPT_DIR/package/base-files/files/etc/uci-defaults/99-tailscale-safe-defaults" "$PROJECT_ROOT/package/base-files/files/etc/uci-defaults/99-tailscale-safe-defaults"
mkdir -p "$PROJECT_ROOT/package/base-files/files/etc/init.d"
cp "$SCRIPT_DIR/package/base-files/files/etc/init.d/tailscale-safe-guard" "$PROJECT_ROOT/package/base-files/files/etc/init.d/tailscale-safe-guard"
mkdir -p "$PROJECT_ROOT/target/linux/airoha/an7581/base-files/etc/board.d"
cp "$SCRIPT_DIR/target/linux/airoha/an7581/base-files/etc/board.d/02_network" "$PROJECT_ROOT/target/linux/airoha/an7581/base-files/etc/board.d/02_network"
cp "$SCRIPT_DIR/target/linux/airoha/an7581/base-files/etc/board.d/01_leds" "$PROJECT_ROOT/target/linux/airoha/an7581/base-files/etc/board.d/01_leds"
mkdir -p "$PROJECT_ROOT/target/linux/airoha/an7581/base-files/lib/upgrade"
cp "$SCRIPT_DIR/target/linux/airoha/an7581/base-files/lib/upgrade/platform.sh" "$PROJECT_ROOT/target/linux/airoha/an7581/base-files/lib/upgrade/platform.sh"
mkdir -p "$PROJECT_ROOT/target/linux/airoha/an7581"
cp "$SCRIPT_DIR/target/linux/airoha/an7581/config-6.12" "$PROJECT_ROOT/target/linux/airoha/an7581/config-6.12"
mkdir -p "$PROJECT_ROOT/target/linux/airoha/an7581"
cp "$SCRIPT_DIR/target/linux/airoha/an7581/target.mk" "$PROJECT_ROOT/target/linux/airoha/an7581/target.mk"
mkdir -p "$PROJECT_ROOT/target/linux/airoha/dts"
cp "$SCRIPT_DIR/target/linux/airoha/dts/an7581.dtsi" "$PROJECT_ROOT/target/linux/airoha/dts/an7581.dtsi"
cp "$SCRIPT_DIR/target/linux/airoha/dts/an7581-npu-mt7996.dtsi" "$PROJECT_ROOT/target/linux/airoha/dts/an7581-npu-mt7996.dtsi"
mkdir -p "$PROJECT_ROOT/target/linux/airoha/image"
cp "$SCRIPT_DIR/target/linux/airoha/image/an7581.mk" "$PROJECT_ROOT/target/linux/airoha/image/an7581.mk"
mkdir -p "$PROJECT_ROOT/target/linux/airoha/patches-6.12"
cp "$SCRIPT_DIR/target/linux/airoha/patches-6.12/039-v6.14-cpufreq-airoha-Add-EN7581-CPUFreq-SMCCC-driver.patch" "$PROJECT_ROOT/target/linux/airoha/patches-6.12/039-v6.14-cpufreq-airoha-Add-EN7581-CPUFreq-SMCCC-driver.patch"
mkdir -p "$PROJECT_ROOT/target/linux/airoha/patches-6.12"
cp "$SCRIPT_DIR/target/linux/airoha/patches-6.12/040-v6.14-pmdomain-airoha-Add-Airoha-CPU-PM-Domain-support.patch" "$PROJECT_ROOT/target/linux/airoha/patches-6.12/040-v6.14-pmdomain-airoha-Add-Airoha-CPU-PM-Domain-support.patch"
mkdir -p "$PROJECT_ROOT/target/linux/generic/hack-6.12"
cp "$SCRIPT_DIR/target/linux/generic/hack-6.12/400-mtd-spinand-Support-fmsh.patch" "$PROJECT_ROOT/target/linux/generic/hack-6.12/400-mtd-spinand-Support-fmsh.patch"
mkdir -p "$PROJECT_ROOT/target/linux/generic/pending-6.12"
cp "$SCRIPT_DIR/target/linux/generic/pending-6.12/487-mtd-spinand-Add-support-for-Etron-EM73D044VCx.patch" "$PROJECT_ROOT/target/linux/generic/pending-6.12/487-mtd-spinand-Add-support-for-Etron-EM73D044VCx.patch"
mkdir -p "$PROJECT_ROOT/package/base-files/files/etc/uci-defaults"
cp "$SCRIPT_DIR/package/base-files/files/etc/uci-defaults/99_fix-airoha-mac" "$PROJECT_ROOT/package/base-files/files/etc/uci-defaults/99_fix-airoha-mac"
cp "$SCRIPT_DIR/package/base-files/files/etc/uci-defaults/99-set-luci-lang-zh-cn" "$PROJECT_ROOT/package/base-files/files/etc/uci-defaults/99-set-luci-lang-zh-cn"
cp "$SCRIPT_DIR/package/base-files/files/etc/uci-defaults/99-set-luci-theme-argon" "$PROJECT_ROOT/package/base-files/files/etc/uci-defaults/99-set-luci-theme-argon"
mkdir -p "$PROJECT_ROOT/package"
mkdir -p "$PROJECT_ROOT/package/luci-app-airoha-npu"
cp -r "$SCRIPT_DIR/package/luci-app-airoha-npu/." "$PROJECT_ROOT/package/luci-app-airoha-npu/"
mkdir -p "$PROJECT_ROOT/target/linux/airoha/dts"
cp "$SCRIPT_DIR/target/linux/airoha/dts/an7581-bell_xg-040g-md.dts" "$PROJECT_ROOT/target/linux/airoha/dts/an7581-bell_xg-040g-md.dts"
mkdir -p "$PROJECT_ROOT/target/linux/airoha/patches-6.12"
cp "$SCRIPT_DIR/target/linux/airoha/patches-6.12/117-03-airoha_npu_eagle_add_ser.patch" "$PROJECT_ROOT/target/linux/airoha/patches-6.12/117-03-airoha_npu_eagle_add_ser.patch"
mkdir -p "$PROJECT_ROOT/target/linux/airoha/patches-6.12"
cp "$SCRIPT_DIR/target/linux/airoha/patches-6.12/620-net-pcs-airoha-fix-USXGMII-rate-adaptation-on-speed.patch" "$PROJECT_ROOT/target/linux/airoha/patches-6.12/620-net-pcs-airoha-fix-USXGMII-rate-adaptation-on-speed.patch"
mkdir -p "$PROJECT_ROOT/target/linux/airoha/patches-6.12"
cp "$SCRIPT_DIR/target/linux/airoha/patches-6.12/621-net-pcs-airoha-AN7581-add-global-digital-reset-for.patch" "$PROJECT_ROOT/target/linux/airoha/patches-6.12/621-net-pcs-airoha-AN7581-add-global-digital-reset-for.patch"
mkdir -p "$PROJECT_ROOT/target/linux/airoha/patches-6.12"
cp "$SCRIPT_DIR/target/linux/airoha/patches-6.12/910-02-usb-pcie.patch" "$PROJECT_ROOT/target/linux/airoha/patches-6.12/910-02-usb-pcie.patch"
mkdir -p "$PROJECT_ROOT/target/linux/airoha/patches-6.12"
cp "$SCRIPT_DIR/target/linux/airoha/patches-6.12/999-dsa-01-add-mt7531-netlink-support.patch" "$PROJECT_ROOT/target/linux/airoha/patches-6.12/999-dsa-01-add-mt7531-netlink-support.patch"
mkdir -p "$PROJECT_ROOT/target/linux/airoha/patches-6.12"
cp "$SCRIPT_DIR/target/linux/airoha/patches-6.12/630-net-airoha-fix-tx-frag-loop.patch" "$PROJECT_ROOT/target/linux/airoha/patches-6.12/630-net-airoha-fix-tx-frag-loop.patch"
mkdir -p "$PROJECT_ROOT/target/linux/generic/backport-6.12"
cp "$SCRIPT_DIR/target/linux/generic/backport-6.12/430-v6.14-mtd-spinand-Introduce-a-way-to-avoid-raw-access.patch" "$PROJECT_ROOT/target/linux/generic/backport-6.12/430-v6.14-mtd-spinand-Introduce-a-way-to-avoid-raw-access.patch"
mkdir -p "$PROJECT_ROOT/target/linux/generic/backport-6.12"
cp "$SCRIPT_DIR/target/linux/generic/backport-6.12/431-v6.14-mtd-spinand-Add-support-for-SkyHigh-S35ML-3-family.patch" "$PROJECT_ROOT/target/linux/generic/backport-6.12/431-v6.14-mtd-spinand-Add-support-for-SkyHigh-S35ML-3-family.patch"
mkdir -p "$PROJECT_ROOT/target/linux/generic/pending-6.12"
cp "$SCRIPT_DIR/target/linux/generic/pending-6.12/600-mtd-spinand-add-skyhigh-robust-read-workaround.patch" "$PROJECT_ROOT/target/linux/generic/pending-6.12/600-mtd-spinand-add-skyhigh-robust-read-workaround.patch"
mkdir -p "$PROJECT_ROOT/target/linux/generic/pending-6.12"
cp "$SCRIPT_DIR/target/linux/generic/pending-6.12/675-01-net-export-__dev_fill_forward_path-and-br_fdb_find_rcu.patch" "$PROJECT_ROOT/target/linux/generic/pending-6.12/675-01-net-export-__dev_fill_forward_path-and-br_fdb_find_rcu.patch"
mkdir -p "$PROJECT_ROOT/target/linux/generic/pending-6.12"
cp "$SCRIPT_DIR/target/linux/generic/pending-6.12/675-02-nft_flow_offload-add-bridging-support.patch" "$PROJECT_ROOT/target/linux/generic/pending-6.12/675-02-nft_flow_offload-add-bridging-support.patch"
mkdir -p "$PROJECT_ROOT/target/linux/generic/pending-6.12"
cp "$SCRIPT_DIR/target/linux/generic/pending-6.12/675-04-nft_flow_offload-add-vlan-passthrough-support.patch" "$PROJECT_ROOT/target/linux/generic/pending-6.12/675-04-nft_flow_offload-add-vlan-passthrough-support.patch"

TAILSCALE_RPC="$PROJECT_ROOT/feeds/luci/applications/luci-app-tailscale-community/root/usr/share/rpcd/ucode/tailscale.uc"
TAILSCALE_PATCH="$SCRIPT_DIR/patches/luci/001-tailscale-safe-settings.patch"
if [ ! -f "$TAILSCALE_RPC" ]; then
    echo "错误：未找到 openwrt-25.12 分支的 Tailscale LuCI RPC，请先安装 feeds。" >&2
    exit 1
fi
if ! grep -Fq 'Accept Routes is disabled on this firmware' "$TAILSCALE_RPC"; then
    patch --batch --forward -p1 -d "$PROJECT_ROOT/feeds/luci" < "$TAILSCALE_PATCH"
fi
if ! grep -Fq 'Only nftables firewall mode is supported on this firmware' "$TAILSCALE_RPC" || \
   ! grep -Fq 'Accept Routes is disabled on this firmware' "$TAILSCALE_RPC"; then
    echo "错误：Tailscale 25.12 安全校验补丁未生效。" >&2
    exit 1
fi

echo "========================================"
# 关键：OpenWrt 依靠 mtime 判断 target 元数据是否需要重新扫描。
#   include/scan.mk:  tmp/info/.targetinfo-<board> 依赖 target/linux/<board>/image/*.mk
#   include/toplevel.mk: [ tmp/.config-target.in -nt tmp/.targetinfo ]
# CI 的顺序是 feeds update/install（此时已生成扫描戳记）→ patch.sh → make defconfig。
# 如果这里覆盖文件时保留了旧的 mtime（cp -a），defconfig 会判定"无变化"而跳过重扫，
# tmp/.targetinfo 中就缺少本仓库新增的设备定义，
# CONFIG_TARGET_airoha_an7581_DEVICE_bell_xg-040g-md 会被丢弃，
# 最终回退到默认的 airoha_an7581-evb，产出错误型号的固件。
# 因此上面所有复制都改用不保留时间戳的 cp，这里再强制刷新一次 airoha target。
find "$PROJECT_ROOT/target/linux/airoha" -type f -exec touch {} + 2>/dev/null || true

echo "✅ 补丁部署完成！请重新编译源码。"
