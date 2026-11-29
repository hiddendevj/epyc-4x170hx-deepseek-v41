#!/usr/bin/env bash
# Launch DeepSeek-V4.1-Flash-1017 (1M context, DSpark, Engram CPU offload)
# on 4x 80GB SM80 PCIe GPUs (CMP 170HX / A100 PCIe) + AMD EPYC (NODE topology)
# with contention-free pcie_node Ring + 2-hop RecDouble + lm_head NCCL Ring.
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
IMAGE="${IMAGE:-ghcr.io/canoziia/vllm-sm80:latest}"
CONTAINER_NAME="${CONTAINER_NAME:-dsv41-tp4}"

VLLM_SITE=/usr/local/lib/python3.12/dist-packages/vllm

docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true
mkdir -p "$VLLM_CACHE/tmp"

# Optional: unlock power limit & set CPU performance governor
nvidia-smi -pl 300 >/dev/null 2>&1 || true

# shellcheck disable=SC2086
docker run -d --name "$CONTAINER_NAME" --restart unless-stopped \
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
  -e VLLM_DSV41_OPT_PROFILE=tp4_fused \
  -e VLLM_DSV41_AMPERE_PCIE_COLLECTIVES=1 \
  -e VLLM_DSV41_ENGRAM_NUMA_INTERLEAVE=0 \
  -e VLLM_DSV41_OFFLOAD_VISION_EMBED=1 \
  -e VLLM_MARLIN_USE_ATOMIC_ADD=1 \
  -e VLLM_ENGINE_READY_TIMEOUT_S=3600 \
  -e PYTHONUNBUFFERED=1 \
  -e TMPDIR=/root/.cache/tmp \
  -v "${MODEL_ROOT}:/models:ro" \
  -v "${VLLM_CACHE}:/root/.cache" \
  -v "${REPO_DIR}/patches/all_reduce.py:${VLLM_SITE}/models/deepseek_v41/nvidia/specialized_decode/ampere/all_reduce.py:ro" \
  -v "${REPO_DIR}/patches/columns.py:${VLLM_SITE}/models/deepseek_v41/nvidia/specialized_decode/ampere/columns.py:ro" \
  -v "${REPO_DIR}/patches/mhc.py:${VLLM_SITE}/models/deepseek_v41/nvidia/ops/mhc.py:ro" \
  "$IMAGE" \
  "/models/${MODEL_DIR}" \
  --host=0.0.0.0 --port="$VLLM_PORT" \
  --served-model-name $SERVED_NAMES \
  --trust-remote-code --disable-custom-all-reduce --dtype=bfloat16 \
  --tensor-parallel-size=4 \
  --decode-context-parallel-size=1 --pipeline-parallel-size=1 \
  --max-model-len=1048576 --max-num-seqs=32 --max-num-batched-tokens=3072 \
  --kv-cache-dtype=auto --kv-cache-memory=2200000000 \
  --prefix-cache-retention-interval=1024 --enable-prefix-caching \
  --enable-prompt-tokens-details \
  --engram-config='{"cpu_offload":true}' \
  --speculative-config='{"method":"dspark","num_speculative_tokens":5,"use_local_argmax_reduction":true,"enable_adaptive_verification":true,"adaptive_verification_decay":0.95}' \
  --per-request-spec-decode-metrics=detailed \
  --tokenizer-mode=deepseek_v41 --enable-auto-tool-choice \
  --structured-outputs-config='{"backend":"auto","disable_any_whitespace":false}' \
  --tool-call-parser=deepseek_v41 --reasoning-parser=deepseek_v41 \
  --sse-keep-alive-interval=15 \
  --compilation-config='{"cudagraph_mode":"FULL_DECODE_ONLY","decode_cudagraph_capture_request_sizes":[1,2,4,6,8,16,32]}' \
  --api-key="$VLLM_API_KEY"

echo "Started $CONTAINER_NAME on :$VLLM_PORT. Waiting for /health..."
for i in $(seq 1 400); do
  if curl -fsS "http://127.0.0.1:${VLLM_PORT}/health" >/dev/null 2>&1; then
    echo "READY after $((i*3))s!"
    exit 0
  fi
  sleep 3
done
echo "Timed out waiting for /health"
exit 1
