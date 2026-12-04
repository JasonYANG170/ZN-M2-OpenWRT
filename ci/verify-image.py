import sys
from pathlib import Path


factory, manifest = map(Path, sys.argv[1:3])
profile = sys.argv[3]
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
    "kmod-qca-nss-dp",
}
full_config = Path(__file__).resolve().parents[1] / "config" / "zn_m2-full.config"
full_packages = {
    line.removeprefix("CONFIG_PACKAGE_").removesuffix("=y")
    for line in full_config.read_text().splitlines()
    if line.startswith("CONFIG_PACKAGE_") and line.endswith("=y")
}
if profile == "full":
    required.update(full_packages)
elif profile == "lite":
    unexpected = sorted(full_packages & packages)
    if unexpected:
        raise SystemExit("Unexpected NSS packages in lite: " + ", ".join(unexpected))
else:
    raise SystemExit(f"Unknown profile: {profile}")
missing = sorted(required - packages)
if missing:
    raise SystemExit("Missing packages: " + ", ".join(missing))

print(f"Verified {profile} package manifest and {size:,}-byte ZN M2 UBI image")
