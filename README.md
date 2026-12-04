# ZN-M2-OpenWRT

面向兆能 ZN M2，目标为 `qualcommax/ipq60xx/zn_m2`。两个版本都包含 PassWall、Xray、Argon、SmartDNS、AdGuard Home 以及两套 DNS 服务的 LuCI 页面。源码和软件源版本见 `sources.lock`。

| 版本 | 构建配置 |
| --- | --- |
| 精简版 `lite` | 面向 256 MB 机型，使用软件路由和较小的 ath11k 缓冲区，保留高通有线驱动和原厂 ART 校准数据读取。 |
| 完整版 `full` | 面向已扩容的机型，包含 NSS 固件、ECM 转发、ath11k 无线卸载和 EIP-197 加密驱动，以及 PPPoE、VLAN、网桥、链路聚合、组播、整形和隧道相关模块。当前源码未启用 NSS IPsec 卸载。 |

两个版本都使用 96.5 MiB `rootfs` 布局，默认管理地址为 `10.0.0.1`。双频连接、NSS 卸载和吞吐量以对应硬件的实测结果为准。

PassWall 节点可选择 Xray、VLESS、RAW（TCP）、REALITY 和 `xtls-rprx-vision`。SNI、公钥和 Short ID 填写节点提供的值。CI 用镜像内的 PassWall 生成测试配置，再用镜像内的 ARM64 Xray 运行配置检查。

## 512 MiB 内存扩容

已换装 ESMT `M15T4G16256A` 的 ZN M2 可参考 [512 MiB CDT 下载和更新说明](hardware/cdt/README.md)。实机已验证 U-Boot 识别 512 MiB，并运行带 NSS 和双频 Wi-Fi 的完整版。

## 本地构建

在 Ubuntu 24.04 或 WSL2 上使用普通用户运行。WSL2 的源码、缓存和编译目录使用 Linux 文件系统。本机的虚拟磁盘存放在 `D:\ZN-M2-ImmortalWrt\wsl`。

```bash
sudo apt-get update
xargs -r sudo apt-get install -y --no-install-recommends < ci/ubuntu-packages.txt
bash build.sh "$HOME/zn-m2-lite" /mnt/d/ZN-M2-ImmortalWrt/firmware-lite 2 lite
bash build.sh "$HOME/zn-m2-full" /mnt/d/ZN-M2-ImmortalWrt/firmware-full 2 full
```

第四个参数默认是 `lite`。每版使用自己的构建和输出目录。产物包括 `factory.ubi`、`sysupgrade.bin`、软件包清单、展开后的 `.config`、`BUILD_PROFILE`、源码锁和 `SHA256SUMS`。日志位于构建目录的 `logs/`。

## GitHub Actions

在 **Build ZN M2 ImmortalWrt** 工作流中手动选择 `lite`、`full` 或 `both`。构建相关提交会触发两个版本。产物名称带 `lite` 或 `full`，各自上传镜像和校验值，失败时上传对应版本的构建日志。设备刷写在本地完成。
