# 666 tok/s Decode & 11.0K tok/s Cold Prefill (Sub-100s ~1M) DeepSeek-V4.1-Flash on Budget 4× 80GB CMP 170HX + EPYC

![DeepSeek-V4.1-Flash-1017 Benchmark Banner](assets/hero-benchmark.jpg)

**No NVLink. No PLX/PEX88096 PCIe Switch. No H100/A100 SXM Tax.**
Full-weight **DeepSeek-V4.1-Flash-1017** (552B MoE, 1M context, DSpark 5-token speculative decoding, Engram CPU offload) running at:
- **Decode:** **`666.2 tok/s`** single-stream (`8.92 ms/step`), **`1,745.4 tok/s`** @ `c=4`, **`2,505.3 tok/s`** @ `c=8`, **`2,905.7 tok/s`** `code` / **`3,291.4 tok/s`** `counting` @ `c=16`, and **`3,487.8 tok/s`** `code` / **`3,913.7 tok/s`** `counting` @ `c=32`
- **Cold Prefill:** **`11,046.9 tok/s`** at `53K` (**`4.86 s`** sub-5s!), **`10,930.9 tok/s`** at `107K` (**`9.82 s`** sub-10s!), **`10,474.7 tok/s`** at `214K`, and **`8,832.5 tok/s`** at `859K (~1M)` (**`97.29 s`** sub-100s!)
- **Pure HBM2e GPU KV Capacity:** **`2.47M–2.93M` tokens (`2.36×–2.80×` full 1M context, 0 OOM)**

All on an ultra-low-cost **4× 80GB watercooled CMP 170HX + Dual AMD EPYC 7532** home-lab server with **$0 spent on a PCIe switch** (see our complete verified **[HUANANZHI H12D-16D / AMD EPYC BIOS Tuning Guide](docs/BIOS-TUNING.md)**).

