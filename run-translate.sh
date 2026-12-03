#!/usr/bin/env bash
# 通用 pdf2zh_next 翻译 runner（pdf-translate skill 的 openai lane）
# 用法: run-translate.sh <input.pdf> <outdir> [qps] [pages]
set -euo pipefail
INPUT="${1:?pdf required}"
OUTDIR="${2:?outdir required}"
QPS="${3:-6}"
PAGES="${4:-}"

[ -f "$INPUT" ] || { echo "ERROR: no such file: $INPUT" >&2; exit 1; }
: "${PCL_YRZ_API_KEY:?PCL_YRZ_API_KEY missing}"
mkdir -p "$OUTDIR"
unset ALL_PROXY HTTPS_PROXY HTTP_PROXY all_proxy https_proxy http_proxy

PAGE_ARG=()
[ -n "$PAGES" ] && PAGE_ARG=(--pages "$PAGES")

pdf2zh_next "$INPUT" \
  --lang-in en --lang-out zh-CN \
  --openai \
  --openai-model "DeepSeek-V4.1-Flash-1017" \
  --openai-base-url "https://llmapi.pcl.ac.cn/v1" \
  --openai-api-key "$PCL_YRZ_API_KEY" \
  --openai-enable-json-mode \
  --qps "$QPS" \
  --output "$OUTDIR" \
  "${PAGE_ARG[@]}" 2>&1 | tee "$OUTDIR/translate.log"
