#!/usr/bin/env bash
# Launch DeepSeek-V4.1-Flash-1017 (1M context, DSpark, Engram CPU offload)
# on 4x 80GB SM80 PCIe GPUs (CMP 170HX / A100 PCIe) + AMD EPYC (Single-Socket 1P or Dual-Socket 2P)
# with:
#   - 3-regime contention-free pcie_node decode collectives:
#       * 2-hop RecDouble (M <= 2 post_collapse AND MoE finalize_post_collapse)
#       * 4-hop HDB       (M = 3..8 post_collapse & finalize, M = 1..8 standalone)
#       * 6-hop Ring      (M >= 9)
#   - Unidirectional Copy-Engine Ring DMA prefill with Block-32 INT8 AllGather
#     AND Block-32 INT8 Reduce-Scatter (VLLM_DSV41_PREFILL_RS_INT8=1, 1.60x faster)
#   - Auto-detected 1P / 2P NUMA pinning (GPU-local NUMA node + 1:1 Engram CPU threads).
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL_ROOT="${MODEL_ROOT:-/mnt/disk-7t/models}"
MODEL_DIR="${MODEL_DIR:-DeepSeek-V4.1-Flash-1017}"
VLLM_CACHE="${VLLM_CACHE:-$HOME/vllm-dsv41/cache}"
VLLM_PORT="${VLLM_PORT:-8000}"
VLLM_API_KEY="${VLLM_API_KEY:-change-me-in-production}"
SERVED_NAMES="${SERVED_NAMES:-DeepSeek-V4.1-Flash deepseek-ai/DeepSeek-V4.1-Flash}"
IMAGE="${IMAGE:-ghcr.io/canoziia/vllm-sm80:latest}"
CONTAINER_NAME="${CONTAINER_NAME:-dsv41-tp4}"
ENABLE_PATCHES="${ENABLE_PATCHES:-1}"
PREFILL_RS_INT8="${PREFILL_RS_INT8:-1}"
# Set GPU_POWER_LIMIT=0 to skip changing GPU power limit (e.g. for air-cooled GPUs)
GPU_POWER_LIMIT="${GPU_POWER_LIMIT:-300}"

# Auto-detect GPU NUMA node & CPU list for both Single-Socket (1P) and Dual-Socket (2P) hosts
if [[ -z "${NUMA_MEMS:-}" ]]; then
  GPU0_BDF="$(nvidia-smi --query-gpu=pci.bus_id --format=csv,noheader 2>/dev/null | head -n1 | tr 'A-Z' 'a-z' | sed 's/^00000000:/0000:/')"
  if [[ -n "$GPU0_BDF" && -r "/sys/bus/pci/devices/${GPU0_BDF}/numa_node" ]]; then
    DETECTED_NODE="$(cat "/sys/bus/pci/devices/${GPU0_BDF}/numa_node")"
    [[ "$DETECTED_NODE" -ge 0 ]] && NUMA_MEMS="$DETECTED_NODE" || NUMA_MEMS="0"
  else
    NUMA_MEMS="0"
  fi
fi

if [[ -z "${NUMA_CPUS:-}" ]]; then
  if [[ -r "/sys/devices/system/node/node${NUMA_MEMS}/cpulist" ]]; then
    NUMA_CPUS="$(cat "/sys/devices/system/node/node${NUMA_MEMS}/cpulist")"
  else
    NUMA_CPUS="0-$(($(nproc) - 1))"
  fi
fi

if [[ -z "${ENGRAM_CPU_THREADS:-}" ]]; then
  # Match physical cores on the GPU NUMA node divided across 4 TP ranks (clamped to 4..12)
  SOCKETS="$(lscpu 2>/dev/null | awk -F: '/Socket\(s\)/{gsub(/ /,"",$2); print $2; exit}')"
  CORES_PER_SOCK="$(lscpu 2>/dev/null | awk -F: '/Core\(s\) per socket/{gsub(/ /,"",$2); print $2; exit}')"
  if [[ -n "$CORES_PER_SOCK" && "$CORES_PER_SOCK" -gt 0 ]]; then
    CALC_THREADS=$(( CORES_PER_SOCK / 4 ))
    (( CALC_THREADS < 4 )) && CALC_THREADS=4
    (( CALC_THREADS > 12 )) && CALC_THREADS=12
    ENGRAM_CPU_THREADS="$CALC_THREADS"
  else
    ENGRAM_CPU_THREADS="8"
  fi
