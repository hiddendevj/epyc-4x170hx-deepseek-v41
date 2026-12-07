# 666 tok/s Decode & 11.0K tok/s Cold Prefill (Sub-100s ~1M) DeepSeek-V4.1-Flash on Budget 4× 80GB CMP 170HX + EPYC

![DeepSeek-V4.1-Flash-1017 Benchmark Banner](assets/hero-benchmark.jpg)

---

## 🤖 One-Click AI Auto-Configuration Prompt / 🤖 AI 一键自动优化提示词

> **Copy-paste the prompt below into your AI coding agent** (**Claude Code / Cursor / Antigravity / Codex / OpenCode** connected to your Linux GPU server via SSH or local shell) to automatically **inspect your 1P/2P hardware, audit BIOS & PCIe P2P, generate an exact BIOS checklist, tune Linux OS, and deploy the patched `vllm-sm80` container**.

### 中文一键提示词（直接复制发给你的 AI 助手）

```text
请帮我按开源仓库 https://github.com/hiddendevj/epyc-4x170hx-deepseek-v41 对当前这台 4×80GB GPU（CMP 170HX / A100 PCIe）Linux 服务器做全自动体检、BIOS 审计、系统调优并一键部署满血 DeepSeek-V4.1-Flash（1M 上下文）：

1. 【硬件与 BIOS 深度体检（只读）】
   执行并汇总：nvidia-smi topo -m、nvidia-smi topo -p2p r、nvidia-smi --query-gpu=index,name,pci.bus_id,pcie.link.gen.current,pcie.link.width.current,power.limit,power.max_limit,temperature.gpu --format=csv、lscpu、numactl -H、free -h、ls /sys/kernel/iommu_groups 2>/dev/null | wc -l、cat /sys/devices/system/cpu/cpuidle/current_driver 2>/dev/null、sudo dmidecode -t bios -t baseboard，以及 4 张卡的 sudo lspci -vv（核对 MaxPayload 256B / 10BitTagReq+ / ASPM Disabled / 16GT/s x16）。

2. 【单路 1P / 双路 2P 自动识别 + BIOS 强制审查】
   对照仓库内 docs/BIOS-TUNING.md 严格核查：
   - 自动判断我当前是单路（1P）还是双路（2P）主板；
   - 若发现 BIOS 版本过老，或存在以下任一异常：p2p r 矩阵不全为 OK（出现 CNS/NS）、4 张卡跨路（出现 SYS）、iommu_groups > 0、内存不是 NPS1（导致单节点可用内存 <200 GiB 无法本地装下 188.8 GiB Engram）、ASPM 未关、PCIe 未跑满 Gen4 x16、或 cpuidle 未关闭：
     请先暂停部署，按我的主板型号与单路/双路架构（单路请明确跳过 xGMI）输出逐项 BIOS 更新与修改清单；若 BIOS 隐藏 ACS，也提供 setpci 临时关闭方案。

3. 【Linux 内核持久化调优】
   配置并持久化：CPU performance 调度器、/etc/sysctl.d/99-dsv41-tune.conf（kernel.numa_balancing=0、vm.swappiness=1），以及开机安全的 systemd 服务（禁用 GPU 所在 NUMA 节点 C2 时务必以 `; exit 0` 结尾防止 BIOS 关 C-state 后报错）。修改 GPU 功耗墙前先询问我的散热方式（水冷用 GPU_POWER_LIMIT=300，风冷则保持默认或安全功耗）。

4. 【拉取补丁并自动适配部署】
   拉取或更新 https://github.com/hiddendevj/epyc-4x170hx-deepseek-v41，检查本地 DeepSeek-V4.1-Flash-1017 模型路径（找不到就问我），自动匹配单路/双路的 NUMA_MEMS、NUMA_CPUS 和 ENGRAM_CPU_THREADS（物理核数/4），挂载 patches/all_reduce.py（3 段 pcie_node 集合通信）与 patches/model.py（INT8 Ring DMA Reduce-Scatter），通过 scripts/run_dsv41_tp4.sh 启动容器并配置好重启自启。

5. 【上线验收与速度核对】
   等待 /health 就绪，检查启动日志确认已启用 pcie_node (oneshot <= 2, ring >= 9)、Copy-Engine Ring DMA 与 GPU KV Cache 容量，再跑一轮 c=1 Decode 和 64K 冷启动 Prefill 冒烟测试并把前后结果汇报给我。
```

