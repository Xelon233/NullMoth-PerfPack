#!/bin/zsh
set -euo pipefail

# ==============================================================================
# NullMoth 3.1 PerfPack v1.0.2 — 一键安装 & macOS 小版本更新后 10 秒恢复脚本
# 适用系统：macOS 15 (Sequoia) / macOS 26 (Tahoe) x86_64 + 已安装 NullMoth 3.1
# 适用显卡：NullMoth 3.1 支持的所有 NVIDIA Turing / Ampere / Ada / Blackwell 显卡
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BIN_DIR="$SCRIPT_DIR/bin"
ARCHIVE="/Library/NullMoth/perfpack-custom"
BAK="/Library/NullMoth/backup-v31"
CONF="/Library/GPUBundles/nvmtl/nvrm610.conf"
CONF_BAK="/Library/GPUBundles/nvmtl/nvrm610.conf.bak.v31"
TUNING_SH="/Library/NullMoth/perfpack-tuning.sh"
TUNING_PLIST="/Library/LaunchDaemons/com.nullmoth.perfpack-tuning.plist"

echo "=== NullMoth 3.1 PerfPack v1.0.2 安装与恢复程序 ==="

# 1. 检测架构与 macOS 主版本
ARCH="$(uname -m)"
if [ "$ARCH" != "x86_64" ]; then
  echo "STOP: 仅支持 x86_64 黑苹果 / Intel Mac 环境（当前: $ARCH）"
  exit 1
fi

OS_VER="$(sw_vers -productVersion)"
OS_MAJOR="${OS_VER%%.*}"
case "$OS_MAJOR" in
  15|26)
    echo "检测到 macOS $OS_VER（将自动匹配 macOS $OS_MAJOR 专用 NVAccel ABI）"
    ;;
  *)
    echo "STOP: 当前仅支持 macOS 15 与 macOS 26（当前系统: macOS $OS_VER），为防止内核 ABI 不匹配已中止安装。"
    exit 1
    ;;
esac

# 2. 检测是否已安装 NullMoth 3.1 基础驱动
for req in \
  "/Library/Extensions/NVRM.kext" \
  "/Library/Extensions/NVRMFB.kext" \
  "/Library/Extensions/NVAccel.kext" \
  "/Library/Extensions/NVRMAGDC.kext" \
  "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver" \
  "/Library/GPUBundles/nvmtl/libvulkan_nouveau.dylib"
do
  if [ ! -e "$req" ]; then
    echo "STOP: 未检测到 NullMoth 基础驱动文件：$req"
    echo "请先安装官方 NullMoth 3.1 后再运行本优化包。"
    exit 1
  fi
done

# 3. 归档预编译二进制到 /Library/NullMoth/perfpack-custom（支持系统更新后直接从归档恢复）
sudo mkdir -p "$ARCHIVE" "$BAK"
if [ -d "$BIN_DIR" ]; then
  [ -f "$BIN_DIR/NVMTLDriver" ] && sudo cp "$BIN_DIR/NVMTLDriver" "$ARCHIVE/NVMTLDriver"
  [ -f "$BIN_DIR/libnvmtl_translate.dylib" ] && sudo cp "$BIN_DIR/libnvmtl_translate.dylib" "$ARCHIVE/libnvmtl_translate.dylib"
  [ -f "$BIN_DIR/libvulkan_nouveau.dylib" ] && sudo cp "$BIN_DIR/libvulkan_nouveau.dylib" "$ARCHIVE/libvulkan_nouveau.dylib"
  [ -f "$BIN_DIR/NVRMFB" ] && sudo cp "$BIN_DIR/NVRMFB" "$ARCHIVE/NVRMFB"
  [ -f "$BIN_DIR/$OS_MAJOR/NVAccel" ] && sudo cp "$BIN_DIR/$OS_MAJOR/NVAccel" "$ARCHIVE/NVAccel"
fi

for f in NVMTLDriver libvulkan_nouveau.dylib NVRMFB NVAccel; do
  if [ ! -f "$ARCHIVE/$f" ]; then
    echo "STOP: 缺少二进制文件 $ARCHIVE/$f"
    echo "请确认是从 GitHub Release 下载的完整压缩包（包含 bin/ 目录），而不是仅克隆了源码。"
    exit 1
  fi
