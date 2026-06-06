#!/bin/bash
# Show errors and non-200 responses
# Usage: ./error-logs.sh [lines]

LINES=${1:-100}

echo "=== Gateway Controller Errors ==="
kubectl logs -n envoy-gateway-system deployment/envoy-gateway --tail=$LINES | grep -i error | tail -20

echo ""
echo "=== Non-200 HTTP Responses (last $LINES requests) ==="
kubectl logs -n envoy-gateway-system \
  -l gateway.envoyproxy.io/owning-gateway-name=weather-gateway \
  --tail=$LINES --all-containers=true 2>/dev/null | \
  jq -r 'select(.response_code != "200") | [.start_time, .":authority", .response_code, .x-envoy-origin-path] | @tsv' 2>/dev/null | \
  column -t -s $'\t' -N "TIME,HOST,CODE,PATH" || \
  echo "No errors found or jq not installed"

echo ""
echo "=== Slow Requests (>500ms, last $LINES requests) ==="
kubectl logs -n envoy-gateway-system \
  -l gateway.envoyproxy.io/owning-gateway-name=weather-gateway \
  --tail=$LINES --all-containers=true 2>/dev/null | \
  jq -r 'select(.duration | tonumber > 500) | [.start_time, .":authority", .duration + "ms", .x-envoy-origin-path] | @tsv' 2>/dev/null | \
  column -t -s $'\t' -N "TIME,HOST,DURATION,PATH" || \
  echo "No slow requests found or jq not installed"