<details>
<summary><b>English One-Click Prompt (Click to expand & copy)</b></summary>

```text
Please audit, tune, and deploy DeepSeek-V4.1-Flash-1017 (1M context) on this 4x80GB SM80 PCIe GPU (CMP 170HX / A100 PCIe) Linux server using https://github.com/hiddendevj/epyc-4x170hx-deepseek-v41:

1. [Read-Only Hardware & BIOS Audit]
   Run and inspect: `nvidia-smi topo -m`, `nvidia-smi topo -p2p r`, `nvidia-smi --query-gpu=index,name,pci.bus_id,pcie.link.gen.current,pcie.link.width.current,power.limit,power.max_limit,temperature.gpu --format=csv`, `lscpu`, `numactl -H`, `free -h`, `ls /sys/kernel/iommu_groups 2>/dev/null | wc -l`, `cat /sys/devices/system/cpu/cpuidle/current_driver 2>/dev/null`, `sudo dmidecode -t bios -t baseboard`, and `sudo lspci -vv` on GPU BDFs (verify MaxPayload 256B, 10BitTagReq+, ASPM Disabled, 16GT/s x16).

2. [Auto-Detect 1P vs 2P & BIOS Gate Check]
   Compare against `docs/BIOS-TUNING.md` in the repo:
   - Detect whether this host is Single-Socket (1P) or Dual-Socket (2P).
   - If the motherboard BIOS is outdated or any critical check fails (`p2p r` not 4x4 OK, GPUs split across `SYS` NUMA nodes, `iommu_groups > 0`, `NPS4` splitting socket RAM below 200 GiB instead of `NPS1`, `ASPM` enabled, link < Gen4 x16, or `cpuidle != none`): pause and give me an exact step-by-step BIOS update & tuning checklist customized for my board and 1P/2P topology (skip `xGMI` on 1P; offer a `setpci` ACS workaround if BIOS hides ACS).

3. [Persistent Linux Host Tuning]
   Apply `performance` governor, `/etc/sysctl.d/99-dsv41-tune.conf` (`kernel.numa_balancing=0`, `vm.swappiness=1`), and a boot-safe systemd service (ending with `; exit 0` so it never fails when BIOS disables C-states). Ask me about cooling before raising `GPU_POWER_LIMIT` (300W for watercooled CMP 170HX, stock/safe limit for air-cooled cards).

4. [Deploy Patched vllm-sm80]
   Clone/pull https://github.com/hiddendevj/epyc-4x170hx-deepseek-v41, verify my local `DeepSeek-V4.1-Flash-1017` path (ask me if missing), auto-configure `NUMA_MEMS`, `NUMA_CPUS`, and `ENGRAM_CPU_THREADS` for my 1P/2P topology, mount `patches/all_reduce.py` and `patches/model.py`, and launch via `scripts/run_dsv41_tp4.sh`.

5. [Verify & Smoke Benchmark]
   Wait for `/health`, confirm startup logs show `pcie_node (oneshot <= 2, ring >= 9)`, `Copy-Engine Ring DMA`, and `GPU KV cache size`, then run a quick `c=1` Decode + `64K` Cold Prefill smoke test and summarize the results.
```

</details>

---