fi

echo "Topology auto-config: NUMA_MEMS=${NUMA_MEMS}, NUMA_CPUS=${NUMA_CPUS}, ENGRAM_CPU_THREADS=${ENGRAM_CPU_THREADS} (sockets=${SOCKETS:-?})"

# Auto-detect vLLM site-packages path inside the container (Python 3.14 / 3.12)
VLLM_SITE="$(docker run --rm --entrypoint python3 "$IMAGE" -c 'import pathlib, vllm; print(pathlib.Path(vllm.__file__).parent)')"
echo "Detected vLLM package path: ${VLLM_SITE}"

docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true
mkdir -p "$VLLM_CACHE/tmp"

# Optional host tuning (best-effort; run with sudo or configure via systemd for cold boots):
# 1. Unlock power limit on watercooled CMP 170HX GPUs (set GPU_POWER_LIMIT=0 to skip)
if [[ "$GPU_POWER_LIMIT" != "0" ]]; then
  nvidia-smi -pl "$GPU_POWER_LIMIT" >/dev/null 2>&1 || true
fi
# 2. Switch CPU governor to performance + disable kernel auto NUMA migration
for g in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
  [ -w "$g" ] && echo performance > "$g" 2>/dev/null || true
done
[ -w /proc/sys/kernel/numa_balancing ] && echo 0 > /proc/sys/kernel/numa_balancing 2>/dev/null || true
# 3. Disable C2 (400us wake-up) on GPU NUMA node CPUs if cpuidle is active (no-op when BIOS Global C-state=Disabled)
if [[ -r "/sys/devices/system/node/node${NUMA_MEMS}/cpulist" ]]; then
  IFS=',' read -ra RANGES <<< "$(cat "/sys/devices/system/node/node${NUMA_MEMS}/cpulist")"
  for r in "${RANGES[@]}"; do
    if [[ "$r" == *-* ]]; then
      START="${r%-*}"; END="${r#*-}"
      for c in $(seq "$START" "$END"); do
        [ -w "/sys/devices/system/cpu/cpu${c}/cpuidle/state2/disable" ] && \
          echo 1 > "/sys/devices/system/cpu/cpu${c}/cpuidle/state2/disable" 2>/dev/null || true
      done
    else
      [ -w "/sys/devices/system/cpu/cpu${r}/cpuidle/state2/disable" ] && \
        echo 1 > "/sys/devices/system/cpu/cpu${r}/cpuidle/state2/disable" 2>/dev/null || true
    fi
  done
fi

PATCH_MOUNTS=()
if [[ "$ENABLE_PATCHES" == "1" ]]; then
  if [[ -f "${REPO_DIR}/patches/all_reduce.py" ]]; then
    PATCH_MOUNTS+=(
      -v "${REPO_DIR}/patches/all_reduce.py:${VLLM_SITE}/models/deepseek_v41/nvidia/specialized_decode/ampere/all_reduce.py:ro"
    )
  fi
  if [[ -f "${REPO_DIR}/patches/model.py" ]]; then
    PATCH_MOUNTS+=(
      -v "${REPO_DIR}/patches/model.py:${VLLM_SITE}/models/deepseek_v41/nvidia/model.py:ro"
    )
  fi
fi

