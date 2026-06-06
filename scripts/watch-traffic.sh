#!/bin/bash
# Watch live traffic through Gateway
# Usage: ./watch-traffic.sh

echo "Watching live traffic through Gateway API..."
echo "Press Ctrl+C to stop"
echo ""

kubectl logs -n envoy-gateway-system \
  -l gateway.envoyproxy.io/owning-gateway-name=weather-gateway \
  --all-containers=true -f 2>/dev/null | \
  jq -r '[.start_time, .":authority", .method, .x-envoy-origin-path, .response_code, .duration + "ms"] | @tsv' 2>/dev/null | \
  while IFS=$'\t' read -r time host method path code duration; do
    printf "%-25s %-30s %-6s %-40s %-4s %s\n" "$time" "$host" "$method" "$path" "$code" "$duration"
  done || \
  kubectl logs -n envoy-gateway-system \
    -l gateway.envoyproxy.io/owning-gateway-name=weather-gateway \
    --all-containers=true -f
