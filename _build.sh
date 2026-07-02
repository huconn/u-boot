#!/bin/bash
# Build TOPST tcc750x U-Boot. Source mounted at /src (virtiofs, ro-ish).
# Build in container-local /build for speed; copy artifacts back to /src/out.
set -e
export DEBIAN_FRONTEND=noninteractive
CROSS=aarch64-linux-gnu-
# U-Boot ARM64 (TCC750x/A53): code lives under arch/arm, so ARCH=arm (NOT arm64),
# while CROSS_COMPILE is the aarch64 toolchain. CONFIG_ARM64 is selected by defconfig.
ARCH=arm
LOG=/src/out/_build.log
mkdir -p /src/out
exec > >(tee "$LOG") 2>&1

echo ">>> [$(date +%T)] deps"
if ! command -v bison >/dev/null; then
  apt-get update -qq
  apt-get install -y -qq bison flex device-tree-compiler libssl-dev bc >/dev/null 2>&1
fi

echo ">>> [$(date +%T)] copy source to local fs"
rm -rf /build && mkdir -p /build
cp -a /src/. /build/
cd /build
rm -rf out

echo ">>> [$(date +%T)] defconfig (tcc750x)"
make ARCH=$ARCH CROSS_COMPILE=$CROSS tcc750x_defconfig >/dev/null

# 선택적 버전 마커: /src/.uboot_ident 가 있으면 CONFIG_IDENT_STRING 으로 주입.
# U-Boot 배너 끝에 그대로 출력됨 → 플래시된 이미지 식별용(write 실증).
if [ -f /src/.uboot_ident ]; then
  IDENT="$(cat /src/.uboot_ident)"
  echo ">>> [$(date +%T)] inject CONFIG_IDENT_STRING=\"$IDENT\""
  sed -i '/^CONFIG_IDENT_STRING=/d' .config
  echo "CONFIG_IDENT_STRING=\"$IDENT\"" >> .config
  make ARCH=$ARCH CROSS_COMPILE=$CROSS olddefconfig >/dev/null
fi

echo ">>> [$(date +%T)] build (-j$(nproc))"
make ARCH=$ARCH CROSS_COMPILE=$CROSS -j"$(nproc)"

echo ">>> [$(date +%T)] DONE — artifacts:"
for f in u-boot u-boot.bin u-boot.dtb u-boot.img u-boot-dtb.bin u-boot.itb \
         u-boot.rom u-boot.map u-boot.srec A53-BL3 A53-BL3.rom A53-BL3.bin; do
  [ -f "/build/$f" ] && cp -v "/build/$f" /src/out/ || true
done
ls -la /src/out/
echo ">>> [$(date +%T)] BUILD_OK"