> [!IMPORTANT]
> **Step 0 — BIOS Update & Tuning Is Mandatory (Both Single-Socket 1P & Dual-Socket 2P)!**
> Do **not** benchmark before updating your motherboard BIOS and applying **[`docs/BIOS-TUNING.md`](docs/BIOS-TUNING.md)**:
> - **Update early factory BIOS builds first** — older EPYC / HUANANZHI AMI builds often hide or break `Above 4G Decoding`, `Re-Size BAR`, `ACS Enable`, `DF Cstates`, and `APBDIS`.
> - **Without `Above 4G` + `IOMMU=Off` + `ACS=Off` + `ASPM=Off`**, 4× 80GB cards either drop off the bus or fall back to slow host-memory bounces (`CNS`, losing **30–50%+ throughput**).
> - **Keep `NPS1` (NEVER `NPS4`!)** on both 1P and 2P so the `188.8 GiB` CPU Engram tables stay 100% local without quadrant spills.
> - **Locking `DF Cstates=Off`, `APBDIS=1`, `Fixed SOC Pstate=P0`, `Global C-state=Off`** alone unlocked our **11,046.9 tok/s (`4.86 s`) 53K** prefill and **+1.3% to +6.0%** higher `c=4..32` decode!
> - **Single-Socket (1P) EPYC Users** (Supermicro H12SSL, ASRock Rack ROMED8-2T, Gigabyte MZ32, TYAN S8030, etc.): see **[Section 3 of `docs/BIOS-TUNING.md`](docs/BIOS-TUNING.md#3-single-socket-1p-vs-dual-socket-2p-quick-guide)** — apply the exact same BIOS guide (skip `xGMI`), and `scripts/run_dsv41_tp4.sh` now **auto-detects 1P (`NUMA Node 0`) and 2P (`NUMA Node 1`)** automatically!

**No NVLink. No PLX/PEX88096 PCIe Switch. No H100/A100 SXM Tax.**
Full-weight **DeepSeek-V4.1-Flash-1017** (552B MoE, 1M context, DSpark 5-token speculative decoding, Engram CPU offload) running at:
- **Decode:** **`666.2 tok/s`** single-stream (`8.92 ms/step`), **`1,745.4 tok/s`** @ `c=4`, **`2,505.3 tok/s`** @ `c=8`, **`2,905.7 tok/s`** `code` / **`3,291.4 tok/s`** `counting` @ `c=16`, and **`3,487.8 tok/s`** `code` / **`3,913.7 tok/s`** `counting` @ `c=32`
- **Cold Prefill:** **`11,046.9 tok/s`** at `53K` (**`4.86 s`** sub-5s!), **`10,930.9 tok/s`** at `107K` (**`9.82 s`** sub-10s!), **`10,474.7 tok/s`** at `214K`, and **`8,832.5 tok/s`** at `859K (~1M)` (**`97.29 s`** sub-100s!)
- **Pure HBM2e GPU KV Capacity:** **`2.47M–2.93M` tokens (`2.36×–2.80×` full 1M context, 0 OOM)**

All on an ultra-low-cost **4× 80GB watercooled CMP 170HX + AMD EPYC** home-lab server with **$0 spent on a PCIe switch** (works on both **Single-Socket 1P** and **Dual-Socket 2P** EPYC boards — see **[`docs/BIOS-TUNING.md`](docs/BIOS-TUNING.md)**).

> Built on top of [`canoziia/vllm-sm80`](https://github.com/canoziia/vllm-sm80) (`v0.34.1`, Python 3.14) & upstream `vLLM`. Our original cross-RC `pcie_node` patch was merged upstream in [`canoziia/vllm-sm80#8`](https://github.com/canoziia/vllm-sm80/pull/8) (Issue [`#7`](https://github.com/canoziia/vllm-sm80/issues/7)); this release adds:
> 1. **`patches/all_reduce.patch`**: Full **3-regime `pcie_node` decode collectives** — brand-new 2-hop **`RecDoubleAllReduceFinalizePostCollapse`** (`M <= 2`, `9.83 µs` = **1.53× faster** than Ring!), 4-hop **`HDBAllReduce`** (`M = 3..8`, **1.13×–1.33× faster** than Ring!), and 6-hop **`RingAllReduce`** (`M >= 9`).
> 2. **`patches/model.patch`**: **Block-32 INT8 Copy-Engine Ring DMA Reduce-Scatter** (`VLLM_DSV41_PREFILL_RS_INT8=1`, `675.6 µs` vs `1,082.6 µs` BF16 = **1.60× faster**, `0.999974` cosine similarity, verified with 53K needle-in-a-haystack PASS!), pushing `53K` under **5 s**, `107K` under **10 s**, and `~1M` under **100 s**.
> 3. **[`docs/BIOS-TUNING.md`](docs/BIOS-TUNING.md)**: Complete verified **1P & 2P AMD EPYC / HUANANZHI H12D-16D AMI UEFI BIOS Tuning Guide** (`Above 4G`, `IOMMU=Off`, `ACS=Off`, `10-Bit Tag`, `NPS1`, `DF Cstates=Disabled`, `APBDIS=1`, `Fixed SOC Pstate=P0`, `Global C-state=Disabled`).

---

## Evolution: Nov 29 Initial Release → Dec 8 Champion V2 + BIOS Tuned

| Metric | Initial Release (Nov 29) | **Champion V2 + BIOS (Dec 8)** | Total Gain |
|---|---:|---:|---:|
| **53K Cold Prefill** | 8,191.0 tok/s (`6.552 s`) | **11,046.9 tok/s** (**`4.858 s`**) | **+34.9%** |
| **107K Cold Prefill** | 8,694.9 tok/s (`12.345 s`) | **10,930.9 tok/s** (**`9.819 s`**) | **+25.7%** |
| **214K Cold Prefill** | 8,518.0 tok/s (`25.208 s`) | **10,474.7 tok/s** (`20.499 s`) | **+23.0%** |
| **429K Cold Prefill** | 8,132.8 tok/s (`52.828 s`) | **9,871.6 tok/s** (`43.523 s`) | **+21.4%** |
| **859K (~1M) Cold Prefill** | 7,445.7 tok/s (`115.406 s`) | **8,832.5 tok/s** (**`97.285 s`**) | **+18.6%** |
| **`c=1 prose`** | 249.9 tok/s (`8.15 ms`) | **263.1 tok/s** (peak **263.4** / `8.17 ms`) | **+5.4%** |
| **`c=1 code`** | 566.0 tok/s (`9.57 ms`) | **588.6 tok/s** (peak **589.2** / `9.47 ms`) | **+4.1%** |
| **`c=1 counting`** | 655.7 tok/s (`9.06 ms`) | **663.1 tok/s** (peak **666.2** / `8.92 ms`) | **+1.6%** |
| **`c=4 counting`** | — | **1,745.4 tok/s** (`13.72 ms`) | — |
| **`c=8 code`** | 1,923.7 tok/s (`22.86 ms`) | **2,011.5 tok/s** (`22.17 ms`) | **+4.6%** |
| **`c=8 counting`** | 2,446.0 tok/s (`19.60 ms`) | **2,505.3 tok/s** (`19.08 ms`) | **+2.4%** |
| **`c=16 code`** | — | **2,905.7 tok/s** (`30.14 ms`) | — |
| **`c=16 counting`** | — | **3,291.4 tok/s** (`28.63 ms`) | — |
| **`c=32 code`** | 3,263.5 tok/s (`52.94 ms`) | **3,487.8 tok/s** (`49.46 ms`) | **+6.9%** |
| **`c=32 counting`** | 3,768.1 tok/s (`50.94 ms`) | **3,909.2 tok/s** (peak **3,913.7** / `48.15 ms`) | **+3.9%** |
| **Pure GPU KV Cache** | `2.20 GB/GPU` | **`2.70 GB/GPU` (`2.47M–2.93M` tokens)** | **+22.7%** |

---

## Hardware Configuration

| Hardware Item | Our Ultra-Budget Rig | Typical Enterprise 4× A100/H100 Rig |
|---|---|---|
| **GPUs (320 GB HBM2e)** | **4× unlocked 80GB CMP 170HX** (GA100 silicon, 124–126 SMs unlocked, watercooled 35–46°C, 1728 MHz HBM2e = `2.21 TB/s`, 300W PL) | 4× A100 80GB PCIe / SXM or 4× H100 80GB |
| **Motherboard & CPU** | **HUANANZHI H12D-16D** + **Dual AMD EPYC 7532** (used server pulls) | Supermicro / Dell 4U EPYC / Xeon server |
| **PCIe Interconnect** | **Direct CPU PCIe 4.0 x16 (`16 GT/s`, `NODE` topology)** — **$0 spent on PEX88096 switch or NVLink** | Expensive PLX/PEX88096 switch board or NVLink baseboard |
| **System RAM** | **512 GB DDR4-3200 ECC** (16×32GB, all 8 channels/socket; NUMA Node 1 pinned exclusively for `188.8 GiB` Engram tables) | 512 GB–1 TB DDR4/DDR5 |

---

## Verified Benchmark Results (`DeepSeek-V4.1-Flash-1017`, `max_tokens=500`, `exact_token_ids=true`)

Measured via upstream `benchmark-vllm.mjs` (`exact_token_ids=true`, unique `cache_salt`, `cached_tokens=0` on cold prefill, `300 W` PL, `performance` governor, `kernel.numa_balancing=0`, and full [EPYC BIOS tuning](docs/BIOS-TUNING.md) including `DF Cstates=Disabled`, `APBDIS=1`, `Fixed SOC Pstate=P0`, `Global C-state=Disabled`).

### 1. Decode Throughput & Step Latency (`full_batch_tok_s` / `step_ms`)

| Concurrency `c` | `prose` | `code` | `counting` | Stock TEP4 Before → Latest `tp4_fused` + 3-Regime `pcie_node` + BIOS |
|---:|---|---|---|---:|
| **1** | **263.1** (`8.18 ms`, acc 2.15; peak **263.4**) | **588.6** (`9.48 ms`, acc 5.48; peak **589.2**) | **663.1** (`8.96 ms`, acc 5.88; peak **666.2**, `8.92 ms`) | `290 → 666.2` (**+130%**) |
| **2** | **398.8** (`9.51 ms`, acc 1.91; peak **407.1**) | **861.6** (`12.61 ms`, acc 5.44) | **1,053.5** (`11.33 ms`, acc 5.88; peak **1,056.4**) | `404 → 1,056.4` (**+161%**) |
| **4** | **698.2** (`11.03 ms`, acc 1.93) | **1,434.3** (`15.48 ms`, acc 5.48) | **1,745.4** (`13.72 ms`, acc 5.88) | `568 → 1,745.4` (**+207%**) |
| **6** | **956.5** (`12.57 ms`, acc 2.00) | **1,730.6** (`18.98 ms`, acc 5.43) | **2,084.7** (`17.24 ms`, acc 5.88) | `625 → 2,084.7` (**+234%**) |
| **8** | **1,121.8** (`12.91 ms`, acc 1.81) | **2,011.5** (`22.17 ms`, acc 5.51) | **2,505.3** (`19.08 ms`, acc 5.88) | Beats 4× A100 (`2,310`) |
| **16** | **1,392.6** (`19.40 ms`, acc 1.69) | **2,905.7** (`30.14 ms`, acc 5.42) | **3,291.4** (`28.63 ms`, acc 5.81) | — |
| **32** | **1,860.8** (`28.36 ms`, acc 1.66) | **3,487.8** (`49.46 ms`, acc 5.37) | **3,909.2** (`48.22 ms`, acc 5.81; peak **3,913.7**) | Beats 4× A100 (`3,457`) |

### 2. Cold Prefill (`c=1`, `cached_tokens=0`, `VLLM_DSV41_PREFILL_RS_INT8=1`, BIOS-Tuned)

| Prompt Tokens | TTFT (s) | Prefill (`tok/s`) | Speedup vs Nov 29 |
|---:|---:|---:|---:|
| **53,669** | **4.858** | **11,046.9** | **+34.9%** |
| **107,334** | **9.819** | **10,930.9** | **+25.7%** |
| 214,719 | **20.499** | **10,474.7** | **+23.0%** |
| 429,644 | **43.523** | **9,871.6** | **+21.4%** |
| **859,272 (~1M)** | **97.285** | **8,832.5** | **+18.6%** |

> **Long-Context Accuracy Verification (`RS_INT8`):** Block-32 symmetric INT8 Reduce-Scatter matches BF16 with **`0.999974` cosine similarity** (same Block-32 INT8 scheme upstream already uses for `AllGather` and `DP3×EP6` `ReduceScatter`) and passes a 53K-token Needle-in-a-Haystack exact-passcode retrieval test (`Pass: True`). Set `PREFILL_RS_INT8=0` to revert to BF16 Reduce-Scatter (`~10.08K` @ 107K / `~8.33K` @ ~1M) at any time.

---

## The Secret Sauce: EPYC Rome `NODE` Cross-NBIO Physics & Microbenchmarks

On AMD EPYC (Family 23 Rome) motherboards without a PCIe switch, all 4 GPUs sit on 4 separate NBIO root complexes (`NODE` topology) with a **~35 KB per-link bidirectional posted-write credit window**:

### 1. Decode Collectives: 3-Regime `RecDouble (M≤2) → 4-hop HDB (M=3..8) → 6-hop Ring (M≥9)`

Measured via CUDA Graph microbenchmark on 4× CMP 170HX + EPYC 7532 (`hidden=5120`, `BF16`):

| Rows `M` | 2-hop `RecDouble` (PC / Fin) | **4-hop `HDB` (PC / Fin)** | 6-hop `Ring` (PC / Fin) | Optimal Regime (`pcie_node`) |
|---:|---:|---:|---:|---|
| **1** | **7.91 / 9.83 µs** | 10.71 / 12.51 µs | 14.17 / 15.04 µs | **2-hop `RecDouble` (`1.79×` PC / `1.53×` Fin)** |
| **2** | **8.46 / 12.64 µs** | 10.66 / 12.32 µs | 14.31 / 15.03 µs | **2-hop `RecDouble` (`1.69×` PC / `1.19×` Fin)** |
| **3** | 17.02 µs (cliff) | **11.10 / 12.62 µs** | 14.76 / 15.57 µs | **4-hop `HDB` (`1.33×` PC / `1.23×` Fin)** |
| **4** | 30.09 µs | **11.68 / 13.03 µs** | 15.15 / 15.89 µs | **4-hop `HDB` (`1.30×` PC / `1.22×` Fin)** |
| **6 (`c=1`)** | 51.68 µs | **12.51 / 14.09 µs** | 16.12 / 16.50 µs | **4-hop `HDB` (`1.29×` PC / `1.17×` Fin)** |
| **8** | 91.82 µs | **14.63 / 15.29 µs** | 16.66 / 17.29 µs | **4-hop `HDB` (`1.14×` PC / `1.13×` Fin)** |
| **12 (`c=2`)** | — | 26.69 µs (cliff) | **18.00 / 18.39 µs** | **6-hop `Ring`** (unidir never stalls NBIO) |
| **191 (`c=32`)** | — | 527.7 µs | **163.66 / 170.39 µs** | **6-hop `Ring`** (`18.2 GB/s` vs NCCL `196.2 µs`) |

### 2. Prefill Collectives: Unidirectional Copy-Engine Ring DMA + Block-32 INT8 (`M=3072`, `H=5120`)

| Collective (`M=3072`) | Unidir DMA (`bidir=0`) | Bidir DMA (`bidir=1`) | PyNCCL Ring | Finding on EPYC Rome `NODE` |
|---|---:|---:|---:|---|
| `AllGather` BF16 | **1,048.1 µs (`22.5 GB/s`)** | 1,899.0 µs (`12.4 GB/s`) | 1,346.2 µs | Unidir beats Bidir **1.81×** & NCCL **1.28×** |
| `AllGather` Block-32 INT8 | **590.0 µs (`21.2 GB/s`)** | 739.3 µs (`17.0 GB/s`) | — | Enabled by default upstream |
| `ReduceScatter` BF16 | 1,082.6 µs (`21.8 GB/s`) | 1,150.2 µs (`20.5 GB/s`) | 1,362.0 µs | Upstream Pure TP4 default |
| **`ReduceScatter` Block-32 INT8** | **675.6 µs (`18.6 GB/s`)** | 1,114.9 µs (`11.2 GB/s`) | — | **`patches/model.patch`: 1.60× faster (+6–7% E2E prefill!)** |

### 3. BIOS, Host OS & NUMA Tuning (`docs/BIOS-TUNING.md` & `scripts/run_dsv41_tp4.sh`)
- **AMI UEFI BIOS Update & Tuning ([`docs/BIOS-TUNING.md`](docs/BIOS-TUNING.md)):** Update to latest board BIOS first, then set `Above 4G Decoding=Enabled`, `IOMMU=Disabled`, `ACS=Disabled`, `PCIe 10-Bit Tag=Enabled`, `ASPM=Disabled`, `NPS1` (mandatory for `188.8 GiB` Engram — never `NPS4`!), `4-link xGMI=18 Gbps` *(2P only; skip on 1P)*, `DF Cstates=Disabled`, `APBDIS=1`, `Fixed SOC Pstate=P0` (locks `FCLK=1600 MHz`), `Global C-state Control=Disabled` (`cpuidle=none`).
- **Auto-Detected 1P / 2P NUMA Pinning:** `scripts/run_dsv41_tp4.sh` automatically detects the GPU NUMA node (`Node 0` on Single-Socket 1P, `Node 1` on H12D-16D 2P), local CPU list, and `ENGRAM_CPU_THREADS = physical_cores / 4` (e.g. `8` on 32-core EPYC = 4 ranks × 8 threads 1:1 on all 32 physical cores).
- **Fine-Grained Lamport Column AllGather:** `VLLM_DSV41_AMPERE_COLUMN_GATHER_MAX_ROW_BYTES=8192` + `VLLM_DSV41_AMPERE_AG_MAX_BYTES=16384` (keeps 64 KB `lm_head` & large gathers on NCCL Ring while accelerating small Engram & Indexer gathers under 16 KB).
- **Host Kernel Tuning:** CPU `performance` governor, `kernel.numa_balancing=0`, `vm.swappiness=1`, `GPU_POWER_LIMIT=300` (set `GPU_POWER_LIMIT=0` on air-cooled GPUs).

---

## Quick Start (1-Command Deploy on `ghcr.io/canoziia/vllm-sm80:latest` — 1P & 2P Auto-Detected)

> **Step 0 (Mandatory):** Update & tune your BIOS first and verify `nvidia-smi topo -p2p r` is **4×4 all `OK`** using **[`docs/BIOS-TUNING.md`](docs/BIOS-TUNING.md)** — or just copy-paste the **[AI One-Click Prompt](#-one-click-ai-auto-configuration-prompt---ai-一键自动优化提示词)** at the top of this page!

```bash
git clone https://github.com/hiddendevj/epyc-4x170hx-deepseek-v41.git
cd epyc-4x170hx-deepseek-v41

# 1. Verify BIOS & PCIe P2P (must be 4x4 all "OK", and all 4 GPUs on the same NUMA node):
nvidia-smi topo -p2p r && nvidia-smi topo -m

# 2. Auto-detect launch (works out-of-the-box for BOTH Single-Socket 1P and Dual-Socket 2P!):
MODEL_ROOT=/mnt/disk-7t/models \
VLLM_API_KEY=your-secret-key \
bash scripts/run_dsv41_tp4.sh

# Optional manual overrides:
#   Single-Socket 1P (32C): NUMA_MEMS=0 NUMA_CPUS=0-63 ENGRAM_CPU_THREADS=8 ...
#   Dual-Socket 2P (H12D):  NUMA_MEMS=1 NUMA_CPUS=32-63,96-127 ENGRAM_CPU_THREADS=8 ...
#   Air-cooled GPUs:        GPU_POWER_LIMIT=0 ...
```

---

# 中文说明：极低成本打造 666 tok/s 解码 + 11.0K 万级 Prefill（近 1M 跑进百秒！）满血 DeepSeek-V4.1-Flash

> [!IMPORTANT]
> **⚠️ 强烈提醒：先更新 & 调优 BIOS，再跑分！**
> 1. **装机/调优第 0 步就是检查主板 BIOS 版本并完成调优**（详看 👉 **[`docs/BIOS-TUNING.md`](docs/BIOS-TUNING.md)**）。早期出厂 BIOS 常缺 `Above 4G` / `ACS` / `DF Cstates` / `APBDIS` 选项或存在掉卡 Bug；未打通 P2P（`p2p r` 出现 `CNS`）或误用 `NPS4` 会导致性能直接腰斩 **30%–50%+**！
> 2. **单路（1P）用户同样完全支持（甚至拓扑更清爽！）**：超微 H12SSL / 永擎 ROMED8-2T / 技嘉 MZ32 / 泰安 S8030 等单路 128 通道 EPYC 主板（需 ≥256 GB 内存 + `NPS1`），除**跳过 `4-link xGMI`** 外其余 BIOS 项完全照做；且本仓库启动脚本 `scripts/run_dsv41_tp4.sh` 已支持**单路 1P / 双路 2P 全自动识别**（详见 **[单路 1P 专属指引](docs/BIOS-TUNING.md#三单路1p用户专属指引超微-h12ssl--永擎-romed8-2t--技嘉-mz32--泰安-s8030-等)**）。
> 3. **懒人一键配置**：直接复制本文最顶部的 **[🤖 AI 一键自动优化提示词](#-one-click-ai-auto-configuration-prompt---ai-一键自动优化提示词)** 发给 Claude Code / Cursor / Antigravity / Codex，即可自动完成硬件体检、单/双路 BIOS 审计、Linux 系统调优与一键部署！

**不要 NVLink！不要昂贵的 PEX88096 交换板！不要几十万的 H100/A100 整机！**

只需一套极致性价比的硬件组合（单路/双路 EPYC 均可）：
- **主板 & CPU：** 华南金牌 H12D-16D + 双路 **AMD EPYC 7532** + 512 GB DDR4-3200 ECC（或任意**单路 1P EPYC** + ≥256 GB 内存，完整 BIOS 配置见 👉 **[`docs/BIOS-TUNING.md`](docs/BIOS-TUNING.md)**）
- **显卡：** **4× 解锁 80GB 水冷 CMP 170HX**（GA100 解锁 124–126 SM，满载 35–46°C，1728 MHz HBM2e `2.21 TB/s`，300W 功耗墙，全部直插同一颗 EPYC 的 4 条 PCIe 4.0 x16，`NODE` 拓扑）

基于 12 月 7 日最新版 **`ghcr.io/canoziia/vllm-sm80:latest`**（已合入我们此前提交的 `pcie_node` PR `#8`），叠加本仓库全新实测验证的三项软硬协同优化：
1. **`patches/all_reduce.patch`（全三段无碰撞 Decode 集合通信）**：新增 2 跳 **`RecDoubleAllReduceFinalizePostCollapse`**（`M=1` 仅 **`9.83 µs`**，快 **1.53×**）+ 4 跳 **`HDBAllReduce`** 覆盖 `M=3..8`（快 **1.13×–1.33×**）+ 6 跳单向 **`RingAllReduce`** 覆盖 `M≥9`；
2. **`patches/model.patch`（Prefill 单向 Copy-Engine 环形 DMA Block-32 INT8 Reduce-Scatter）**：将 40 层 Prefill `Reduce-Scatter` 从 BF16 `1,082.6 µs` 压至 INT8 **`675.6 µs`（快 1.60×，余弦相似度 `0.999974`，53K 大海捞针精确通过）**；
3. **[`docs/BIOS-TUNING.md`](docs/BIOS-TUNING.md)（单路 1P / 双路 2P EPYC BIOS 全套低延迟调优）**：先更新主板最新 BIOS，开启 `Above 4G` + `10-Bit Tag` + `NPS1`（切忌 `NPS4`！），关闭 `IOMMU` / `ACS` / `ASPM` / `DF Cstates` / `Global C-state`，锁定 `APBDIS=1` + `Fixed SOC Pstate=P0`（锁定 `FCLK=1600 MHz`），53K 冷启动 Prefill 直接突破 **1.1 万 tok/s（4.86 秒）**！

配合 GPU 所在 NUMA 节点物理核 1:1 绑定与 `numa_balancing=0`，跑官方原生满血 **`DeepSeek-V4.1-Flash-1017`**（552B MoE + 1M 上下文 + DSpark 5-token 投机解码 + Engram CPU 卸载）：

- **冷启动 Prefill（全面破万、53K 破 5 秒 / 107K 破 10 秒 / 近 1M 跑进 100 秒内，较初版暴涨 +18.6% ~ +34.9%）：**
  - **`53K`：`11,046.9 tok/s`**（**`4.858 s` 突破 5 秒 & 1.1 万大关！** **+34.9%**）
  - **`107K`：`10,930.9 tok/s`**（**`9.819 s` 稳破 10 秒大关**，**+25.7%**）
  - `214K`：**`10,474.7 tok/s`**（`20.499 s`，**+23.0%**）
  - `429K`：**`9,871.6 tok/s`**（`43.523 s`，**+21.4%**）
  - **`859K（近 1M）`：`8,832.5 tok/s`**（**`97.285 s` 稳破百秒大关**，**+18.6%**）
- **单路 Decode (`c=1`)：** `counting` 峰值 **`666.2 tok/s`**（`8.92 ms`）/ `code` 峰值 **`589.2 tok/s`**（`9.47 ms`）/ `prose` 峰值 **`263.4 tok/s`**（`8.17 ms`）
- **中高并发 Decode：** `c=4 counting` **`1,745.4 tok/s`**、`c=6 prose` **`956.5 tok/s`**、`c=8 counting` **`2,505.3 tok/s`**、`c=16 code` **`2,905.7 tok/s`** / `counting` **`3,291.4 tok/s`**、`c=32 code` **`3,487.8 tok/s`** / `counting` **`3,913.7 tok/s`**
- **纯 HBM2e GPU KV 容量：** `2.70 GB/卡` → **`247万–293万 tokens`**（2.36×–2.80× 满 1M 上下文，0 OOM）

一键启动方法见上方 Quick Start（支持单/双路全自动适配），或直接复制顶部 AI 提示词一键搞定，完整 BIOS 调优详见 **[`docs/BIOS-TUNING.md`](docs/BIOS-TUNING.md)**。

## Credits & License
- Upstream engine & SM80 optimizations: [`canoziia/vllm-sm80`](https://github.com/canoziia/vllm-sm80) and [`vllm-project/vllm`](https://github.com/vllm-project/vllm)
- Independent 4× A100 80GB PCIe reproduction: `@fouvy` on [`canoziia/vllm-sm80#8`](https://github.com/canoziia/vllm-sm80/pull/8)
- License: Apache-2.0
