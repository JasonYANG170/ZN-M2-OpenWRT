import sys
from pathlib import Path


factory, manifest = map(Path, sys.argv[1:])
size = factory.stat().st_size
with factory.open("rb") as stream:
    if stream.read(4) != b"UBI#" or not (0 < size <= 0x6080000) or size % 0x20000:
        raise SystemExit("Factory image does not match the ZN M2 UBI layout")

packages = {line.split()[0] for line in manifest.read_text().splitlines() if line.strip()}
required = {
    "luci-theme-argon",
    "luci-app-passwall",
    "xray-core",
    "smartdns",
    "luci-app-smartdns",
    "adguardhome",
    "luci-app-adguardhome",
    "kmod-ath11k-ahb",
    "ath11k-firmware-ipq6018-ddwrt",
    "ipq-wifi-zn_m2",
}
missing = sorted(required - packages)
if missing:
    raise SystemExit("Missing packages: " + ", ".join(missing))

print(f"Verified package manifest and {size:,}-byte ZN M2 UBI image")
