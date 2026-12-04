# ZN-M2-OpenWRT

面向兆能 ZN M2，目标为 `qualcommax/ipq60xx/zn_m2`。镜像包括 PassWall 和 Xray、Argon、SmartDNS、AdGuard Home 以及两套 DNS 服务的 LuCI 页面。源码基线和软件源提交见 `sources.lock`。

本配置适用于本机的 96.5 MiB `rootfs` 分区。针对 256 MB 内存，构建使用软件路由和较小的 ath11k 缓冲区，保留有线驱动和原厂 ART 校准数据读取。管理地址默认是 `10.0.0.1`。Wi-Fi 能力以设备启动后实际识别并连接两个频段的结果为准。

## 本地构建

在 Ubuntu 24.04 或 WSL2 上使用普通用户运行。WSL2 的源码、缓存和编译目录使用 Linux 文件系统。本机的虚拟磁盘存放在 `D:\ZN-M2-ImmortalWrt\wsl`。

```bash
sudo apt-get update
xargs -r sudo apt-get install -y --no-install-recommends < ci/ubuntu-packages.txt
bash build.sh "$HOME/zn-m2" /mnt/d/ZN-M2-ImmortalWrt/firmware 2
```

构建脚本生成 `factory.ubi`、`sysupgrade.bin`、软件包清单、展开后的 `.config`、源码锁和 `SHA256SUMS`。日志在构建目录内的 `logs/`。

## GitHub Actions

把本目录作为仓库根目录，使用 Actions 中的 **Build ZN M2 ImmortalWrt** 工作流。可以手动触发，也可以提交构建相关文件到 `main` 或 `master`。工作流调用本地使用的同一脚本并上传固件，失败时上传构建日志。设备刷写在本地完成。
