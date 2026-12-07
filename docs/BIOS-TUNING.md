# AMD EPYC (Single-Socket 1P & Dual-Socket 2P) AMI UEFI BIOS Tuning Guide

> Complete verified BIOS configuration for running **4× 80GB CMP 170HX (or 4× A100 80GB PCIe)** with **DeepSeek-V4.1-Flash-1017** (`TP=4`, 1M context, CPU Engram offload) on **HUANANZHI H12D-16D** (Dual AMD EPYC 7532, 512 GB DDR4-3200 ECC) as well as **Single-Socket (1P) AMD EPYC 7002/7003/9004** boards (Supermicro H12SSL, ASRock Rack ROMED8-2T, Gigabyte MZ32, TYAN S8030, etc.).

*(English first — [中文版在下方（含单路 1P / 双路 2P 完整指引）](#中文版amd-epyc单路-1p--双路-2p--华南-h12d-16d-bios-完整调优指南))*

---

> [!IMPORTANT]
> **BIOS Updating & Tuning is Step 0 — Do NOT Skip It!**
> 1. **Update your motherboard BIOS first if running an early factory build.** Older EPYC / HUANANZHI AMI BIOS versions frequently omit or mishandle `Above 4G Decoding`, `Re-Size BAR`, `ACS Enable`, `DF Cstates`, or `APBDIS` — updating to the latest vendor BIOS prevents random GPU drops, `CNS` P2P blocks, and PCIe Gen3 downclocking.
> 2. **Without mandatory PCIe P2P BIOS settings (`Above 4G`, `IOMMU=Off`, `ACS=Off`, `ASPM=Off`)**, 4× 80GB GPUs either fail to enumerate or fall back to slow host-memory bounce (`CNS`/`PHB`), **costing 30–50%+ throughput** and breaking direct CuTe Lamport & Copy-Engine Ring DMA collectives.
> 3. **Without `NPS1`**, the `188.8 GiB` CPU Engram tables spill across NUMA quadrants (`NPS4` splits 256 GB into 4× 64 GB), adding memory latency on every decode step.
> 4. **Without `DF Cstates=Disabled` + `APBDIS=1` + `Fixed SOC Pstate=P0` + `Global C-state=Disabled`**, Infinity Fabric (`FCLK`) and CPU cores downclock/sleep between 8–9 ms decode steps — tuning these alone pushed our 53K cold prefill over **11,046.9 tok/s (4.86 s)** and boosted `c=4..32` decode by up to **+6.0%** (see [Section 5](#5-measured-before--after-impact-4-80gb-cmp-170hx--dual-epyc-7532)).

Press **`Del`** repeatedly on boot to enter AMI UEFI BIOS. Depending on the AMI build, **`AMD CBS`** is either a top-level menu tab or nested inside **`Advanced`**.

---

## 1. Mandatory 4× 80GB PCIe P2P & GPU Detection Settings (Both 1P & 2P)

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

> **Fallback if `ACS Enable` is hidden on your BIOS build:** Update BIOS first; if still hidden, disable ACS at Linux boot via `setpci` on the GPU PCIe root ports (`setpci -s <root_port> ECAP_ACS+6.w=0000`).

---

## 2. EPYC Infinity Fabric, Memory & Low-Latency Settings

### 2.1 Memory & Interconnect (`DF Common Options`)

| BIOS Path | Setting | Target Value | Applies To | Why |
|---|---|---|---|---|
| `AMD CBS → DF Common Options → Memory Addressing` | **NUMA nodes per socket** | **`NPS1`** | **1P & 2P** | **Mandatory — do NOT use `NPS4`!** DeepSeek-V4.1-Flash pins `188.8 GiB` of CPU Engram tables on the GPU socket; `NPS1` exposes the full socket RAM (≥256 GB) as one interleaved NUMA node, whereas `NPS4` fragments it into 64 GB quadrants and causes cross-domain spills |
| `AMD CBS → DF Common Options → Memory Addressing` | **Memory interleaving** | **`Enabled`** *(or `Auto`)* | **1P & 2P** | Interleaves Engram reads across all 8 (Rome/Milan) or 12 (Genoa) memory channels |
| `AMD CBS → DF Common Options → Link` | **4-link xGMI max speed** | **`18 Gbps`** *(Rome/Milan max)* | **2P Only** | Locks dual-socket xGMI interconnect rate so `Auto` never downclocks *(single-socket 1P users: skip this item)* |
| `AMD CBS → DF Common Options` | **DF Cstates** | **`Disabled`** | **1P & 2P** | Stops Infinity Fabric & NBIO root complexes from entering power-saving states between decode steps |

### 2.2 Infinity Fabric Clocks & Power (`SMU Common Options`)

| BIOS Path | Setting | Target Value | Why |
|---|---|---|---|
| `AMD CBS → NBIO Common Options → SMU Common Options` | **APBDIS** | **`1`** | Disables Algorithm Performance Boost dynamic DF P-state switching, locking Infinity Fabric clock latency |
| `AMD CBS → NBIO Common Options → SMU Common Options` | **Fixed SOC Pstate** | **`P0`** | Locks Infinity Fabric (`FCLK`) at max speed (`1600 MHz` 1:1 with DDR4-3200), eliminating fabric clock ramp jitter on P2P bursts |
| `AMD CBS → NBIO Common Options → SMU Common Options` | **Determinism Control** / **Determinism Enable** | **`Manual` → `Power`** *(or `Performance`)* | Prioritizes sustained frequency over power-cap determinism under adequate cooling |
| `AMD CBS → NBIO Common Options → SMU Common Options` | **cTDP Control** / **cTDP** | **`Manual` → Max CPU TDP** *(e.g. `200` for EPYC 7532, `240`/`280` for higher-TDP SKUs)* | Locks full CPU thermal envelope |

### 2.3 CPU Sleep States & Boost (`CPU Common Options`)

| BIOS Path | Setting | Target Value | Why |
|---|---|---|---|
| `AMD CBS → CPU Common Options` | **Global C-state Control** | **`Disabled`** | Eliminates C2 (`~400 µs`) core wake-up latency at the hardware level — stabilizes 8–9 ms decode steps and CPU Engram lookups |
| `AMD CBS → CPU Common Options` | **Core Performance Boost** | **`Enabled`** | Preserves single/low-thread boost clocks for the vLLM Python scheduler and Engram workers |

> **Idle power note:** Disabling `Global C-state Control` and `DF Cstates` keeps the CPU and Infinity Fabric permanently awake (+40–70 W idle wall power in exchange for zero wake-up jitter and peak inference speed). If you prefer lower idle wattage, leave `Global C-state Control = Auto` and let Linux (`scripts/run_dsv41_tp4.sh`) disable only `cpuidle/state2` on the GPU NUMA node.

---

## 3. Single-Socket (1P) vs Dual-Socket (2P) Quick Guide

Single-socket AMD EPYC boards (**Supermicro H12SSL-i/NT**, **ASRock Rack ROMED8-2T**, **Gigabyte MZ32-AR0**, **TYAN S8030**, etc.) have **128 PCIe 4.0/5.0 lanes directly from one CPU** — in fact, **1P is often cleaner than 2P** for 4× GPU inference because every GPU and every DIMM already sits on **`NUMA Node 0`** with zero risk of cross-socket xGMI traffic!

| Item | Single-Socket (1P) EPYC | Dual-Socket (2P) EPYC (e.g. H12D-16D) |
|---|---|---|
| **Minimum System RAM** | **≥ 256 GB** (`188.8 GiB` Engram + OS/vLLM; 384–512 GB ideal, populate all 8/12 channels) | **512 GB** (256 GB per socket; GPU socket hosts all `188.8 GiB` Engram locally) |
| **PCIe Slot Layout** | Plug all 4× 80GB GPUs into CPU-direct x16 slots (all `NODE` on `Node 0`) | Plug all 4× 80GB GPUs into the **same socket** (`Node 1` on H12D-16D) so P2P never crosses xGMI |
| **BIOS Differences** | Apply Sections 1 & 2 identically; **skip `4-link xGMI max speed`**; keep **`NPS1`** (`numactl -H` shows 1 node) | Apply Sections 1 & 2 including **`4-link xGMI = 18 Gbps`** and **`NPS1`** (`numactl -H` shows 2 nodes) |
| **`scripts/run_dsv41_tp4.sh`** | **Auto-detected!** (`NUMA_MEMS=0`, full Socket 0 CPUs) or set manually: `NUMA_MEMS=0 NUMA_CPUS=0-63` | **Auto-detected!** (`NUMA_MEMS=1`, Socket 1 CPUs `32-63,96-127`) |
| **`ENGRAM_CPU_THREADS`** | `floor(physical_cores / 4)` (16C → `4`, 24C → `6`, 32C → `8`, 64C → `8–12`) | `8` (on 32C/socket EPYC 7532: 4 ranks × 8 threads = 1:1 on all 32 physical cores) |

> **Using Intel Xeon Scalable or AMD Threadripper PRO (1P/2P)?**
> Look for the exact vendor equivalents in BIOS: `Above 4G Decoding = Enabled`, `Re-Size BAR = Enabled`, `VT-d / IOMMU = Disabled`, `PCIe ACS = Disabled`, `PCIe ASPM = Disabled`, `Sub-NUMA Clustering (SNC) = Disabled` *(Xeon equivalent of `NPS1`)*, `CPU C-States / Package C-State = Disabled`, `Power Profile = Maximum Performance`.

---

## 4. Linux Post-Boot Verification Checklist

Save BIOS changes (**`F4`** or **`F10`** → `Yes`) and reboot into Linux, then verify every single item:

```bash
# 1. Verify full 4x4 PCIe P2P read matrix (EVERY off-diagonal cell MUST be "OK")
nvidia-smi topo -p2p r

# 2. Verify physical topology (all 4 GPUs on the SAME NUMA node, "NODE" links — NEVER "SYS")
nvidia-smi topo -m

# 3. Verify PCIe Gen4 x16 link speed & width
nvidia-smi --query-gpu=index,pci.bus_id,pcie.link.gen.current,pcie.link.width.current --format=csv

# 4. Verify IOMMU is off (expected: 0)
ls /sys/kernel/iommu_groups 2>/dev/null | wc -l

# 5. Verify NPS1 (1P: 1 node >=256 GB; 2P: 2 nodes ~256 GB each)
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
- `nvidia-smi topo -m`: all 4 GPUs on the same `NUMA Affinity` (`0` for 1P, `1` for H12D-16D 2P), all `NODE` (no `SYS`)
- `pcie.link.gen.current, pcie.link.width.current`: **`4, 16`** on all 4 GPUs
- `iommu_groups`: **`0`**
- `cpuidle/current_driver`: **`none`** (when `Global C-state Control = Disabled`)
- `lspci`: `MaxPayload 256 bytes`, `10BitTagReq+`, `ASPM Disabled`, `Speed 16GT/s, Width x16`

> **Systemd Tip:** If you use a systemd unit to disable `cpuidle/state2` on boot, end the script with `; exit 0` — when BIOS `Global C-state Control = Disabled`, `/sys/devices/system/cpu/cpu*/cpuidle` is absent and a bare `[ -f ... ]` test at the end of `ExecStart` would return exit code `1`.

---

## 5. Measured Before / After Impact (4× 80GB CMP 170HX + Dual EPYC 7532)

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

# 中文版：AMD EPYC（单路 1P / 双路 2P & 华南 H12D-16D）BIOS 完整调优指南

> [!IMPORTANT]
> **⚠️ 极其重要：BIOS 更新与调优是第 0 步，绝不可跳过！**
> 1. **先检查并升级到主板最新版 BIOS**：早期出厂的华南 / 超微 / 永擎 EPYC BIOS 经常隐藏或存在 `Above 4G Decoding`、`Re-Size BAR`、`ACS Enable`、`DF Cstates`、`APBDIS` 相关 Bug，导致 4×80G 掉卡、PCIe 掉速到 Gen3 或 P2P 永远 `CNS`。动手前先确认 BIOS 为官方较新版本！
> 2. **不改 P2P 必改项（Above 4G / IOMMU / ACS / ASPM）**：要么直接不认卡，要么 GPU 间通信被迫绕道主存中转（`CNS`/`PHB`），**吞吐暴跌 30%–50%+**，且我们的 CuTe Lamport / Copy-Engine Ring DMA 补丁无法发挥威力。
> 3. **不改 `NPS1`（例如默认 `NPS4`）**：DeepSeek-V4.1-Flash 的 `188.8 GiB` CPU Engram 权重会被切碎并跨 NUMA 溢出，每步 Decode 都凭空多出跨区访存延迟。
> 4. **补齐 DF / SMU / C-state 进阶调优**：即使已经打通基础 P2P，进一步关闭 `DF Cstates`、`Global C-state` 并锁定 `APBDIS=1` + `Fixed SOC Pstate=P0` 后，实测 53K 冷启动 Prefill 直接突破 **11,046.9 tok/s（4.86 秒）**，中高并发 Decode 再涨 **+1.3% ~ +6.0%**！

华南金牌 **H12D-16D** 及绝大多数 AMD EPYC 7002/7003/9004 单路/双路主板均采用标准 AMI UEFI BIOS（注：不同版本 AMI 中，**`AMD CBS`** 可能在顶部一级菜单，也可能藏在 **`Advanced`** 子菜单下）。开机连续按 **`Del`** 即可进入。

## 一、4×80G 必改项（单路 1P & 双路 2P 通用：防掉卡 + 打通 PCIe P2P）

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
4. **锁定板载 BMC/VGA 显示输出（不占用 80G 显卡显存）**
   - 路径：`Advanced → PCI Subsystem Settings` 或 `Chipset`
   - `Primary Video Device / VGA Priority` → **`Onboard`**（切勿短接主板上的 `DIS_VGA` 插针）

## 二、AMD EPYC 进阶提速与低抖动调优项

1. **统一 NUMA 内存交错（保障 188.8 GiB CPU Engram 零跨区溢出）**
   - 路径：`AMD CBS → DF Common Options → Memory Addressing`
   - `NUMA nodes per socket` → **`NPS1`**（**⚠️ 单路/双路都切忌改 `NPS4`！** CPU Engram 表占 `188.8 GiB`，`NPS4` 会把单路 256G 拆成 4×64G 导致跨区溢出掉速）
   - `Memory interleaving` → **`Enabled`**（或 `Auto`，8/12 通道全交错）
2. **双路互联带宽（仅双路 2P 用户需设置，单路 1P 跳过）**
   - 路径：`AMD CBS → DF Common Options → Link`
   - `4-link xGMI max speed` → **`18 Gbps`**（EPYC 7532 最高规格，手动定死防 `Auto` 降速）
3. **锁定 Infinity Fabric（消除无 PCIe 交换芯片 `NODE` 拓扑 P2P 唤醒抖动）**
   - 路径：`AMD CBS → DF Common Options`
   - `DF Cstates` → **`Disabled`**（禁止 Infinity Fabric 与 NBIO 在每步 Decode 间隙休眠）
   - 路径：`AMD CBS → NBIO Common Options → SMU Common Options`
   - `APBDIS` → **`1`**
   - `Fixed SOC Pstate` → **`P0`**（锁定最高 `FCLK`，例如 DDR4-3200 下 1:1 锁定 `1600 MHz`，消除 P2P 突发传输时的频率爬升延迟）
   - `Determinism Control / Enable` → **`Manual` → `Power`**（部分 BIOS 显示为 `Performance`）
   - `cTDP Control / cTDP` → **`Manual` → CPU 满载 TDP**（EPYC 7532 填 `200`，高 TDP 型号按官方规格填 `240`/`280`）
4. **硬件级关闭 CPU 休眠态 & 保持睿频**
   - 路径：`AMD CBS → CPU Common Options`
   - `Global C-state Control` → **`Disabled`**（从硬件层彻底消除 C2 400 µs 唤醒延迟，稳定 8–9 ms 级单步 Decode 与 CPU Engram 查表；*若注重低待机功耗可保持 `Auto` 仅在 Linux 中关闭 GPU 所在 NUMA 节点的 C2*）
   - `Core Performance Boost` → **`Enabled`**（保留单核/轻负载睿频）

## 三、单路（1P）用户专属指引（超微 H12SSL / 永擎 ROMED8-2T / 技嘉 MZ32 / 泰安 S8030 等）

单路 EPYC 拥有 **单颗 CPU 直出 128 条 PCIe 4.0/5.0 通道**，跑 4×80G 反而拓扑更纯粹（4 张卡和全部内存天生同属 **`NUMA Node 0`**，完全不用担心插错槽位或跨路 xGMI 瓶颈）：

- **内存要求**：DeepSeek-V4.1-Flash 的 CPU Engram 表占 **`188.8 GiB`**，加上系统与 vLLM 开销，单路主机需 **≥ 256 GB 内存**（强烈建议插满 8 通道或 12 通道，384–512 GB 更从容）。
- **BIOS 差异**：第 1、2 节中除 **`4-link xGMI max speed` 可直接跳过**外，其余所有项目完全照做（同样必须设 **`NPS1`**，让 `numactl -H` 只显示 1 个完整 NUMA Node 0）。
- **启动脚本配置**：本仓库的 `scripts/run_dsv41_tp4.sh` 已支持**自动识别单路/双路 GPU 所在的 NUMA 节点与物理核数**；也可以手动指定：
  ```bash
  # 单路 32 核 EPYC 示例（例如 7532 / 7543P / 7552）
  NUMA_MEMS=0 NUMA_CPUS=0-63 ENGRAM_CPU_THREADS=8 \
  MODEL_ROOT=/path/to/models VLLM_API_KEY=your-secret \
  bash scripts/run_dsv41_tp4.sh
  ```
  - `ENGRAM_CPU_THREADS` 推荐按 **`物理核心数 / 4`** 设置：16 核填 `4`、24 核填 `6`、32 核填 `8`、64 核填 `8–12`。
- **Intel 至强 / 撕裂者 PRO 单路用户对照**：在 BIOS 中对应关闭 `VT-d / IOMMU`、`PCIe ACS`、`PCIe ASPM`、`Sub-NUMA Clustering (SNC = Disabled)`、`CPU/Package C-States`，开启 `Above 4G Decoding`、`Re-Size BAR`、`Maximum Performance` 电源模式即可。

## 四、保存重启与 Linux 验收命令

按 **`F4`**（或 **`F10`**）选 `Yes` 保存重启，进 Linux 后直接执行上方第 4 节的验收命令：
- `nvidia-smi topo -p2p r`：4×4 矩阵**全部显示 `OK`** 即 P2P 全通；
- `nvidia-smi topo -m`：4 张卡位于同一个 `NUMA Affinity`（单路为 `0`，华南双路为 `1`），互联全部显示 **`NODE`**（切勿出现 `SYS`）；
- `nvidia-smi --query-gpu=index,pci.bus_id,pcie.link.gen.current,pcie.link.width.current --format=csv`：全部为 **`4, 16`**（PCIe Gen4 x16）；
- `ls /sys/kernel/iommu_groups | wc -l`：为 **`0`**；
- `cat /sys/devices/system/cpu/cpuidle/current_driver`：为 **`none`**（确认 `Global C-state Control = Disabled` 生效）。

*(注：万一更新 BIOS 后仍隐藏 `ACS Enable` 导致 `p2p r` 显示 `CNS`，可在 Linux 开机脚本中通过 `setpci` 强制关闭对应 PCIe Root Port 的 ACS。)*