done

# 4. 强制安全预检：验证 libvulkan_nouveau.dylib 全系统库路径且 dlopen 通过
echo "=== [1/5] 执行动态库安全预检 ==="
if otool -L "$ARCHIVE/libvulkan_nouveau.dylib" | tail -n +3 | awk '{print $1}' | grep -vqE '^(/usr/lib/|/System/Library/)'; then
  echo "STOP: libvulkan_nouveau.dylib 含有非系统动态库依赖，拒绝安装！"
  otool -L "$ARCHIVE/libvulkan_nouveau.dylib"
  exit 2
fi
python3 -c "import ctypes; h = ctypes.CDLL('$ARCHIVE/libvulkan_nouveau.dylib'); assert h.vk_icdGetInstanceProcAddr" \
  || { echo "STOP: libvulkan_nouveau.dylib dlopen 预检失败"; exit 3; }
echo "动态库依赖与 dlopen 预检通过。"

# 5. 首次自动备份原版 NullMoth 3.1（绝不覆盖已有备份）
echo "=== [2/5] 备份原版 NullMoth 3.1 组件至 $BAK ==="
[ ! -f "$BAK/NVMTLDriver" ] && sudo cp -p "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver" "$BAK/NVMTLDriver"
[ ! -f "$BAK/libnvmtl_translate.dylib" ] && [ -f "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/libnvmtl_translate.dylib" ] && sudo cp -p "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/libnvmtl_translate.dylib" "$BAK/libnvmtl_translate.dylib" || true
[ ! -f "$BAK/libvulkan_nouveau.dylib" ] && sudo cp -p "/Library/GPUBundles/nvmtl/libvulkan_nouveau.dylib" "$BAK/libvulkan_nouveau.dylib"
[ ! -f "$CONF_BAK" ] && [ -f "$CONF" ] && sudo cp -p "$CONF" "$CONF_BAK" || true
[ ! -d "$BAK/NVRMFB.kext" ] && sudo cp -Rp "/Library/Extensions/NVRMFB.kext" "$BAK/NVRMFB.kext"
[ ! -d "$BAK/NVAccel.kext" ] && sudo cp -Rp "/Library/Extensions/NVAccel.kext" "$BAK/NVAccel.kext"
[ ! -f "$BAK/AuxiliaryKernelExtensions.kc" ] && [ -f "/Library/KernelCollections/AuxiliaryKernelExtensions.kc" ] && \
  sudo cp -p "/Library/KernelCollections/AuxiliaryKernelExtensions.kc" "$BAK/AuxiliaryKernelExtensions.kc" || true

# 6. 部署用户态插件 NVMTLDriver、Vulkan 驱动 libvulkan_nouveau.dylib 与调优配置 nvrm610.conf
echo "=== [3/5] 部署用户态驱动与优化配置 ==="
sudo cp "$ARCHIVE/NVMTLDriver" "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver"
sudo chown root:wheel "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver"
sudo chmod 755 "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver"
sudo codesign -f -s - "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver" 2>/dev/null || true

if [ -f "$ARCHIVE/libnvmtl_translate.dylib" ]; then
  sudo install -m 755 "$ARCHIVE/libnvmtl_translate.dylib" "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/libnvmtl_translate.dylib"
  sudo chown root:wheel "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/libnvmtl_translate.dylib"
  sudo codesign -f -s - "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/libnvmtl_translate.dylib" 2>/dev/null || true
fi

sudo cp "$ARCHIVE/libvulkan_nouveau.dylib" "/Library/GPUBundles/nvmtl/libvulkan_nouveau.dylib"
sudo chown root:wheel "/Library/GPUBundles/nvmtl/libvulkan_nouveau.dylib"
sudo chmod 755 "/Library/GPUBundles/nvmtl/libvulkan_nouveau.dylib"
sudo codesign -f -s - "/Library/GPUBundles/nvmtl/libvulkan_nouveau.dylib" 2>/dev/null || true

