# HUANANZHI H12D-16D / AMD EPYC 7532 AMI UEFI BIOS Tuning Guide

> Complete verified BIOS configuration for running **4× 80GB CMP 170HX (or 4× A100 80GB PCIe)** with **DeepSeek-V4.1-Flash-1017** (`TP=4`, 1M context, CPU Engram offload) on **HUANANZHI H12D-16D** (Dual AMD EPYC 7532, 512 GB DDR4-3200 ECC) — applicable to most AMD EPYC 7002/7003 (Rome/Milan) AMI UEFI server boards.

*(English first — [中文版在下方](#中文版华南金牌-h12d-16d--双路-epyc-7532-bios-完整调优指南))*

---

## Why BIOS Tuning Matters on Switchless EPYC (`NODE` Topology)

On switchless EPYC boards, all 4 GPUs connect directly to the CPU's four NBIO PCIe 4.0 x16 root complexes (`NODE` topology). Without the BIOS tweaks below:
1. **GPUs fail to initialize or drop off the PCIe bus** (missing `Above 4G Decoding`).
2. **GPU-to-GPU PCIe P2P is blocked or routed through slow host-memory bounces** (`IOMMU` or `ACS` left enabled → `nvidia-smi topo -p2p r` shows `CNS`/`NS` instead of `OK`).
3. **Infinity Fabric (`FCLK`) & CPU C-states sleep between 8–9 ms decode steps** (`DF Cstates`, `APBDIS`, `Global C-state Control`), injecting hundreds of microseconds of wake-up jitter into cross-NBIO P2P collectives and 8-thread CPU Engram lookups.
4. **Wrong NUMA partitioning (`NPS4`) breaks 188.8 GiB Engram locality**, causing cross-domain memory spills.

Press **`Del`** repeatedly on boot to enter AMI UEFI BIOS. Note that depending on the AMI build, **`AMD CBS`** is either a top-level menu tab or nested under **`Advanced`**.

---

## 1. Mandatory 4× 80GB PCIe P2P & GPU Detection Settings

| BIOS Path | Setting | Target Value | Why |
|---|---|---|---|
| `Advanced → PCI Subsystem Settings` | **Above 4G Decoding** | **`Enabled`** | **Critical:** Required to map 4× 80GB GPU BARs in 64-bit address space; disabling causes missing GPUs |
| `Advanced → PCI Subsystem Settings` | **Re-Size BAR Support** *(if present)* | **`Enabled`** | Enables full BAR exposure |
| `Advanced → PCI Subsystem Settings` | **SR-IOV Support** | **`Disabled`** | Bare-metal Linux vLLM does not need VF virtualization; avoids PCIe bus resource conflicts |
| `AMD CBS → NBIO Common Options` *(or `→ IOMMU/Security`)* | **IOMMU** | **`Disabled`** | Eliminates DMA translation overhead and unlocks direct GPU-to-GPU PCIe P2P |
| `AMD CBS → NBIO Common Options` *(or `→ PCIe Configuration`)* | **ACS Enable** | **`Disabled`** | Prevents PCIe Access Control Services from intercepting P2P posted writes |
| `AMD CBS → NBIO Common Options` *(same page)* | **PCIe Ten Bit Tag Support** | **`Enabled`** | Increases in-flight PCIe Gen4 transactions (`10BitTagReq+`) for high-throughput Copy-Engine DMA |
| `AMD CBS → NBIO Common Options` *(same page)* | **ASPM** | **`Disabled`** | Prevents PCIe link power-saving downclocking / wake latency |
| `Advanced → PCI Subsystem Settings` / `Chipset` | **Primary Video Device / VGA Priority** | **`Onboard`** | Keeps display on the onboard AST2500 BMC VGA so 0 MB is wasted on the 80GB GPUs (do not short `DIS_VGA`) |

> **Fallback if `ACS Enable` is hidden on your BIOS build:** You can disable ACS at Linux boot using a `setpci` script on PCIe root ports (`setpci -s <root_port> ECAP_ACS+6.w=0000`).

---

## 2. Dual EPYC 7532 (Rome) Performance & Low-Latency Settings

### 2.1 Memory & Interconnect (`DF Common Options`)

| BIOS Path | Setting | Target Value | Why |
|---|---|---|---|
| `AMD CBS → DF Common Options → Memory Addressing` | **NUMA nodes per socket** | **`NPS1`** | **Mandatory — do NOT use `NPS4`!** Socket 1 holds `188.8 GiB` of pinned CPU Engram tables; `NPS1` exposes the full 256 GB of Socket 1 as a single interleaved local NUMA node (`Node 1`), whereas `NPS4` fragments it into 64 GB quadrants and forces cross-domain spills |
| `AMD CBS → DF Common Options → Memory Addressing` | **Memory interleaving** | **`Enabled`** *(or `Auto`)* | Interleaves Engram reads across all 8 DDR4-3200 ECC channels per socket |
| `AMD CBS → DF Common Options → Link` | **4-link xGMI max speed** | **`18 Gbps`** | EPYC 7532 maximum xGMI link rate; locking prevents `Auto` downclocking |
| `AMD CBS → DF Common Options` | **DF Cstates** | **`Disabled`** | Stops Infinity Fabric & NBIO root complexes from entering power-saving states between decode steps |

### 2.2 Infinity Fabric Clocks & Power (`SMU Common Options`)

| BIOS Path | Setting | Target Value | Why |
|---|---|---|---|
| `AMD CBS → NBIO Common Options → SMU Common Options` | **APBDIS** | **`1`** | Disables Algorithm Performance Boost dynamic DF P-state switching, locking Infinity Fabric clock latency |
| `AMD CBS → NBIO Common Options → SMU Common Options` | **Fixed SOC Pstate** | **`P0`** | Locks Infinity Fabric (`FCLK`) at `1600 MHz` (1:1 with DDR4-3200 `MEMCLK`), eliminating fabric clock ramp jitter on P2P bursts |
| `AMD CBS → NBIO Common Options → SMU Common Options` | **Determinism Control** / **Determinism Enable** | **`Manual` → `Power`** *(or `Performance`)* | Prioritizes sustained frequency over power-cap determinism under adequate cooling |
| `AMD CBS → NBIO Common Options → SMU Common Options` | **cTDP Control** / **cTDP** | **`Manual` → `200`** | Locks full 200 W TDP envelope for EPYC 7532 |

### 2.3 CPU Sleep States & Boost (`CPU Common Options`)

| BIOS Path | Setting | Target Value | Why |
|---|---|---|---|
| `AMD CBS → CPU Common Options` | **Global C-state Control** | **`Disabled`** | Eliminates C2 (`~400 µs`) core wake-up latency across all 64C/128T at the hardware level — stabilizes 8–9 ms decode steps and 8-thread CPU Engram lookups |
| `AMD CBS → CPU Common Options` | **Core Performance Boost** | **`Enabled`** | Preserves 3.3 GHz boost clocks for the vLLM Python scheduler and Engram workers |

> **Idle power note:** Disabling `Global C-state Control` and `DF Cstates` keeps the CPU and Infinity Fabric permanently awake (higher idle wall power by ~40–70 W, in exchange for zero wake-up jitter and peak inference latency). If you prioritize low idle wattage over the last ~1–2% decode stability, you can leave `Global C-state Control = Auto` and only disable C2 on the GPU NUMA node via Linux sysfs (handled automatically by `scripts/run_dsv41_tp4.sh`).

---

## 3. Linux Post-Boot Verification Checklist

Save BIOS changes (**`F4`** or **`F10`** → `Yes`) and reboot into Linux, then run:

```bash
# 1. Verify full 4x4 PCIe P2P read matrix (EVERY off-diagonal cell must be "OK")
nvidia-smi topo -p2p r

# 2. Verify physical topology (all 4 GPUs on the same NUMA node, "NODE" links)
nvidia-smi topo -m

# 3. Verify PCIe Gen4 x16 link speed & width
nvidia-smi --query-gpu=index,pci.bus_id,pcie.link.gen.current,pcie.link.width.current --format=csv

# 4. Verify IOMMU is off (expected: 0)
ls /sys/kernel/iommu_groups 2>/dev/null | wc -l

# 5. Verify NPS1 (expected: 2 NUMA nodes, ~256 GB each on a 512 GB dual-socket rig)
numactl -H | grep -E "available:|size:"

# 6. Verify Global C-state Control = Disabled (expected: "none")
cat /sys/devices/system/cpu/cpuidle/current_driver 2>/dev/null || echo "none"

# 7. Verify 10-Bit Tag, MaxPayload 256B, ASPM Disabled on GPU PCIe devices
for b in $(nvidia-smi --query-gpu=pci.bus_id --format=csv,noheader | sed 's/^0000//'); do
  echo "=== $b ==="
  sudo lspci -vv -s "$b" | grep -E "LnkSta:|DevCtl:|DevCtl2:|LnkCtl:" | head -4
done
```

Expected healthy output highlights:
- `nvidia-smi topo -p2p r`: **4×4 all `OK`**
- `pcie.link.gen.current, pcie.link.width.current`: **`4, 16`** on all 4 GPUs
- `iommu_groups`: **`0`**
- `cpuidle/current_driver`: **`none`** (when `Global C-state Control = Disabled`)
- `lspci`: `MaxPayload 256 bytes`, `10BitTagReq+`, `ASPM Disabled`, `Speed 16GT/s, Width x16`

> **Systemd Tip:** If you use a systemd unit to disable `cpuidle/state2` on boot, end the script with `; exit 0` — when BIOS `Global C-state Control = Disabled`, `/sys/devices/system/cpu/cpu*/cpuidle` is absent and a bare `[ -f ... ]` test at the end of `ExecStart` would return exit code `1`.

---

## 4. Measured Before / After Impact (4× 80GB CMP 170HX + Dual EPYC 7532)

Same container, same patches (`all_reduce.patch` + `model.patch`), same `300 W` PL — comparing **Base P2P BIOS** (`Above 4G`, `IOMMU=Off`, `ACS=Off`, `10-Bit Tag`, `ASPM=Off`, `NPS1`, `xGMI=18G`) vs adding the **DF/SMU/C-State Low-Latency BIOS Tweaks** (`DF Cstates=Disabled`, `APBDIS=1`, `Fixed SOC Pstate=P0`, `Determinism=Power`, `cTDP=200`, `Global C-state Control=Disabled`):

| Workload (`DeepSeek-V4.1-Flash-1017`) | Base P2P BIOS (Dec 7) | **+ Full DF/SMU/C-State BIOS (Dec 8)** | Delta |
|---|---:|---:|---:|
| **53K Cold Prefill** (`53,669` tok) | 10,731.5 tok/s (`5.001 s`) | **11,046.9 tok/s (`4.858 s`)** | **+2.94% (sub-5s, >11K!)** |
| **107K Cold Prefill** (`107,334` tok) | 10,799.4 tok/s (`9.939 s`) | **10,930.9 tok/s (`9.819 s`)** | **+1.22%** |
| **214K Cold Prefill** (`214,719` tok) | 10,446.2 tok/s (`20.555 s`) | **10,474.7 tok/s (`20.499 s`)** | **+0.27%** |
| **429K Cold Prefill** (`429,644` tok) | 9,814.5 tok/s (`43.776 s`) | **9,871.6 tok/s (`43.523 s`)** | **+0.58%** |
| **859K (~1M) Cold Prefill** | 8,800.4 tok/s (`97.640 s`) | **8,832.5 tok/s (`97.285 s`)** | **+0.36%** |
| **`c=4 counting` Decode** | 1,691.9 tok/s (peak `1,724.8`) | **1,745.4 tok/s (`13.72 ms`)** | **+3.16%** |
| **`c=4 prose` Decode** | 666.4 tok/s (`11.85 ms`) | **698.2 tok/s (`11.03 ms`)** | **+4.77%** |
| **`c=6 prose` Decode** | 902.4 tok/s (`12.35 ms`) | **956.5 tok/s (`12.57 ms`)** | **+5.99%** |
| **`c=16 counting` Decode** | 3,249.9 tok/s (`28.99 ms`) | **3,291.4 tok/s (`28.63 ms`)** | **+1.28%** |
| **`c=16 code` Decode** | 2,842.7 tok/s (`30.81 ms`) | **2,905.7 tok/s (`30.14 ms`)** | **+2.22%** |
| **`c=32 code` Decode** | 3,434.5 tok/s (`50.23 ms`) | **3,487.8 tok/s (`49.46 ms`)** | **+1.55%** |
| **`c=32 prose` Decode** | 1,846.5 tok/s (`28.26 ms`) | **1,860.8 tok/s (`28.36 ms`)** | **+0.77%** |

*Single-stream `c=1` stays pinned at the HBM2e bandwidth limit (`663–666 tok/s` counting, `588.6 tok/s` code, `263.1 tok/s` prose) with tighter TTFT (`109–112 ms`), while locking `FCLK=1600 MHz` (`APBDIS=1`, `P0`) + `DF Cstates=Disabled` consistently boosts all 5 cold prefill lengths and high-concurrency `c=16`/`c=32` PCIe P2P throughput.*

---

# 中文版：华南金牌 H12D-16D + 双路 EPYC 7532 BIOS 完整调优指南

华南金牌 **H12D-16D** 采用标准 AMD EPYC AMI UEFI BIOS，底层沿用 AMD 原厂 CBS 菜单结构（注：不同版本 AMI 中，**`AMD CBS`** 可能在顶部一级菜单，也可能位于 **`Advanced`** 子菜单下）。开机连续按 **`Del`** 即可进入 BIOS。

以下配置在 **4× 解锁 80GB 水冷 CMP 170HX + 双路 EPYC 7532 + 512 GB DDR4-3200 ECC** 上完整实测通过，同样适用于超微 H12 等绝大多数 AMD EPYC 7002/7003（Rome / Milan）直出 PCIe 主板。

## 一、4×80G 必改项（防不认卡 + 打通 PCIe P2P 直连）

1. **开启大显存地址空间（最关键，不开必掉卡）**
   - 路径：`Advanced → PCI Subsystem Settings`
   - `Above 4G Decoding` → **`Enabled`**
   - `Re-Size BAR Support`（如有）→ **`Enabled`**
   - `SR-IOV Support` → **`Disabled`**（Linux 裸机跑 vLLM 无需虚拟化，减少总线资源冲突）
2. **关闭 IOMMU（消除 DMA 转换开销，打通 GPU 直连 P2P）**
   - 路径：`AMD CBS → NBIO Common Options`（部分版本在 `NBIO Common Options → IOMMU/Security` 下）
   - `IOMMU` → **`Disabled`**
3. **关闭 ACS & 拉满 PCIe 链路特性（防止主板拦截 P2P 通信）**
   - 路径：`AMD CBS → NBIO Common Options`（或其下级 `PCIe Configuration`）
   - `ACS Enable` → **`Disabled`**
   - `PCIe Ten Bit Tag Support` → **`Enabled`**（开启 10-Bit Tag 提升 Gen4 x16 DMA 并发事务数）
   - `ASPM` → **`Disabled`**（禁止 PCIe 节能降速与唤醒抖动）
4. **锁定板载 AST2500 显示输出（不占用 80G 显卡显存）**
   - 路径：`Advanced → PCI Subsystem Settings` 或 `Chipset`
   - `Primary Video Device / VGA Priority` → **`Onboard`**（切勿短接主板上的 `DIS_VGA` 插针）

## 二、双路 EPYC 7532 进阶提速与低抖动调优项

1. **统一 NUMA 内存交错（保障 188.8 GiB CPU Engram 零跨区溢出）**
   - 路径：`AMD CBS → DF Common Options → Memory Addressing`
   - `NUMA nodes per socket` → **`NPS1`**（**⚠️ 切忌改 `NPS4`！** DeepSeek-V4.1-Flash 的 CPU Engram 表占 `188.8 GiB`，若改成 `NPS4` 会把单路 256G 拆成 4×64G，导致 Engram 跨区溢出掉速）
   - `Memory interleaving` → **`Enabled`**（或 `Auto`，8 通道 DDR4-3200 全交错）
2. **拉满双路互联带宽**
   - 路径：`AMD CBS → DF Common Options → Link`
   - `4-link xGMI max speed` → **`18 Gbps`**（EPYC 7532 最高规格，手动定死防 `Auto` 降速）
3. **锁定 Infinity Fabric（消除无 PCIe 交换芯片 `NODE` 拓扑 P2P 唤醒抖动）**
   - 路径：`AMD CBS → DF Common Options`
   - `DF Cstates` → **`Disabled`**（禁止 Infinity Fabric 与 NBIO 在每步 Decode 间隙休眠）
   - 路径：`AMD CBS → NBIO Common Options → SMU Common Options`
   - `APBDIS` → **`1`**
   - `Fixed SOC Pstate` → **`P0`**（将 Infinity Fabric 频率 `FCLK` 锁定在 `1600 MHz`，与 DDR4-3200 1:1 同步，消除 P2P 突发传输时的频率爬升延迟）
   - `Determinism Control / Enable` → **`Manual` → `Power`**（部分 BIOS 显示为 `Performance`）
   - `cTDP Control / cTDP` → **`Manual` → `200`**（锁满 EPYC 7532 200W TDP）
4. **硬件级关闭 CPU 休眠态 & 保持睿频**
   - 路径：`AMD CBS → CPU Common Options`
   - `Global C-state Control` → **`Disabled`**（从硬件层彻底消除 C2 400 µs 唤醒延迟，稳定 8–9 ms 级单步 Decode 与 8 线程 CPU Engram 读取；*若注重低待机功耗可保持 `Auto` 仅在 Linux 中关闭 Node 1 的 C2*）
   - `Core Performance Boost` → **`Enabled`**（保留 3.3 GHz 单核/轻负载睿频）

## 三、保存重启与 Linux 验收命令

按 **`F4`**（或 **`F10`**）选 `Yes` 保存重启，进 Linux 后直接执行上方第 3 节的验收命令：
- `nvidia-smi topo -p2p r`：4×4 矩阵**全部显示 `OK`** 即 P2P 全通；
- `nvidia-smi --query-gpu=index,pci.bus_id,pcie.link.gen.current,pcie.link.width.current --format=csv`：全部为 **`4, 16`**（PCIe Gen4 x16）；
- `ls /sys/kernel/iommu_groups | wc -l`：为 **`0`**；
- `cat /sys/devices/system/cpu/cpuidle/current_driver`：为 **`none`**（确认 `Global C-state Control = Disabled` 生效）。

*(注：万一某些 BIOS 版本隐藏了 `ACS Enable` 导致 `p2p r` 仍显示 `CNS`，可在 Linux 开机脚本中通过 `setpci` 强制关闭对应 PCIe Root Port 的 ACS。)*
