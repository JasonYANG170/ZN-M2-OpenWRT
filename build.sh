#!/usr/bin/env bash
set -euo pipefail

project=$(cd -- "$(dirname -- "$0")" && pwd)
usage='Usage: bash build.sh BUILD_DIR OUTPUT_DIR [JOBS] [lite|full]'
workspace=${1:?$usage}
output=${2:?$usage}
jobs=${3:-$(nproc)}
profile=${4:-lite}
case $profile in
    lite|full) ;;
    *) printf '%s\n' "$usage" >&2; exit 2 ;;
esac
[[ $jobs =~ ^[1-9][0-9]*$ ]] || { echo 'JOBS must be a positive integer.' >&2; exit 2; }
[[ $(id -u) != 0 ]] || { echo 'Run the build as an ordinary Linux user.' >&2; exit 2; }

mkdir -p -- "$workspace/logs" "$output"
workspace=$(cd -- "$workspace" && pwd)
output=$(cd -- "$output" && pwd)
source_dir=$workspace/source
profile_config=$project/config/zn_m2-$profile.config
profile_file=$workspace/.zn-m2-profile
if [[ -f $profile_file && $(<"$profile_file") != "$profile" ]]; then
    echo "Use a separate build directory for the $profile profile." >&2
    exit 2
fi
if [[ -f $output/BUILD_PROFILE && $(<"$output/BUILD_PROFILE") != "$profile" ]]; then
    echo "Use a separate output directory for the $profile profile." >&2
    exit 2