> Built on top of [`canoziia/vllm-sm80`](https://github.com/canoziia/vllm-sm80) (`v0.34.1`, Python 3.14) & upstream `vLLM`. Our original cross-RC `pcie_node` patch was merged upstream in [`canoziia/vllm-sm80#8`](https://github.com/canoziia/vllm-sm80/pull/8) (Issue [`#7`](https://github.com/canoziia/vllm-sm80/issues/7)); this release adds:
> 1. **`patches/all_reduce.patch`**: Full **3-regime `pcie_node` decode collectives** — brand-new 2-hop **`RecDoubleAllReduceFinalizePostCollapse`** (`M <= 2`, `9.83 µs` = **1.53× faster** than Ring!), 4-hop **`HDBAllReduce`** (`M = 3..8`, **1.13×–1.33× faster** than Ring!), and 6-hop **`RingAllReduce`** (`M >= 9`).
> 2. **`patches/model.patch`**: **Block-32 INT8 Copy-Engine Ring DMA Reduce-Scatter** (`VLLM_DSV41_PREFILL_RS_INT8=1`, `675.6 µs` vs `1,082.6 µs` BF16 = **1.60× faster**, `0.999974` cosine similarity, verified with 53K needle-in-a-haystack PASS!), pushing `53K` under **5 s**, `107K` under **10 s**, and `~1M` under **100 s**.
> 3. **[`docs/BIOS-TUNING.md`](docs/BIOS-TUNING.md)**: Complete verified **HUANANZHI H12D-16D / AMD EPYC 7532 AMI UEFI BIOS Tuning Guide** (`Above 4G`, `IOMMU=Off`, `ACS=Off`, `10-Bit Tag`, `NPS1`, `xGMI=18G`, `DF Cstates=Disabled`, `APBDIS=1`, `Fixed SOC Pstate=P0`, `Global C-state=Disabled`).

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
- **AMI UEFI BIOS Tuning ([`docs/BIOS-TUNING.md`](docs/BIOS-TUNING.md)):** `Above 4G Decoding=Enabled`, `IOMMU=Disabled`, `ACS=Disabled`, `PCIe 10-Bit Tag=Enabled`, `ASPM=Disabled`, `NPS1` (mandatory for `188.8 GiB` Engram — never `NPS4`!), `4-link xGMI=18 Gbps`, `DF Cstates=Disabled`, `APBDIS=1`, `Fixed SOC Pstate=P0` (locks `FCLK=1600 MHz`), `Global C-state Control=Disabled` (`cpuidle=none`).
- **Full NUMA Node 1 Pinning:** `--cpuset-cpus="32-63,96-127" --cpuset-mems="1"` + `VLLM_DSV41_ENGRAM_NUMA_INTERLEAVE=0` + `VLLM_DSV41_ENGRAM_CPU_THREADS=8` (4 ranks × 8 threads = 1:1 on all 32 physical cores of Socket 1).
- **Fine-Grained Lamport Column AllGather:** `VLLM_DSV41_AMPERE_COLUMN_GATHER_MAX_ROW_BYTES=8192` + `VLLM_DSV41_AMPERE_AG_MAX_BYTES=16384` (keeps 64 KB `lm_head` & large gathers on NCCL Ring while accelerating small Engram & Indexer gathers under 16 KB).
- **Host Kernel Tuning:** CPU `performance` governor, `kernel.numa_balancing=0`, `vm.swappiness=1`, `nvidia-smi -pl 300`.

---

## Quick Start (1-Command Deploy on `ghcr.io/canoziia/vllm-sm80:latest`)

> First verify your BIOS & 4×4 P2P matrix (`nvidia-smi topo -p2p r` all `OK`) using **[`docs/BIOS-TUNING.md`](docs/BIOS-TUNING.md)**.

```bash
git clone https://github.com/hiddendevj/epyc-4x170hx-deepseek-v41.git
cd epyc-4x170hx-deepseek-v41

# 1. Check which NUMA node & CPUs own your 4 GPUs:
nvidia-smi topo -m

# 2. Launch (adjust MODEL_ROOT, NUMA_CPUS, NUMA_MEMS, VLLM_API_KEY as needed):
MODEL_ROOT=/mnt/disk-7t/models \
NUMA_CPUS=32-63,96-127 \
NUMA_MEMS=1 \
VLLM_API_KEY=your-secret-key \
bash scripts/run_dsv41_tp4.sh
```

---

# 中文说明：极低成本打造 666 tok/s 解码 + 11.0K 万级 Prefill（近 1M 跑进百秒！）满血 DeepSeek-V4.1-Flash

**不要 NVLink！不要昂贵的 PEX88096 交换板！不要几十万的 H100/A100 整机！**

只需一套极致性价比的捡漏硬件组合：
- **主板 & CPU：** 华南金牌 H12D-16D + 双路 **AMD EPYC 7532** + 512 GB DDR4-3200 ECC（完整实测 BIOS 配置见 👉 **[`docs/BIOS-TUNING.md`](docs/BIOS-TUNING.md)**）
- **显卡：** **4× 解锁 80GB 水冷 CMP 170HX**（GA100 解锁 124–126 SM，满载 35–46°C，1728 MHz HBM2e `2.21 TB/s`，300W 功耗墙，全部直插第二颗 EPYC 的 4 条 PCIe 4.0 x16，`NODE` 拓扑）

基于 12 月 7 日最新版 **`ghcr.io/canoziia/vllm-sm80:latest`**（已合入我们此前提交的 `pcie_node` PR `#8`），叠加本仓库全新实测验证的三项软硬协同优化：
1. **`patches/all_reduce.patch`（全三段无碰撞 Decode 集合通信）**：新增 2 跳 **`RecDoubleAllReduceFinalizePostCollapse`**（`M=1` 仅 **`9.83 µs`**，快 **1.53×**）+ 4 跳 **`HDBAllReduce`** 覆盖 `M=3..8`（快 **1.13×–1.33×**）+ 6 跳单向 **`RingAllReduce`** 覆盖 `M≥9`；
2. **`patches/model.patch`（Prefill 单向 Copy-Engine 环形 DMA Block-32 INT8 Reduce-Scatter）**：将 40 层 Prefill `Reduce-Scatter` 从 BF16 `1,082.6 µs` 压至 INT8 **`675.6 µs`（快 1.60×，余弦相似度 `0.999974`，53K 大海捞针精确通过）**；
3. **[`docs/BIOS-TUNING.md`](docs/BIOS-TUNING.md)（华南 H12D-16D / EPYC 7532 BIOS 全套低延迟调优）**：`Above 4G` + `IOMMU/ACS/ASPM Disabled` + `10-Bit Tag` + `NPS1`（切忌 `NPS4`！）+ `xGMI 18 Gbps` + `DF Cstates=Disabled` + `APBDIS=1` + `Fixed SOC Pstate=P0`（锁定 `FCLK=1600 MHz`）+ `Global C-state=Disabled`，53K 冷启动 Prefill 直接突破 **1.1 万 tok/s（4.86 秒）**！

配合 NUMA Node 1 32 物理核 1:1 绑定与 `numa_balancing=0`，跑官方原生满血 **`DeepSeek-V4.1-Flash-1017`**（552B MoE + 1M 上下文 + DSpark 5-token 投机解码 + Engram CPU 卸载）：

- **冷启动 Prefill（全面破万、53K 破 5 秒 / 107K 破 10 秒 / 近 1M 跑进 100 秒内，较初版暴涨 +18.6% ~ +34.9%）：**
  - **`53K`：`11,046.9 tok/s`**（**`4.858 s` 突破 5 秒 & 1.1 万大关！** **+34.9%**）
  - **`107K`：`10,930.9 tok/s`**（**`9.819 s` 稳破 10 秒大关**，**+25.7%**）
  - `214K`：**`10,474.7 tok/s`**（`20.499 s`，**+23.0%**）
  - `429K`：**`9,871.6 tok/s`**（`43.523 s`，**+21.4%**）
  - **`859K（近 1M）`：`8,832.5 tok/s`**（**`97.285 s` 稳破百秒大关**，**+18.6%**）
- **单路 Decode (`c=1`)：** `counting` 峰值 **`666.2 tok/s`**（`8.92 ms`）/ `code` 峰值 **`589.2 tok/s`**（`9.47 ms`）/ `prose` 峰值 **`263.4 tok/s`**（`8.17 ms`）
- **中高并发 Decode：** `c=4 counting` **`1,745.4 tok/s`**、`c=6 prose` **`956.5 tok/s`**、`c=8 counting` **`2,505.3 tok/s`**、`c=16 code` **`2,905.7 tok/s`** / `counting` **`3,291.4 tok/s`**、`c=32 code` **`3,487.8 tok/s`** / `counting` **`3,913.7 tok/s`**
- **纯 HBM2e GPU KV 容量：** `2.70 GB/卡` → **`247万–293万 tokens`**（2.36×–2.80× 满 1M 上下文，0 OOM）

一键启动方法见上方 Quick Start，BIOS 调优详见 **[`docs/BIOS-TUNING.md`](docs/BIOS-TUNING.md)**，开箱即用。

## Credits & License
- Upstream engine & SM80 optimizations: [`canoziia/vllm-sm80`](https://github.com/canoziia/vllm-sm80) and [`vllm-project/vllm`](https://github.com/vllm-project/vllm)
- Independent 4× A100 80GB PCIe reproduction: `@fouvy` on [`canoziia/vllm-sm80#8`](https://github.com/canoziia/vllm-sm80/pull/8)
- License: Apache-2.0