sudo tee "$CONF" >/dev/null <<'EOF'
NVMTL_VRAM_WS_NONIMAGE_MB=0
NVMTL_VRAM_HEADROOM_MB=256
NVMTL_RES2_WS=1
NVMTL_GSUB_HOSTPTR_LIFT=1
NVMTL_NAK_ARR_SCRATCH=0
# --- my settings, kept on update ---
NVRM_EVENT_WAIT=1
NVMTL_SURF_IMPORT_CACHE=1
NVMTL_SURF_IMPORT_CACHE_IDLE_MS=4000
NVMTL_SURF_IMPORT_CACHE_MAX_MB=64
NVMTL_HOST_PAGES_SHARE=1
NVMTL_ASYNC_TEX_UPLOAD=1
NVMTL_HAZARD=1
NVMTL_HAZARD_ONLY=WindowServer
NVMTL_ANGLE_METAL_EXCLUDE=Antigravity,Qoder,WorkBuddy
MESA_SHADER_CACHE_MAX_SIZE=2G
EOF
sudo chown root:wheel "$CONF"
sudo chmod 644 "$CONF"

# 7. 安装开机内核参数持久化 LaunchDaemon（debug.nvrmfb_flip_latch=2 + debug.nvaccel_pageoff_unlocked_wait=1）
echo "=== [4/5] 安装开机 sysctl 持久化守护项 ==="
sudo tee "$TUNING_SH" >/dev/null <<'EOF'
#!/bin/zsh
LOG="/Library/NullMoth/perfpack-tuning.log"
exec >>"$LOG" 2>&1
echo "=== $(date '+%Y-%m-%d %H:%M:%S') perfpack tuning start ==="
for i in {1..60}; do
  if sysctl -n debug.nvrmfb_flip_latch >/dev/null 2>&1 && sysctl -n debug.nvaccel_pageoff_unlocked_wait >/dev/null 2>&1; then
    sysctl -w debug.nvrmfb_flip_latch=2
    sysctl -w debug.nvaccel_pageoff_unlocked_wait=1
    echo "applied successfully on attempt $i"
    exit 0
  fi
  sleep 1
done
echo "timeout waiting for nvrmfb/nvaccel sysctls"
exit 0
EOF
sudo chown root:wheel "$TUNING_SH"
sudo chmod 755 "$TUNING_SH"

sudo tee "$TUNING_PLIST" >/dev/null <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.nullmoth.perfpack-tuning</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/zsh</string>
    <string>/Library/NullMoth/perfpack-tuning.sh</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
</dict>
</plist>
EOF
sudo chown root:wheel "$TUNING_PLIST"
sudo chmod 644 "$TUNING_PLIST"
sudo launchctl bootout system "$TUNING_PLIST" 2>/dev/null || true
sudo launchctl bootstrap system "$TUNING_PLIST" 2>/dev/null || true

# 8. 部署 NVRMFB.kext 与对应系统版本的 NVAccel.kext，预检并原子重建 AuxiliaryKernelExtensions.kc
echo "=== [5/5] 部署内核扩展并重建 AuxiliaryKernelExtensions.kc ==="
sudo cp "$ARCHIVE/NVRMFB" "/Library/Extensions/NVRMFB.kext/Contents/MacOS/NVRMFB"
sudo chown -R root:wheel "/Library/Extensions/NVRMFB.kext"
sudo chmod 755 "/Library/Extensions/NVRMFB.kext/Contents/MacOS/NVRMFB"
sudo codesign -f -s - "/Library/Extensions/NVRMFB.kext" 2>/dev/null || true

sudo cp "$ARCHIVE/NVAccel" "/Library/Extensions/NVAccel.kext/Contents/MacOS/NVAccel"
sudo chown -R root:wheel "/Library/Extensions/NVAccel.kext"
sudo chmod 755 "/Library/Extensions/NVAccel.kext/Contents/MacOS/NVAccel"
sudo codesign -f -s - "/Library/Extensions/NVAccel.kext" 2>/dev/null || true

TMP_KC="/tmp/AuxKC.perfpack.new"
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

echo ""
echo "✅ NullMoth 3.1 PerfPack v1.0.2 全部安装成功！请重启电脑生效。"
echo "提示：若日后 macOS 小版本升级后内核缓存失效，再次运行本脚本即可 10 秒恢复。"
echo "如需回滚原版 NullMoth 3.1，请执行：zsh $SCRIPT_DIR/uninstall_perf_pack.sh"
