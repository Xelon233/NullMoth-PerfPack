#!/bin/zsh
set -euo pipefail

# ==============================================================================
# NullMoth 3.1 PerfPack — 一键无损回滚至原版 NullMoth 3.1
# ==============================================================================

BAK="/Library/NullMoth/backup-v31"
CONF="/Library/GPUBundles/nvmtl/nvrm610.conf"
CONF_BAK="/Library/GPUBundles/nvmtl/nvrm610.conf.bak.v31"
TUNING_SH="/Library/NullMoth/perfpack-tuning.sh"
TUNING_PLIST="/Library/LaunchDaemons/com.nullmoth.perfpack-tuning.plist"

echo "=== 正在回滚至原版 NullMoth 3.1 ==="

# 1. 卸载开机守护项
if [ -f "$TUNING_PLIST" ]; then
  sudo launchctl bootout system "$TUNING_PLIST" 2>/dev/null || true
  sudo rm -f "$TUNING_PLIST"
fi
sudo rm -f "$TUNING_SH" /Library/NullMoth/perfpack-tuning.log

# 2. 还原用户态插件、NVK 与配置
if [ -f "$BAK/NVMTLDriver" ]; then
  sudo cp -p "$BAK/NVMTLDriver" "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver"
  sudo chown root:wheel "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver"
  sudo codesign -f -s - "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver" 2>/dev/null || true
fi

if [ -f "$BAK/libnvmtl_translate.dylib" ]; then
  sudo install -m 755 "$BAK/libnvmtl_translate.dylib" "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/libnvmtl_translate.dylib"
  sudo chown root:wheel "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/libnvmtl_translate.dylib"
  sudo codesign -f -s - "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/libnvmtl_translate.dylib" 2>/dev/null || true
fi

if [ -f "$BAK/libvulkan_nouveau.dylib" ]; then
  sudo cp -p "$BAK/libvulkan_nouveau.dylib" "/Library/GPUBundles/nvmtl/libvulkan_nouveau.dylib"
  sudo chown root:wheel "/Library/GPUBundles/nvmtl/libvulkan_nouveau.dylib"
  sudo codesign -f -s - "/Library/GPUBundles/nvmtl/libvulkan_nouveau.dylib" 2>/dev/null || true
fi

if [ -f "$CONF_BAK" ]; then
  sudo cp -p "$CONF_BAK" "$CONF"
  sudo chown root:wheel "$CONF"
  sudo chmod 644 "$CONF"
fi

# 3. 还原 NVRMFB.kext 与 NVAccel.kext 并重建 AuxiliaryKernelExtensions.kc
if [ -d "$BAK/NVRMFB.kext" ]; then
  sudo rm -rf "/Library/Extensions/NVRMFB.kext"
  sudo cp -Rp "$BAK/NVRMFB.kext" "/Library/Extensions/NVRMFB.kext"
  sudo chown -R root:wheel "/Library/Extensions/NVRMFB.kext"
fi

if [ -d "$BAK/NVAccel.kext" ]; then
  sudo rm -rf "/Library/Extensions/NVAccel.kext"
  sudo cp -Rp "$BAK/NVAccel.kext" "/Library/Extensions/NVAccel.kext"
  sudo chown -R root:wheel "/Library/Extensions/NVAccel.kext"
fi

TMP_KC="/tmp/AuxKC.v31.restore"
sudo rm -f "$TMP_KC"
sudo kmutil create -n aux --allow-missing-kdk \
  -B /System/Library/KernelCollections/BootKernelExtensions.kc \
  -S /System/Library/KernelCollections/SystemKernelExtensions.kc \
  -A "$TMP_KC" \
  -V release -a x86_64 \
  -b com.nullmoth.NVRM \
  -b com.nullmoth.NVRMFB \
  -b com.nullmoth.NVAccel \
  -b com.nullmoth.NVRMAGDC \
  -z

sudo mv "$TMP_KC" /Library/KernelCollections/AuxiliaryKernelExtensions.kc
sudo chown root:wheel /Library/KernelCollections/AuxiliaryKernelExtensions.kc
sudo chmod 644 /Library/KernelCollections/AuxiliaryKernelExtensions.kc

echo "✅ 已无损还原原版 NullMoth 3.1，请重启电脑生效。"