fi
# OpenWrt appends the exported PROFILE to its manifest and image metadata.
unset PROFILE
export LC_ALL=C.UTF-8
export DOWNLOAD_MIRROR=${DOWNLOAD_MIRROR:-https://sources.openwrt.org}
export CURL_OPTIONS=${CURL_OPTIONS:---speed-time 25 --speed-limit 512}

read -r label source_url source_rev < "$project/sources.lock"
[[ $label == source && $source_rev =~ ^[0-9a-f]{40}$ ]]

if [[ ! -d $source_dir/.git ]]; then
    git init -q "$source_dir"
    git -C "$source_dir" remote add origin "$source_url"
fi
[[ $(git -C "$source_dir" remote get-url origin) == "$source_url" ]]

if ! git -C "$source_dir" cat-file -e "$source_rev^{commit}" 2>/dev/null; then
    if [[ -n ${IMMORTALWRT_SEED:-} ]] && git -C "$source_dir" \
        -c "safe.directory=$IMMORTALWRT_SEED" fetch --depth 1 "$IMMORTALWRT_SEED" "$source_rev"; then
        :
    else
        git -C "$source_dir" fetch --depth 1 origin "$source_rev"
    fi
fi

cd -- "$source_dir"
if [[ $(git rev-parse --verify HEAD 2>/dev/null || true) != "$source_rev" ]]; then
    git switch --detach "$source_rev"
fi
routing_patch=$project/patches/zn-m2-software-routing.patch
rings_patch=990-zn-m2-ath11k-small-rings.patch
if [[ $profile == full ]] &&
    { git apply --reverse --check "$routing_patch" 2>/dev/null ||
      [[ -f package/kernel/mac80211/patches/ath11k/$rings_patch ]]; }; then
    echo 'The existing source tree is configured for lite. Use a separate build directory for full.' >&2
    exit 2
fi
printf '%s\n' "$profile" > "$profile_file"

patches=("$project/patches/host-ninja-jobserver.patch")
if [[ $profile == lite ]]; then
    patches+=("$routing_patch")
    install -m 644 "$project/patches/$rings_patch" "package/kernel/mac80211/patches/ath11k/$rings_patch"
    install -Dm644 "$project/files/etc/sysctl.d/97-zn-m2-memory.conf" files/etc/sysctl.d/97-zn-m2-memory.conf
fi
for patch in "${patches[@]}"; do
    if ! git apply --reverse --check "$patch" 2>/dev/null; then
        git apply --check "$patch"
        git apply "$patch"
    fi
done
install -Dm755 "$project/files/etc/uci-defaults/95-zn-m2-local-defaults" files/etc/uci-defaults/95-zn-m2-local-defaults

awk '$1 != "source" && NF == 3 {print "src-git " $1 " " $2 "^" $3}' "$project/sources.lock" > feeds.conf
./scripts/feeds update -a 2>&1 | tee "$workspace/logs/feeds-update.log"
while read -r label url rev; do
    if [[ $label != source ]]; then
        [[ $(git -C "feeds/$label" rev-parse HEAD) == "$rev" ]]
    fi
done < "$project/sources.lock"
./scripts/feeds install -a 2>&1 | tee "$workspace/logs/feeds-install.log"
# The pinned LuCI fwknopd application has a Kconfig dependency loop.
if [[ -L package/feeds/luci/luci-app-fwknopd ]]; then
    ./scripts/feeds uninstall luci-app-fwknopd 2>&1 | tee -a "$workspace/logs/feeds-install.log"
fi

cat "$project/config/zn_m2.config" "$profile_config" > .config
make defconfig 2>&1 | tee "$workspace/logs/defconfig.log"
required_config=(TARGET_qualcommax_ipq60xx_DEVICE_zn_m2 PACKAGE_luci-theme-argon
    PACKAGE_luci-app-passwall PACKAGE_luci-app-passwall_INCLUDE_Xray PACKAGE_xray-core PACKAGE_smartdns PACKAGE_luci-app-smartdns
    PACKAGE_adguardhome PACKAGE_luci-app-adguardhome PACKAGE_kmod-ath11k-ahb
    PACKAGE_ath11k-firmware-ipq6018-ddwrt PACKAGE_ipq-wifi-zn_m2 PACKAGE_kmod-qca-nss-dp)
for option in "${required_config[@]}"; do
    grep -Fxq "CONFIG_$option=y" .config || { echo "Missing build option $option" >&2; exit 1; }
done
if [[ $profile == full ]]; then
    while IFS= read -r option; do
        grep -Fxq "$option" .config || { echo "Missing full profile option $option" >&2; exit 1; }
    done < "$profile_config"
elif grep -Eq '^CONFIG_(ATH11K_NSS_SUPPORT|PACKAGE_(nss-(eip-)?firmware|kmod-qca-mcs|kmod-qca-nss-(drv[^=]*|ecm|crypto)))=[ym]$' .config; then
    echo 'The lite profile requires the software network path.' >&2
    exit 1
fi
cp .config "$workspace/logs/resolved.config"

if [[ ${PREPARE_ONLY:-0} == 1 ]]; then
    exit 0
fi

make -j "$jobs" download 2>&1 | tee "$workspace/logs/download.log"

# Build CMake against the headers and libraries from the same host staging tree.
host="$source_dir/staging_dir/host"
cmake_options=("-DZSTD_INCLUDE_DIR=$host/include" "-DZSTD_LIBRARY=$host/lib/libzstd.a"
    "-DBUILD_TESTING=OFF" "-DOPENSSL_INCLUDE_DIR=$host/include"
    "-DOPENSSL_SSL_LIBRARY=$host/lib/libssl.a" "-DOPENSSL_CRYPTO_LIBRARY=$host/lib/libcrypto.a")
make -j "$jobs" V=s tools/cmake/compile "CMAKE_HOST_OPTIONS=${cmake_options[*]}" 2>&1 |
    tee "$workspace/logs/cmake.log"

make -j "$jobs" V=s 2>&1 | tee "$workspace/logs/build.log"

target=bin/targets/qualcommax/ipq60xx
shopt -s nullglob
factory=("$target"/*zn_m2-squashfs-factory.ubi)
upgrade=("$target"/*zn_m2-squashfs-sysupgrade.bin)
manifest=("$target"/*zn_m2.manifest)
if [[ ${#manifest[@]} == 0 ]]; then
    manifest=("$target"/*qualcommax-ipq60xx.manifest)
fi
if [[ ${#factory[@]} != 1 || ${#upgrade[@]} != 1 || ${#manifest[@]} != 1 ]]; then
    printf 'Expected one ZN M2 factory image, sysupgrade image and manifest in %s. Found %s, %s and %s.\n' \
        "$target" "${#factory[@]}" "${#upgrade[@]}" "${#manifest[@]}" >&2
    printf 'Target output: %s\n' "$target"/* >&2
    exit 1
fi
roots=(build_dir/target-*/root-qualcommax)
if [[ ${#roots[@]} != 1 ]]; then
    printf 'Expected one qualcommax root filesystem. Found %s.\n' "${#roots[@]}" >&2
    exit 1
fi
rootfs="$source_dir/${roots[0]}"
passwall_config=$workspace/logs/xray-reality-vision-test.json
lua5.1 "$project/ci/verify-passwall.lua" "$rootfs/usr/lib/lua/luci/passwall/util_xray.lua" > "$passwall_config"
qemu-aarch64-static -L "$rootfs" "$rootfs/usr/bin/xray" run -test -config "$passwall_config" 2>&1 |
    tee "$workspace/logs/xray-reality-vision-test.log"
python3 "$project/ci/verify-image.py" "${factory[0]}" "${manifest[0]}" "$profile"
cp -- "${factory[0]}" "${upgrade[0]}" "${manifest[0]}" .config "$project/sources.lock" "$output/"
printf '%s\n' "$profile" > "$output/BUILD_PROFILE"
(
    cd -- "$output"
    sha256sum -- "${factory[0]##*/}" "${upgrade[0]##*/}" "${manifest[0]##*/}" .config sources.lock BUILD_PROFILE > SHA256SUMS
    sha256sum -c SHA256SUMS
)
