#!/usr/bin/env bash
# Launch DeepSeek-V4.1-Flash-1017 (1M context, DSpark, Engram CPU offload)
# on 4x 80GB SM80 PCIe GPUs (CMP 170HX / A100 PCIe) + AMD EPYC (NODE topology)
# with:
#   - 3-regime contention-free pcie_node decode collectives:
#       * 2-hop RecDouble (M <= 2 post_collapse AND MoE finalize_post_collapse)
#       * 4-hop HDB       (M = 3..8 post_collapse & finalize, M = 1..8 standalone)
#       * 6-hop Ring      (M >= 9)
#   - Unidirectional Copy-Engine Ring DMA prefill with Block-32 INT8 AllGather
#     AND Block-32 INT8 Reduce-Scatter (VLLM_DSV41_PREFILL_RS_INT8=1, 1.60x faster)
#   - Fine-grained Engram/Indexer Lamport AG + 32-core NUMA Node 1 1:1 pinning.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL_ROOT="${MODEL_ROOT:-/mnt/disk-7t/models}"
MODEL_DIR="${MODEL_DIR:-DeepSeek-V4.1-Flash-1017}"
VLLM_CACHE="${VLLM_CACHE:-$HOME/vllm-dsv41/cache}"
VLLM_PORT="${VLLM_PORT:-8000}"
VLLM_API_KEY="${VLLM_API_KEY:-change-me-in-production}"
SERVED_NAMES="${SERVED_NAMES:-DeepSeek-V4.1-Flash deepseek-ai/DeepSeek-V4.1-Flash}"
# Pin to the NUMA node that hosts all 4 GPUs (check with `nvidia-smi topo -m`)
NUMA_CPUS="${NUMA_CPUS:-32-63,96-127}"
NUMA_MEMS="${NUMA_MEMS:-1}"
ENGRAM_CPU_THREADS="${ENGRAM_CPU_THREADS:-8}"
IMAGE="${IMAGE:-ghcr.io/canoziia/vllm-sm80:latest}"
CONTAINER_NAME="${CONTAINER_NAME:-dsv41-tp4}"
ENABLE_PATCHES="${ENABLE_PATCHES:-1}"
PREFILL_RS_INT8="${PREFILL_RS_INT8:-1}"

# Auto-detect vLLM site-packages path inside the container (Python 3.14 / 3.12)
VLLM_SITE="$(docker run --rm --entrypoint python3 "$IMAGE" -c 'import pathlib, vllm; print(pathlib.Path(vllm.__file__).parent)')"
echo "Detected vLLM package path: ${VLLM_SITE}"

docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true
mkdir -p "$VLLM_CACHE/tmp"

# Optional host tuning (best-effort; run with sudo or configure via systemd for cold boots):
# 1. Unlock 300W power limit on watercooled CMP 170HX GPUs
nvidia-smi -pl 300 >/dev/null 2>&1 || true
# 2. Switch CPU governor to performance + disable kernel auto NUMA migration
for g in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
  [ -w "$g" ] && echo performance > "$g" 2>/dev/null || true
done
[ -w /proc/sys/kernel/numa_balancing ] && echo 0 > /proc/sys/kernel/numa_balancing 2>/dev/null || true
# 3. Disable C2 (400us wake-up) on NUMA Node 1 CPUs
for c in $(seq 32 63) $(seq 96 127); do
  [ -w "/sys/devices/system/cpu/cpu${c}/cpuidle/state2/disable" ] && \
    echo 1 > "/sys/devices/system/cpu/cpu${c}/cpuidle/state2/disable" 2>/dev/null || true
done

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
