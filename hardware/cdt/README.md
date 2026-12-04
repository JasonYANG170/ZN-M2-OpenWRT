# ZN M2 的 512 MiB CDT

适用于已换装单颗 ESMT `M15T4G16256A` DDR3L 的兆能 ZN M2。该颗粒为 4 Gbit（256M × 16），单颗容量是 512 MiB。原厂 256 MiB 机型和其他容量的机型应使用对应的 CDT。[ESMT 规格](https://www.esmt.com.tw/cn/product/item/M15T4G16256A-2S)

[下载 zn-m2-board-cdt-512MiB.bin](./zn-m2-board-cdt-512MiB.bin)

| 校验项 | 值 |
| --- | --- |
| 文件长度 | 548 字节 |
| SHA-256 | `9a892f8bca6c82b622d0c9772c803b095792e3666752c83e7d6858ef91755d89` |
| 原始文件 CRC32 | `d757cbf2` |
| 以 `0xff` 填充至 2048 字节后的 CRC32 | `4d3f04e2` |
| 主 CDT 整分区回读 CRC32 | `d0583341` |

本文件基于实测设备的原厂 CDT。原厂 CDT 的行地址、位宽和刷新时序与 512 MiB 参考配置一致，因此只更新了两处容量字段和 CDT 头部的 CRC。DDR 在 U-Boot 启动前初始化，写入不匹配的 CDT 可能导致设备无法进入 U-Boot。[IPQ60xx 512 MiB DDR3 参考配置](https://github.com/lu-1991/cdt-gpt-ipq60xx-generate/blob/b710f9f11634099a4d09e4dffb36b262dab6c860/meta-tools/ipq6018/cdt/256M16_DDR3.xml)

## 更新主 CDT

1. 在现有系统中用 `cat /proc/mtd` 核对主、备用 CDT 的分区名称，分别读取并备份两个完整分区到电脑。记录备份的 SHA-256。实测设备的只读节点分别为 `/dev/mtd10ro` 和 `/dev/mtd11ro`。
2. 从串口进入 uBootKit。执行 `smeminfo`、`nand info` 和 `bootconfig get 0:CDT`。下列命令对应实测的 uBootKit `2016.01-3011049`，NAND 页为 2048 字节，主 CDT 位于 `0xc80000`、备用 CDT 位于 `0xd00000`，各占 `0x80000` 字节，且活动槽返回 `0:CDT = 0`。布局或活动槽不同的设备需要先核对后再写入。
3. 校验下载文件的 SHA-256。将电脑和路由器接入同一有线网段，在 U-Boot 中设置本次使用的 `ipaddr` 和 `serverip`，再把文件载入 RAM。实测通过串口载入 RAM，也可用以下 TFTP 命令。确认传输量为 548 字节，两项 CRC32 分别为 `d757cbf2` 和 `4d3f04e2`。

   ```text
   mw.b 0x44000000 0xff 0x800
   tftpboot 0x44000000 zn-m2-board-cdt-512MiB.bin
   crc32 0x44000000 0x224
   crc32 0x44000000 0x800
   ```

4. 验证通过后，写入主 CDT。等 U-Boot 报告 `2048 bytes written: OK`，再读回主分区，确认整分区 CRC32 为 `d0583341`。备用 CDT 保留原厂配置。

   ```text
   flash 0:CDT 0x44000000 0x800
   nand read 0x44000000 0xc80000 0x80000
   crc32 0x44000000 0x80000
   ```

5. 校验一致后重启。确认 U-Boot 报告 `512 MiB`，Linux 启动日志的内存总量为 `524288K`。LuCI 显示的是扣除硬件保留区后的内存总量。

## 实机验证

更新 CDT 后，实测设备通过系统升级入口保留配置刷入了 CI 完整版 `full`。Linux `MemTotal` 为 `404996 kB`（约 395.5 MiB），96 MiB 内存读写校验通过。NSS 核心启动成功，ECM、加密模块和 ath11k 无线卸载已加载。2.4 GHz 验证了客户端连接、DHCP 和 LuCI 访问，5 GHz 验证到 AP 在信道 36 启用。[实测所用 CI 构建](https://github.com/JasonYANG170/ZN-M2-OpenWRT/actions/runs/47316434048)