# shellcheck disable=SC2086
docker run -d --name "$CONTAINER_NAME" --restart always \
  --network host --ipc host --pid host --privileged --gpus all \
  --cpuset-cpus="$NUMA_CPUS" \
  --cpuset-mems="$NUMA_MEMS" \
  --ulimit memlock=-1 --ulimit nofile=1048576:1048576 \
  -e CUDA_DEVICE_ORDER=PCI_BUS_ID \
  -e CUDA_VISIBLE_DEVICES=0,1,2,3 \
  -e NVIDIA_DRIVER_CAPABILITIES=compute,utility \
  -e HF_HUB_OFFLINE=1 \
  -e VLLM_WORKER_MULTIPROC_METHOD=spawn \
  -e VLLM_SPARSE_INDEXER_MAX_LOGITS_MB=64 \
  -e PYTORCH_CUDA_ALLOC_CONF=expandable_segments:False \
  -e NCCL_IB_DISABLE=1 \
  -e NCCL_P2P_LEVEL=SYS \
  -e VLLM_DSV4_MXFP4_DECODE_MAX_TOKENS=192 \
  -e VLLM_DSV41_OPT_PROFILE=auto \
  -e VLLM_DSV41_AMPERE_PCIE_COLLECTIVES=1 \
  -e VLLM_DSV41_AMPERE_COLUMN_GATHER_MAX_ROW_BYTES=8192 \
  -e VLLM_DSV41_AMPERE_AG_MAX_BYTES=16384 \
  -e VLLM_DSV41_PREFILL_RS_INT8="$PREFILL_RS_INT8" \
  -e VLLM_DSV41_ENGRAM_NUMA_INTERLEAVE=0 \
  -e VLLM_DSV41_ENGRAM_CPU_THREADS="$ENGRAM_CPU_THREADS" \
  -e VLLM_DSV41_OFFLOAD_VISION_EMBED=1 \
  -e VLLM_DSV41_DECODE_REQ_SIZES=1,2,4,6,8,16,32 \
  -e VLLM_DSV41_SUBWIDTH_GRAPHS=1,2,4,6,8,16,32:2-5 \
  -e VLLM_ENGINE_READY_TIMEOUT_S=3600 \
  -e PYTHONUNBUFFERED=1 \
  -e TMPDIR=/root/.cache/tmp \
  -v "${MODEL_ROOT}:/models:ro" \
  -v "${VLLM_CACHE}:/root/.cache" \
  "${PATCH_MOUNTS[@]}" \
  "$IMAGE" \
  "/models/${MODEL_DIR}" \
  --host=0.0.0.0 --port="$VLLM_PORT" \
  --served-model-name $SERVED_NAMES \
  --trust-remote-code --disable-custom-all-reduce --dtype=bfloat16 \
  --tensor-parallel-size=4 \
  --decode-context-parallel-size=1 --pipeline-parallel-size=1 \
  --max-model-len=1048576 --max-num-seqs=32 --max-num-batched-tokens=3072 \
  --scheduling-policy=priority \
  --long-prefill-token-threshold=1536 --long-prefill-token-threshold-adaptive \
  --kv-cache-dtype=auto --kv-cache-memory=2700000000 \
  --prefix-cache-retention-interval=1024 --enable-prefix-caching \
  --enable-prompt-tokens-details \
  --compilation-config='{"cudagraph_mode":"FULL_DECODE_ONLY","max_cudagraph_capture_size":192}' \
  --engram-config='{"cpu_offload":true}' \
  --speculative-config='{"method":"dspark","num_speculative_tokens":5,"use_local_argmax_reduction":true,"enable_adaptive_verification":true,"adaptive_verification_decay":0.95}' \
  --per-request-spec-decode-metrics=detailed \
  --tokenizer-mode=deepseek_v41 --enable-auto-tool-choice \
  --structured-outputs-config='{"backend":"auto","disable_any_whitespace":false}' \
  --tool-call-parser=deepseek_v41 --reasoning-parser=deepseek_v41 \
  --sse-keep-alive-interval=15 \
  --api-key="$VLLM_API_KEY"

echo "Started $CONTAINER_NAME on :$VLLM_PORT. Waiting for /health..."
for i in $(seq 1 400); do
  if curl -fsS -H "Authorization: Bearer ${VLLM_API_KEY}" "http://127.0.0.1:${VLLM_PORT}/health" >/dev/null 2>&1; then
    echo "READY after $((i*3))s!"
    exit 0
  fi
  sleep 3
done
echo "Timed out waiting for /health"
exit 1
