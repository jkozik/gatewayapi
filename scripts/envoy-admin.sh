#!/bin/bash
# Script to access Envoy Gateway admin interface
# Usage: ./envoy-admin.sh [--remote]

REMOTE=false
if [ "$1" = "--remote" ]; then
  REMOTE=true
fi

echo "Finding Envoy proxy pod..."
POD=$(kubectl get pod -n envoy-gateway-system \
  -l gateway.envoyproxy.io/owning-gateway-name=weather-gateway \
  -o jsonpath='{.items[0].metadata.name}')

if [ -z "$POD" ]; then
  echo "Error: Could not find Envoy proxy pod"
  exit 1
fi

echo "Envoy proxy pod: $POD"
echo ""

if [ "$REMOTE" = true ]; then
  # Get server IP
  SERVER_IP=$(hostname -I | awk '{print $1}')
  echo "Port-forwarding to admin interface on http://$SERVER_IP:19000"
  echo "(Accessible from any machine on your network)"
  echo ""
  echo "Available endpoints:"
  echo "  http://$SERVER_IP:19000/            - Admin home"
  echo "  http://$SERVER_IP:19000/stats       - Metrics"
  echo "  http://$SERVER_IP:19000/config_dump - Configuration"
  echo "  http://$SERVER_IP:19000/clusters    - Backend clusters"
  echo "  http://$SERVER_IP:19000/listeners   - Listeners"
  echo ""
  echo "Press Ctrl+C to stop"
  echo ""

  kubectl port-forward -n envoy-gateway-system --address 0.0.0.0 pod/$POD 19000:19000
else
  echo "Port-forwarding to admin interface on http://localhost:19000"
  echo "(Only accessible from this server)"
  echo ""
  echo "Tip: Use './envoy-admin.sh --remote' to access from other machines"
  echo ""
  echo "Available endpoints:"
  echo "  http://localhost:19000/            - Admin home"
  echo "  http://localhost:19000/stats       - Metrics"
  echo "  http://localhost:19000/config_dump - Configuration"
  echo "  http://localhost:19000/clusters    - Backend clusters"
  echo "  http://localhost:19000/listeners   - Listeners"
  echo ""
  echo "Press Ctrl+C to stop"
  echo ""

  kubectl port-forward -n envoy-gateway-system pod/$POD 19000:19000
fi
