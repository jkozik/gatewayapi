#!/bin/bash
# Quick Gateway API stats
# Usage: ./gateway-stats.sh

echo "=== Gateway Status ==="
kubectl get gateway -n envoy-gateway-system

echo ""
echo "=== HTTPRoute Status ==="
kubectl get httproute -n default

echo ""
echo "=== Envoy Gateway Pods ==="
kubectl get pods -n envoy-gateway-system

echo ""
echo "=== Recent Traffic (last 20 requests) ==="
kubectl logs -n envoy-gateway-system \
  -l gateway.envoyproxy.io/owning-gateway-name=weather-gateway \
  --tail=20 --all-containers=true 2>/dev/null | \
  jq -r '[.start_time, .":authority", .method, .x-envoy-origin-path, .response_code, .duration] | @tsv' 2>/dev/null | \
  column -t -s $'\t' -N "TIME,HOST,METHOD,PATH,CODE,DURATION(ms)" || \
  echo "Note: Install 'jq' for formatted output (sudo apt install jq)"

echo ""
echo "=== Top Hostnames (last 100 requests) ==="
kubectl logs -n envoy-gateway-system \
  -l gateway.envoyproxy.io/owning-gateway-name=weather-gateway \
  --tail=100 --all-containers=true 2>/dev/null | \
  jq -r '.":authority"' 2>/dev/null | sort | uniq -c | sort -rn || \
  echo "Note: Install 'jq' for hostname stats"
