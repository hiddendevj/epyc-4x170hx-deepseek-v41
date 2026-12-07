# 666 tok/s & 3,914 tok/s (`c=32`) DeepSeek-V4.1-Flash (1M Context) on a Budget 4× 80GB CMP 170HX + EPYC Rig

![DeepSeek-V4.1-Flash-1017 Benchmark Banner](assets/hero-benchmark.jpg)

**No NVLink. No PLX/PEX88096 PCIe Switch. No H100/A100 SXM Tax.**
Full-weight **DeepSeek-V4.1-Flash-1017** (552B MoE, 1M context, DSpark 5-token speculative decoding, Engram CPU offload) running at **666.2 tok/s single-stream (`8.92 ms/step`)**, **589.2 tok/s `code` (`9.47 ms/step`)**, **263.4 tok/s `prose` (`8.17 ms/step`)**, **3,913.7 tok/s @ `c=32`**, and **10,374 tok/s cold prefill (`8,326 tok/s` at ~1M)** with **`2.47M–2.93M` pure HBM2e GPU KV tokens (`2.36×–2.80×` full 1M context)** on an ultra-low-cost **4× 80GB watercooled CMP 170HX + Dual EPYC 7532** home-lab server.

> Built on top of [`canoziia/vllm-sm80`](https://github.com/canoziia/vllm-sm80) (`v0.34.1`, Python 3.14) & upstream `vLLM`. Our original cross-RC `pcie_node` patch was merged upstream in [`canoziia/vllm-sm80#8`](https://github.com/canoziia/vllm-sm80/pull/8) (Issue [`#7`](https://github.com/canoziia/vllm-sm80/issues/7)); this release adds a **12-line 3-regime `RecDouble + 4-hop HDB + 6-hop Ring` patch** (`patches/all_reduce.patch`) plus fine-grained Engram/Indexer Lamport AllGather, Copy-Engine Ring DMA prefill, and host NUMA/C-state tuning.

---

## What's New (Dec 2026 Release vs Nov 2026 Initial Release)

| Metric | Initial Release (Nov 29) | **Latest Release (Dec 7)** | Delta |
|---|---:|---:|---:|
| **53K Cold Prefill** | 8,191.0 tok/s (`6.552 s`) | **10,047.8 tok/s** (peak **10,374.1** / `5.173 s`) | **+22.7% (+26.7% peak)** |
| **107K Cold Prefill** | 8,694.9 tok/s (`12.345 s`) | **10,082.3 tok/s** (`10.646 s`) | **+16.0%** |
| **214K Cold Prefill** | 8,518.0 tok/s (`25.208 s`) | **9,874.0 tok/s** (`21.746 s`) | **+15.9%** |
| **429K Cold Prefill** | 8,132.8 tok/s (`52.828 s`) | **9,248.7 tok/s** (`46.455 s`) | **+13.7%** |
| **859K (~1M) Cold Prefill** | 7,445.7 tok/s (`115.406 s`) | **8,325.6 tok/s** (`103.208 s`) | **+11.8%** |
| **`c=1 prose`** | 249.9 tok/s (`8.15 ms`) | **262.5 tok/s** (peak **263.4** / `8.17 ms`) | **+5.0% (+5.4% peak)** |
| **`c=1 code`** | 566.0 tok/s (`9.57 ms`) | **587.4 tok/s** (peak **589.2** / `9.47 ms`) | **+3.8% (+4.1% peak)** |
| **`c=1 counting`** | 655.7 tok/s (`9.06 ms`) | **662.5 tok/s** (peak **666.2** / `8.92 ms`) | **+1.0% (+1.6% peak)** |
| **`c=16 counting`** | 3,181.2 tok/s (`30.16 ms`) | **3,249.9 tok/s** (`28.99 ms`) | **+2.2%** |
| **`c=32 code`** | 3,263.5 tok/s (`52.94 ms`) | **3,434.5 tok/s** (`50.23 ms`) | **+5.2%** |
| **`c=32 counting`** | 3,768.1 tok/s (`50.94 ms`) | **3,913.7 tok/s** (`48.15 ms`) | **+3.9%** |
| **Pure GPU KV Cache** | `2.20 GB/GPU` | **`2.70 GB/GPU` (`2.47M–2.93M` tokens, `2.36×–2.80× 1M`)** | **+22.7%** |

---

## Hardware Configuration

| Hardware Item | Our Ultra-Budget Rig | Typical Enterprise 4× A100/H100 Rig |
|---|---|---|
| **GPUs (320 GB HBM2e)** | **4× unlocked 80GB CMP 170HX** (GA100 silicon, 124–126 SMs unlocked, watercooled 35–46°C, 1728 MHz HBM2e = `2.21 TB/s`, 300W PL) | 4× A100 80GB PCIe / SXM or 4× H100 80GB |
| **Motherboard & CPU** | **HUANANZHI H12D-16D** + **Dual AMD EPYC 7532** (used server pulls) | Supermicro / Dell 4U EPYC / Xeon server |
| **PCIe Interconnect** | **Direct CPU PCIe 4.0 x16 (`16 GT/s`, `NODE` topology)** — **$0 spent on PEX88096 switch or NVLink** | Expensive PLX/PEX88096 switch board or NVLink baseboard |
| **System RAM** | **512 GB DDR4 ECC** (`256 GB` NUMA Node 1 pinned exclusively for `188.8 GiB` Engram host tables) | 512 GB–1 TB DDR4/DDR5 |

---

## Verified Benchmark Results (`DeepSeek-V4.1-Flash-1017`, `max_tokens=500`, `exact_token_ids=true`)

All measurements below were captured in a single continuous 26-point run via upstream `benchmark-vllm.mjs` (`exact_token_ids=true`, unique `cache_salt`, `cached_tokens=0` on cold prefill, `300 W` PL, `performance` governor, Node 1 C2 disabled).

### 1. Decode Throughput & Step Latency (`full_batch_tok_s` / `step_ms`)

| Concurrency `c` | `prose` | `code` | `counting` | Stock TEP4 Before → Latest `tp4_fused` + 3-Regime `pcie_node` |
|---:|---|---|---|---:|
| **1** | **262.5** (`8.19 ms`, acc 2.15; peak **263.4**) | **587.4** (`9.49 ms`, acc 5.48; peak **589.2**) | **662.5** (`8.97 ms`, acc 5.88; peak **666.2**, `8.92 ms`) | `290 → 666.2` (**+130%**) |
| **2** | **407.1** (`9.68 ms`, acc 1.98) | **855.9** (`12.69 ms`, acc 5.44) | **1,053.1** (`11.34 ms`, acc 5.88) | `404 → 1,053.1` (**+161%**) |
| **4** | **666.4** (`11.85 ms`, acc 1.99) | **1,308.2** (`16.95 ms`, acc 5.53) | **1,686.3** (`14.20 ms`, acc 5.88; R2 **1,724.8**) | `568 → 1,724.8` (**+204%**) |
| **6** | **902.4** (`12.35 ms`, acc 1.86) | **1,590.1** (`20.66 ms`, acc 5.42; R1 **1,722.1**) | **2,055.3** (`17.43 ms`, acc 5.88; peak **2,076.2**) | `625 → 2,076.2` (**+232%**) |
| **8** | **1,116.3** (`12.58 ms`, acc 1.76) | **1,968.6** (`22.71 ms`, acc 5.52; peak **1,991.7**) | **2,488.2** (`19.27 ms`, acc 5.88) | Beats 4× A100 (`2,310`) |
| **16** | **1,384.7** (`19.44 ms`, acc 1.68) | **2,704.1** (`31.29 ms`, acc 5.31; R1 **2,737.0**) | **3,249.9** (`28.99 ms`, acc 5.81) | — |
| **32** | **1,846.5** (`28.26 ms`, acc 1.63) | **3,434.5** (`50.23 ms`, acc 5.36) | **3,913.7** (`48.15 ms`, acc 5.81) | Beats 4× A100 (`3,457`) |

### 2. Cold Prefill (`c=1`, `cached_tokens=0`)

| Prompt Tokens | TTFT (s) | Prefill (`tok/s`) | Speedup vs Nov 29 |
|---:|---:|---:|---:|
| 53,669 | 5.341 (peak 5.173) | **10,047.8** (peak **10,374.1**) | **+22.7% (+26.7% peak)** |
| 107,334 | 10.646 | **10,082.3** | **+16.0%** |
| 214,719 | 21.746 | **9,874.0** | **+15.9%** |
| 429,644 | 46.455 | **9,248.7** | **+13.7%** |
| **859,272 (~1M)** | 103.208 | **8,325.6** | **+11.8%** |

---

## The Secret Sauce: Solving AMD EPYC `NODE` Cross-NBIO P2P Starvation (3-Regime Routing)

On AMD EPYC (Family 23 Rome) motherboards without a PCIe switch, all 4 GPUs sit on 4 separate NBIO root complexes (`NODE` topology) with a **~35 KB per-link bidirectional posted-write credit window**:

- **All-to-All SM P2P (`TwoShotAllReduce` / uncapped `AmpereAllGather`):** triggers NBIO posted-write credit starvation → collapses to **0.75 GB/s** (`468 µs` @ `M=36`; **2.75 s** @ 16 MB).
- **2-hop Pairwise `RecDouble` (`10 KB/row` bidir):** stays under the ~35 KB NBIO window for **`M = 1..2`** (`7.91 / 8.46 µs`), then hits the cliff at `M >= 3` (`17.02 → 51.68 µs`).
- **4-hop Pairwise `HDBAllReduce` (`5 KB/row` bidir, `-33%` fewer hops than Ring!):** stays strictly under the ~35 KB NBIO window all the way through **`M = 1..7`** (`5–35 KB`), beating 6-hop Ring by **1.17×–1.33×** across EVERY single-stream `c=1` DSpark decode step (`M = 1..6` covers `k = 0..5`)! At `M >= 8` (`>= 40 KB`), it crosses the NBIO window.
- **6-hop Unidirectional `RingAllReduce` (`2.5 KB/row` unidir):** zero bidirectional NBIO contention for **`M = 8..192`** (`17.02..163.66 µs`).

### CUDA Graph Microbenchmark on 4× CMP 170HX + EPYC 7532 (`hidden=5120`, `BF16`)

| Rows `M` | 2-hop `RecDouble` (PC) | **4-hop `HDB` (PC)** | 6-hop `Ring` (PC) | **4-hop `HDB` (MoE Fin)** | 6-hop `Ring` (MoE Fin) | Optimal Regime (`pcie_node`) |
|---:|---:|---:|---:|---:|---:|---|
| **1** | **7.91 µs** | 10.71 µs | 14.17 µs | **12.51 µs** | 15.27 µs | `RecDouble` (PC) / **`HDB` (Fin, 1.22×)** |
| **2** | **8.46 µs** | 10.66 µs | 14.31 µs | **12.32 µs** | 15.20 µs | `RecDouble` (PC) / **`HDB` (Fin, 1.23×)** |
| **3** | 17.02 µs | **11.10 µs** | 14.76 µs | **12.62 µs** | 15.57 µs | **`HDB` (1.33× PC / 1.23× Fin)** |
| **4** | 30.09 µs | **11.68 µs** | 15.15 µs | **13.03 µs** | 15.89 µs | **`HDB` (1.30× PC / 1.22× Fin)** |
| **5** | 39.48 µs | **11.96 µs** | 15.69 µs | **13.50 µs** | 16.38 µs | **`HDB` (1.31× PC / 1.21× Fin)** |
| **6 (`c=1`)** | 51.68 µs | **12.51 µs** | 16.12 µs | **14.05 µs** | 16.86 µs | **`HDB` (1.29× PC / 1.20× Fin)** |
| **7** | 63.05 µs | **13.12 µs** | 16.62 µs | **14.85 µs** | 17.31 µs | **`HDB` (1.27× PC / 1.17× Fin)** |
| **8** | 91.82 µs | 18.23 µs | **17.02 µs** | 16.49 µs | **17.75 µs** | `Ring` (`M >= 8` crossover) |
| **12 (`c=2`)** | — | 41.17 µs | **18.18 µs** | 42.15 µs | **18.91 µs** | `Ring` (unidir never stalls NBIO) |
| **191 (`c=32`)** | — | 1,187 µs | **163.66 µs** | 1,268 µs | **170.39 µs** | `Ring` |

### What Our Stack & Tiny 12-Line Patch Do
1. **Upstream `canoziia/vllm-sm80:latest` (Dec 7, Python 3.14):** Already includes our `pcie_node` PR (`#8`, so `columns.py` and `mhc.py` need zero patches!), unidirectional Copy-Engine Ring DMA prefill (`hw_memops=True`), `FULL_DECODE_ONLY` CUDA Graphs up to `192` tokens, `2.70 GB/GPU` KV cache (`2.47M–2.93M` tokens), and adaptive chunked prefill + priority scheduling.
2. **12-Line 3-Regime `patches/all_reduce.patch`:** Unlocks upstream's 4-hop `HDBAllReduce` on `pcie_node` for `M = 3..7` (`post_collapse`) and `M = 1..7` (`finalize_post_collapse` / standalone), while keeping 2-hop `RecDouble` for `M <= 2` (`post_collapse`) and 6-hop `Ring` for `M >= 8`.
3. **Fine-Grained Lamport Column AllGather (`MAX_ROW_BYTES=8192`, `AG_MAX_BYTES=16384`):** Keeps 64 KB `lm_head` and large gathers safely on NCCL Ring while routing small Engram (`1–1.25 KB/row`) & Indexer gathers under 16 KB through low-latency CuTe Lamport.
4. **Full NUMA Node 1 Pinning + Host Tuning:**
   - `--cpuset-cpus="32-63,96-127" --cpuset-mems="1"` + `VLLM_DSV41_ENGRAM_NUMA_INTERLEAVE=0` + `VLLM_DSV41_ENGRAM_CPU_THREADS=8` (4 ranks × 8 threads = 1:1 on all 32 physical cores of NUMA Node 1).
   - CPU `performance` governor + disabling `cpuidle` C2 (`400 µs` wake-up latency) on Node 1 + `vm.swappiness=1` + `nvidia-smi -pl 300`.
   - *(Note on Rome `NODE`: keep `VLLM_DSV41_EP_DMA_BIDIR=0` and `--max-num-batched-tokens=3072`; A/B testing confirmed bidirectional DMA + 4096 regresses prefill by ~5% on Rome NBIO.)*

---

## Quick Start (1-Command Deploy on `ghcr.io/canoziia/vllm-sm80:latest`)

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

# 中文说明：极低成本打造 666 tok/s + 万级 Prefill 满血 DeepSeek-V4.1-Flash（1M 上下文）推理怪兽

**不要 NVLink！不要昂贵的 PEX88096 交换板！不要几十万的 H100/A100 整机！**

只需一套极致性价比的捡漏硬件组合：
- **主板 & CPU：** 华南金牌 H12D-16D + 双路 **AMD EPYC 7532** + 512 GB DDR4 ECC
- **显卡：** **4× 解锁 80GB 水冷 CMP 170HX**（GA100 核心解锁 124–126 SM，满载 35–46°C，1728 MHz HBM2e `2.21 TB/s`，300W 功耗墙，全部直插第二颗 EPYC 的 4 条 PCIe 4.0 x16，`NODE` 拓扑）

基于 12 月 7 日最新版 **`ghcr.io/canoziia/vllm-sm80:latest`**（已合入我们此前提交的 `pcie_node` PR `#8`），叠加本仓库全新发现的 **仅 12 行三段无碰撞通信补丁（`RecDouble M≤2` → `4 跳 HDB M=3..7` → `6 跳 Ring M≥8`）+ 精细化 Engram/Indexer AllGather + 单向 Copy-Engine 硬件 DMA + NUMA Node 1 32 物理核 1:1 绑定 + 关闭 C2 休眠态**，跑官方原生满血 **`DeepSeek-V4.1-Flash-1017`**（552B MoE + 1M 上下文 + DSpark 5-token 投机解码 + Engram CPU 卸载）：

- **单路 `counting (c=1)`：** 峰值 **`666.2 tok/s`**（单步 **`8.92 ms`**，连续全压测 `662.5 tok/s` / `8.97 ms`，较最初 290 tok/s 暴涨 **+130%**）
- **单路 `code (c=1)`：** 峰值 **`589.2 tok/s`**（单步 **`9.47 ms`**，较上版再涨 **+4.1%**）
- **单路 `prose (c=1)`：** 峰值 **`263.4 tok/s`**（单步 **`8.17 ms`**，较上版再涨 **+5.4%**）
- **8 路并发 (`c=8`)：** `counting` **`2,488.2 tok/s`** / `code` **`1,991.7 tok/s`** / `prose` **`1,116.3 tok/s`**
- **32 路满载 (`c=32`)：** `counting` **`3,913.7 tok/s`**（`48.15 ms`）/ `code` **`3,434.5 tok/s`**（+5.2%）/ `prose` **`1,846.5 tok/s`**
- **冷启动 Prefill（全面破万，最高 +26.7%）：** `53K` **`10,048 tok/s`（峰值 `10,374 tok/s`）** / `107K` **`10,082 tok/s`** / `214K` **`9,874 tok/s`** / `429K` **`9,249 tok/s`** / `859K（近 1M）` **`8,326 tok/s`**
- **纯 HBM2e GPU KV 容量：** `2.70 GB/卡` → **`247万–293万 tokens`**（2.36×–2.80× 满 1M 上下文，0 OOM）

一键启动方法见上方 Quick Start，开箱即用。

## Credits & License
- Upstream engine & SM80 optimizations: [`canoziia/vllm-sm80`](https://github.com/canoziia/vllm-sm80) and [`vllm-project/vllm`](https://github.com/vllm-project/vllm)
- Independent 4× A100 80GB PCIe reproduction: `@fouvy` on [`canoziia/vllm-sm80#8`](https://github.com/canoziia/vllm-sm80/pull/8)
- License: Apache-2.0
