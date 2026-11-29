# 655 tok/s DeepSeek-V4.1-Flash (1M Context) on a Budget 4× 80GB CMP 170HX + EPYC Rig

![DeepSeek-V4.1-Flash-1017 655.7 tok/s Benchmark Banner](assets/hero-benchmark.jpg)

**No NVLink. No PLX/PEX88096 PCIe Switch. No H100/A100 SXM Tax.**
Full-weight **DeepSeek-V4.1-Flash-1017** (552B MoE, 1M context, DSpark 5-token speculative decoding, Engram CPU offload) running at **655.7 tok/s single-stream (`9.06 ms/step`)**, **2,051.3 tok/s @ c=6**, and **3,768.1 tok/s @ c=32** on an ultra-low-cost **4× 80GB watercooled CMP 170HX + Dual EPYC 7532** home-lab server—**beating a 4× A100 80GB PCIe Supermicro server across every concurrency tier**.

> Built on top of [`canoziia/vllm-sm80`](https://github.com/canoziia/vllm-sm80) & upstream `vLLM`. Upstream PR: [`canoziia/vllm-sm80#8`](https://github.com/canoziia/vllm-sm80/pull/8) (Issue [`#7`](https://github.com/canoziia/vllm-sm80/issues/7)).

---

## Why This Matters: Insane Performance at a Fraction of Enterprise Cost

| Hardware Item | Our Ultra-Budget Rig | Typical Enterprise 4× A100/H100 Rig |
|---|---|---|
| **GPUs (320 GB HBM2e)** | **4× unlocked 80GB CMP 170HX** (GA100 silicon, watercooled 35–45°C, 1728 MHz HBM2e) | 4× A100 80GB PCIe / SXM or 4× H100 80GB |
| **Motherboard & CPU** | **HUANANZHI H12D-16D** + **Dual AMD EPYC 7532** (used server pulls) | Supermicro / Dell 4U EPYC / Xeon server |
| **PCIe Interconnect** | **Direct CPU PCIe 4.0 x16 (`NODE` topology)** — **$0 spent on PEX88096 switch or NVLink** | Expensive PLX/PEX88096 switch board or NVLink baseboard |
| **System RAM** | **512 GB DDR4 ECC** (for ~95 GB Engram pinned host tables + KV cache) | 512 GB–1 TB DDR4/DDR5 |
| **Verified `c=1` Decode** | **655.7 tok/s (`9.06 ms/step`)** | 630.4 tok/s (`9.42 ms/step`, 4× A100 80GB PCIe) |
| **Verified `c=32` Decode** | **3,768.1 tok/s** | 3,456.9 tok/s (4× A100 80GB PCIe) |

---

## Verified Benchmark Results (`DeepSeek-V4.1-Flash-1017`, `max_tokens=500`, `exact_token_ids=true`)

### 1. Decode Throughput & Step Latency (`full_batch_tok_s` / `step_ms`)

| Concurrency `c` | `prose` | `code` | `counting` | Stock TEP4 Before → Our `tp4_fused` + `pcie_node` |
|---:|---|---|---|---:|
| **1** | **249.9** (`8.15 ms`, acc 2.03) | **566.0** (`9.57 ms`, acc 5.36) | **655.7** (`9.06 ms`, acc 5.88) | `290 → 655.7` (**+126%**) |
| **2** | — | — | **1,053.0** (`11.34 ms`, acc 5.88) | `404 → 1,053.0` (**+161%**) |
| **4** | — | — | **1,708.0** (`14.02 ms`, acc 5.88) | `568 → 1,708.0` (**+201%**) |
| **6** | — | — | **2,051.3** (`17.52 ms`, acc 5.88) | `625 → 2,051.3` (**+228%**) |
| **8** | **1,129.1** (`13.65 ms`, acc 1.91) | **1,923.7** (`22.86 ms`, acc 5.44) | **2,446.0** (`19.60 ms`, acc 5.88) | Beats 4× A100 (`2,310`) |
| **16** | — | — | **3,181.2** (`30.16 ms`, acc 5.88) | — |
| **32** | **1,839.1** (`29.33 ms`, acc 1.68) | **3,263.5** (`52.94 ms`, acc 5.40) | **3,768.1** (`50.94 ms`, acc 5.88) | Beats 4× A100 (`3,457`) |

### 2. Cold Prefill (`c=1`, `cached_tokens=0`)

| Prompt Tokens | TTFT (s) | Prefill (`tok/s`) |
|---:|---:|---:|
| 53,669 | 6.552 | **8,191.0** |
| 107,334 | 12.345 | **8,694.9** |
| 214,719 | 25.208 | **8,518.0** |
| 429,644 | 52.828 | **8,132.8** |
| **859,272 (~1M)** | 115.406 | **7,445.7** |

---

## The Secret Sauce: Solving AMD EPYC `NODE` Cross-NBIO P2P Starvation

On AMD EPYC (Rome / Milan) motherboards without an expensive PCIe switch, all 4 GPUs sit on 4 separate NBIO root complexes (`NODE` topology).

- **4-GPU Simultaneous All-to-All SM P2P (`TwoShotAllReduce` / `AmpereAllGather`):** triggers NBIO posted-write credit starvation → collapses to **0.75 GB/s** (`468 us` @ 360 KB; **2.75 seconds** @ 16 MB!).
- **4-GPU Strictly 1-to-1 Per-Hop (`Ring` or `2-hop RecDouble`):** zero NBIO ingress collision → full **15.9 GB/s/GPU (64 GB/s aggregate)**!

| Microbenchmark (CUDA Graph, 4× CMP 170HX on EPYC 7532) | Stock All-to-All | NCCL Ring | **Our `pcie_node` Patch** |
|---|---:|---:|---:|
| AllReduce `1×5120` (10 KB) | 20.67 us | 69.87 us | **5.23 us** (2-hop RecDouble) |
| AllReduce `2×5120` (20 KB) | 28.61 us | 66.08 us | **6.13 us** (2-hop RecDouble) |
| AllReduce `6×5120` (60 KB, `c=1`) | 79.31 us | 73.50 us | **13.39–17.78 us** (6-hop Ring) |
| AllReduce `36×5120` (360 KB, `c=6`) | 468.03 us | 96.88 us | **34.35–37.59 us** (**13.6× faster**) |
| AllReduce `192×5120` (1.92 MB, `c=32`) | >2,400 us | 197.94 us | **161.35 us** |
| `lm_head` AllGather `6×32320` (`c=1`) | 1,031.4 us | **100.4 us** | **100.4 us** (**10.3× faster**) |
| `lm_head` AllGather `36×32320` (`c=6`) | 5,749.0 us | **421.2 us** | **421.2 us** (**13.6× faster**) |

### What Our Drop-In Patches Do
1. **`patches/all_reduce.py` + `patches/mhc.py`:** Auto-detects cross-RC `NODE`/`PHB` on 4-GPU PCIe (`"pcie_node"`), routes `M <= 2` (DSpark draft steps) to **2-hop pairwise RecDouble (`rank^1` then `rank^2`)**, and routes `M >= 3` to **6-hop 1-to-1 push Ring**.
2. **`patches/columns.py`:** Routes large `lm_head` gathers (`>64B`) to **NCCL Ring** on `"pcie_node"`.
3. **Pure TP=4 (`VLLM_DSV41_OPT_PROFILE=tp4_fused`):** Eliminates MoE expert-parallel load imbalance at `c=1` (+24% single-stream jump over `tep4_fused`).
4. **Full NUMA Node Pinning:** `--cpuset-cpus` & `--cpuset-mems` locked to the socket hosting all 4 GPUs + `VLLM_DSV41_ENGRAM_NUMA_INTERLEAVE=0` so ~95 GB of Engram pinned RAM never crosses xGMI.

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

# 中文说明：极低成本打造 655 tok/s 满血 DeepSeek-V4.1-Flash（1M 上下文）推理怪兽

**不要 NVLink！不要昂贵的 PEX88096 交换板！不要几十万的 H100/A100 整机！**

只需一套极致性价比的洋垃圾 / 捡漏硬件组合：
- **主板 & CPU：** 华南金牌 H12D-16D + 双路 **AMD EPYC 7532** + 512 GB DDR4 ECC
- **显卡：** **4× 解锁 80GB 水冷 CMP 170HX**（GA100 核心，满载 35–45°C，1728 MHz HBM2e，全部直插第二颗 EPYC 的 4 条 PCIe 4.0 x16，`NODE` 拓扑）

配合本仓库的 **纯软件 `pcie_node` 无碰撞补丁（2 跳 RecDouble + 6 跳 Ring + `lm_head` NCCL Ring + NUMA Node 1 绑定 + `tp4_fused`）**，跑官方原生满血 **`DeepSeek-V4.1-Flash-1017`**（1M 上下文 + DSpark 5-token 投机解码 + Engram CPU 卸载）：

- **单路 `counting (c=1)`：** **`655.7 tok/s`**（单步 **`9.06 ms`**，较最初 290 tok/s 暴涨 **+126%**，反超真 4× A100 80GB PCIe 的 630.4 tok/s）
- **单路 `code (c=1)`：** **`566.0 tok/s`**（单步 **`9.57 ms`**）
- **单路 `prose (c=1)`：** **`249.9 tok/s`**（单步 **`8.15 ms`**）
- **6 路并发 (`c=6`)：** **`2,051.3 tok/s`**（较最初 625 tok/s 暴涨 **+228%**）
- **32 路满载 (`c=32`)：** **`3,768.1 tok/s`**（反超真 4× A100 80GB PCIe 的 3,456.9 tok/s）
- **冷启动 Prefill：** `107K` **`8,695 tok/s`** / `859K（近 1M）` **`7,446 tok/s`**

一键启动方法见上方 Quick Start，开箱即用。

## Credits & License
- Upstream engine & SM80 optimizations: [`canoziia/vllm-sm80`](https://github.com/canoziia/vllm-sm80) and [`vllm-project/vllm`](https://github.com/vllm-project/vllm)
- Independent 4× A100 80GB PCIe reproduction: `@fouvy` on [`canoziia/vllm-sm80#8`](https://github.com/canoziia/vllm-sm80/pull/8)
- License: Apache-2.0
