# NullMoth 3.1 PerfPack

面向 **[NullMoth `3.1` (`nvidia-macos-driver`)](https://github.com/nullmoth/nvidia-macos-driver)** 的全栈桌面流畅度、高刷双屏并行、显存控制与空载功耗优化补丁包（支持 **macOS 15 Sequoia** 与 **macOS 26 Tahoe** `x86_64`）。

> 本项目仅基于上游开源代码进行干净室（clean-room）优化，不包含任何闭源二进制或苹果/NVIDIA 专有组件；所有改动均已提供独立 `.patch` 源码补丁与一键无损回滚脚本。

---

## 核心实测效果（RTX 3060 Laptop 6GB · 2K 165Hz HiDPI + 外接 2K 144Hz 双屏 · macOS 26.7.2）

| 指标 | 优化前（NullMoth 3.1 默认） | 优化后（PerfPack v1.0.3） |
| :--- | :---: | :---: |
| 显示翻转平均耗时 | `3.56 ms` | **`0.20–0.40 ms`**（降幅 ~90%） |
| 同步翻转阻塞 / 迟到跳帧 / 稳态 GPU 超时 | `8–9` 次超时 | **`0` / `0` / `0`** |
| Chrome 主页 / Electron 对话闪屏 | 频繁闪屏 | **彻底消除** |
| 输入法打字与选词延迟 | 明显延迟 | **跟手无感** |
| `nvk_CmdBeginRendering` 核态 tiled 分配热点 | `25` 样本/秒 | **`2` 样本/秒**（降幅 **92%**） |
| 双高刷（165Hz + 144Hz）实测硬件 VSync | 存在跨头锁竞争 | **`165.0 Hz` + `144.5 Hz`** 满血直翻 |
| 显存占用（日常桌面 + 浏览器 + IDE） | `1.9–4.7 GB` | **`0.9–1.3 GB`**（6 GB 显卡充裕） |
| 双高刷轻载 GPU 功耗 / 温度 | `36–37 W` / `60–61°C` | **`24–26 W`**（降幅 ~30%）/ `57°C` |

---

## 适用范围与前置要求

- **前置驱动**：系统已正确安装并运行官方 **NullMoth `3.1`**。
- **支持系统**：`macOS 15` (Sequoia) 与 `macOS 26` (Tahoe) `x86_64`（安装脚本自动识别系统版本并匹配对应的 `NVAccel.kext` ABI）。
- **支持显卡**：NullMoth `3.1` 支持的全部 NVIDIA GSP 架构显卡（**Turing GTX 16 / RTX 20、Ampere RTX 30、Ada RTX 40、Blackwell RTX 50** 桌面及笔记本独显），不写死特定型号。
- **安全建议**：建议在 OpenCore 启动菜单保留一个带 `-nvoff` 的应急启动项（如 `1401: Start once without NVIDIA driver`），以便系统大版本升级后可无驱动进桌面重跑恢复脚本。

---

## 快速安装（普通用户推荐）

1. 前往本仓库 **[Releases 页面](../../releases)** 下载最新版本的 `NullMoth-3.1-PerfPack-v1.0.3.tar.gz` 并解压；
2. 在终端进入解压后的目录并执行：

```zsh
zsh install_perf_pack.sh
```

3. 重启电脑即可生效。

> **macOS 小版本升级后恢复**：系统升级不会删除 `/Library/NullMoth/perfpack-custom/` 中的永久归档，只需再次执行 `zsh install_perf_pack.sh` 重建 `AuxiliaryKernelExtensions.kc`，10 秒即可恢复全套优化。

### 一键无损回滚原版 NullMoth 3.1

安装脚本会自动备份原版 `3.1` 的全部文件至 `/Library/NullMoth/backup-v31/`。如需随时恢复原版：

```zsh
zsh uninstall_perf_pack.sh
```

重启电脑即可完整还原。

---

## 优化内容一览

### 1. 内核显示与加速层（`NVRMFB.kext` + `NVAccel.kext` + `sysctl`）
- **延迟翻转校验与非阻塞页换出**：开机 LaunchDaemon 自动启用 `debug.nvrmfb_flip_latch=2` 与 `debug.nvaccel_pageoff_unlocked_wait=1`；
- **`NVRMFB.kext` 拆锁**：拆出独立 `NVRMVramGate`（BAR1 分配不再阻塞显示翻转与光标）与每显示头独立 `NVRMHeadGate`（严格遵循 `displayGate -> headLock` 锁序，多屏高刷并行不互锁），`gFbSysctl` 原子化；
- **`NVAccel.kext` 双屏加固**：`gIopFlipCache` 由 `8` 槽扩至 **`32` 槽**，`gIopAsyncRefuseRun` 拆分为每显示头独立计数，防止副屏热插拔/模式切换把主屏高刷拖入同步回退。

### 2. 用户态 Metal 插件（`NVMTLDriver`）
- **`NVMTL_HAZARD_ONLY=WindowServer` 白名单过滤**：在 `WindowServer` 启用 `NVMTL_HAZARD=1` 降 CPU，同时完全避开 macOS 26 液态玻璃图标花纹；
- **提交与发布调度**：`nvmtl.execution` 队列提升为 `QOS_CLASS_USER_INTERACTIVE`；Electron 应用自动启用 `after = 1` 表面发布调度；
- **表面导入与别名缓存**：`NVMTL_IC_SLOTS` 扩至 `512`（分批 64 槽清理 + `250 ms` 过期节流），`>= 4 GB` 显存默认导入缓存上限提至 `64 MB`；新增 32 槽 `buffer_alias` 格式/视图静态缓存与 256 槽独占借还式 `VkImage`/`VkImageView` 别名停放缓存（`NVMTL_SURF_IMG_PARK=0` 可关闭）；
- **高频流式 Electron Agent 隔离**：新增 `NVMTL_ANGLE_METAL_EXCLUDE` 进程前缀排除（默认 `Antigravity,Qoder,WorkBuddy`），切断高频 `IOSurface` 核态锁轰炸，同时保留 Chrome / 浏览器 / 3D 应用 100% 满血 Metal 加速；
- **着色器磁盘缓存**：`MESA_SHADER_CACHE_MAX_SIZE=2G`。
- **v1.0.3 热路径与稳定性优化（`patches/nullmoth-3.1-plugin-kext.patch`）**：
  - `VkFence` 提交池化复用（64 槽 `nvmtl_fence_get` / `nvmtl_fence_put`，含提交失败清理）；
  - 缩窄 `[NVMTLCommandBuffer class]` 全局锁作用域，将 `nvmtl_buffer_sync_in` 与 `nvmtl_vk_submit_begin` 移出全局类锁；
  - `nvmtl_bl_slot` 增加带失效纪元 `g_bl_epoch` 的 16 槽线程局部无锁缓存；
  - 消除轮询空等：`nvmtl-air-dis` 子进程改用 `kqueue` `EVFILT_PROC`、`nvmtl_res2_pass_guarded` 与 grave VRAM 排空改用 `pthread_cond` 条件变量唤醒；
  - `NVAccel.kext`：`gNVSVPendLock` 改用 `OSCompareAndSwapPtr` 原子初始化、`nvSVPend` 512 槽满时不再静默返回成功、`sSurfTimeoutLogs` 原子计数。
- **`patches/xlate-compute-unaligned-ssbo.patch`（`libnvmtl_translate.dylib`，v1.0.2 新增）**：对纯 `GLCompute` 着色器跳过 `kept_roots`，将带 `RuntimeArray` 的 Compute buffer 统一下沉到 `PhysicalStorageBuffer` + `Binding 640` 地址表，修复 Adobe Photoshop 2025 等应用绑定非 16 字节对齐偏移（如 `4100`）时回退 `dummyB` 导致的 `VK_ERROR_DEVICE_LOST` 闪退与画布全透明问题。

### 3. Vulkan 驱动（`nvk` / `libvulkan_nouveau.dylib`）
- **`patches/nvk-shadow-recycle.patch`**：为 `nvk_CmdBeginRendering` 的 `linear_tiled_shadow_mem` 增加带 GPU fence 安全保护、默认 `96 MB` 上限、16 槽、5 秒空闲自动释放与 `>= 1 MB` 窗口 **`4 MB` 跨尺寸桶化** 的复用池（`NVK_SHADOW_RECYCLE_MB=0` 可关闭），窗口缩放期间核态 tiled 分配耗时压至 `0 ms`；
- **`patches/nvk-tsg-ws-prio.patch`**：`WindowServer` 自动获得硬件最高 GPU Runlist 优先级（`NVA06C_CTRL_INTERLEAVE_LEVEL_HIGH` + `4000 us` 时间片），普通应用设为 `LOW` + `1000 us` 短时间片（`NVRM_TSG_WS_PRIO=0` 可关闭）；
- **`patches/nvk-idle-power.patch`**：`WindowServer` 默认不触发 `BOOST_TO_MAX`（`NVRM_610_BOOST_WS=1` 可恢复），普通应用需 1 秒内 `>= 12` 次提交才拉满 P0 且租约缩至 `2s`，显著降低轻载功耗与温度。

---

## 开发者自行从源码编译

`patches/` 目录包含全部源码补丁：
- `patches/nullmoth-3.1-plugin-kext.patch`：可直接 `git apply` 到 NullMoth `3.1` 仓库，随后分别使用仓库自带的 `xcrun clang`、`build/fb_build.sh`、`build/accel_build_all.sh` 编译 `NVMTLDriver`、`NVRMFB.kext` 与 `NVAccel.kext`；
- `patches/nvk-shadow-recycle.patch`、`patches/nvk-tsg-ws-prio.patch`、`patches/nvk-idle-power.patch`：复制到 NullMoth 仓库的 `nvk/` 目录后，在执行 `build/build_nvk.sh ... 3.1` 时传入：
  ```bash
  NVK_EXTRA_PATCHES="nvk-shadow-recycle nvk-tsg-ws-prio nvk-idle-power"
  ```

---

## 常见疑问

- **会烧毁显卡吗？** 不会。显卡电压、功耗上限（VBIOS Power Limit）、过温降频与紧急热关机由 NVIDIA 官方 `620.70.06` GSP 固件与主板 EC / VBIOS 硬件独立掌管，驱动无任何超压/超频/改功耗墙写接口。
- **所有优化开关都可以单独关闭吗？** 可以，在 `/Library/GPUBundles/nvmtl/nvrm610.conf` 中即可按需调整或禁用任意环境变量开关（如 `NVMTL_SURF_IMG_PARK=0`、`NVK_SHADOW_RECYCLE_MB=0`、`NVRM_TSG_WS_PRIO=0`、`NVRM_610_BOOST_WS=1`、`NVMTL_ANGLE_METAL_EXCLUDE=`）。

## License

本仓库新增脚本与补丁代码采用 [MIT License](LICENSE)。上游 NullMoth、Mesa NVK 与 NVIDIA Open GPU Kernel Modules 分别遵循其原有开源许可证。
