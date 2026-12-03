# Gateway API Migration Guide

## Overview
This project manages the migration from Kubernetes Ingress to Gateway API for weather website
services running on a self-hosted Kubernetes cluster. Designed to be reused across cluster
generations — see **Cluster History** below.

**Migration Status**: Deployed and ready for testing

## Quick Reference

**Gateway API NodePort**: `30458` (constant across clusters)  
**Control-plane IP**: varies by cluster — see Cluster History  
**Gateway API Endpoint (v1.36)**: `http://192.168.100.208:30458`  
**Gateway API Endpoint (v1.33)**: `http://192.168.100.204:30458`

| Website | Hostname | Status |
|---------|----------|--------|
| Campton Hills Weather (.com) | camptonhillsweather.com | Retired 2026-11-08 |
| Campton Hills Weather (.net) | camptonhillsweather.net | Retired 2026-11-08 |
| Naperville Weather (.com) | napervilleweather.com | Ready (served by nwrtlsdr since 2026-12-03; route in k8sNwRtlSdr.com) |
| Naperville Weather (.net) | napervilleweather.net | Retired 2026-12-02 (now WeeWX/DivumWX, outside the cluster) |
| Sanibel Captiva Weather (old) | old.sancapweather.com | Ready |
| Sanibel Captiva Weather | sancapweather.com | Ready |
| kuard (hello-world) | kuard.kozik.net | Ready (v1.36 only) |

**Testing**: `curl -H "Host: <hostname>" http://<node-ip>:30458/`

**Migration**: Update Cloudflare tunnel routes one hostname at a time, pointing to the new
cluster's node IP on port 30458. Rollback = point back to old cluster IP.

## Cluster History

| Cluster | Nodes | Control-plane IP | Gateway API CRDs | Envoy Gateway | Deployed |
|---------|-------|-----------------|-----------------|---------------|----------|
| knode204-v133 | knode204–207 | 192.168.100.204 | v1.2.1 | v1.2.4 | 2025-11 |
| knode208-v136 | knode208–211 | 192.168.100.208 | v1.5.1 | v1.5.1 | 2026-06 |

## Why Gateway API?

Kubernetes Ingress was officially deprecated at KubeCon 2025 (November). Gateway API is the official successor from the Kubernetes SIG-Network team and provides:

- **Future-proof**: Versioned API (v1) with proper deprecation lifecycle
- **Standards-based**: No vendor lock-in, portable across implementations
- **More expressive**: Better routing capabilities than Ingress
- **Role-oriented**: Separation of concerns for infrastructure vs. application teams

## Why Envoy Gateway?

Envoy Gateway was chosen for several key reasons:

1. **Standards-first**: Built specifically for Gateway API without vendor-specific extensions
2. **CNCF Project**: Envoy Proxy is a CNCF graduated project with strong governance
3. **Low deprecation risk**: Reference implementation for Gateway API standard
4. **Simple deployment**: Similar architecture to nginx-ingress
5. **No vendor lock-in**: Pure Gateway API resources, easy to switch if needed

## Current Infrastructure

### Existing Ingress Setup
- **Controller**: nginx ingress controller
- **Namespace**: ingress-nginx
- **Exposure**: NodePort 30457 (HTTP), 30766 (HTTPS)
- **External TLS**: Handled by Cloudflare tunnel
- **Services**: 6 active weather websites in default namespace

| Ingress | Hostname | Service |
|---------|----------|---------|
| chwcom-ingress | camptonhillsweather.com | chwcom |
| chwnet-ingress | camptonhillsweather.net | chwnet |
| nwcom-ingress | napervilleweather.com | nwcom |
| nwnet-ingress | napervilleweather.net | nwnet |
| scwcom-ingress | old.sancapweather.com | scwcom |
| scwvuecom-ingress | sancapweather.com | scwvuecom |

**Note**: nscwcom (new.sancapweather.com) has been retired in favor of scwvuecom.

## New Gateway API Setup

### Architecture
- **Controller**: Envoy Gateway
- **Namespace**: envoy-gateway-system
- **Exposure**: NodePort 30458 (HTTP) - deliberately different to run side-by-side
- **Gateway**: Single shared Gateway resource (weather-gateway)
- **Routes**: Individual HTTPRoute per service

### Directory Structure
```
gatewayapi/
├── README.md                              # This file
├── controller/                            # Controller installation files
│   ├── envoy-gateway-v1.2.4-install.yaml # Envoy Gateway (v1.2.4 — used on v1.33 cluster)
│   ├── envoy-gateway-v1.5.1-install.yaml # Envoy Gateway (v1.5.1 — used on v1.36 cluster)
│   └── gatewayclass.yaml                  # GatewayClass definition (unchanged across clusters)
├── gateway/
│   └── weather-gateway.yaml              # Gateway resource + NodePort service (port 30458)
├── routes/                                # HTTPRoute resources
│   ├── chwcom-httproute.yaml      # RETIRED (commented out)
│   ├── chwnet-httproute.yaml      # RETIRED (commented out)
│   ├── kuard-httproute.yaml               # hello-world sanity check (kuard.kozik.net)
│   ├── phpmyadmin-httproute.yaml
│   ├── scwcom-httproute.yaml
│   ├── scwvuecom-httproute.yaml
│   └── wordpress-httproute.yaml
└── scripts/                               # Monitoring helper scripts
    ├── envoy-admin.sh                     # Access admin interface
    ├── gateway-stats.sh                   # Quick stats overview
    ├── watch-traffic.sh                   # Real-time traffic viewer
    └── error-logs.sh                      # Error and slow request finder
```

## Prerequisites

- Kubernetes cluster v1.23+ (you have v1.33 ✓)
- kubectl configured for cluster access
- Helm 3.x (for Envoy Gateway installation)

## Installation Steps

### Step 1: Install Gateway API CRDs

The Gateway API requires Custom Resource Definitions (CRDs) for Gateway, HTTPRoute, etc.
Check https://github.com/kubernetes-sigs/gateway-api/releases for the current stable version.

```bash
# Install Gateway API CRDs (v1.5.1 — current as of June 2026)
kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.5.1/standard-install.yaml

# Verify CRDs are installed
kubectl get crd | grep gateway.networking.k8s.io
```

Expected output should include:
- gatewayclasses.gateway.networking.k8s.io
- gateways.gateway.networking.k8s.io
- httproutes.gateway.networking.k8s.io
- referencegrants.gateway.networking.k8s.io

### Step 2: Install Envoy Gateway

Envoy Gateway is installed using kubectl. Use the local file matching your target version.
Check https://github.com/envoyproxy/gateway/releases for the current stable version.

```bash
# Install Envoy Gateway controller from local file (v1.5.1 — current as of June 2026)
kubectl apply -f controller/envoy-gateway-v1.5.1-install.yaml

# To download a newer version for future clusters:
# curl -fsSL https://github.com/envoyproxy/gateway/releases/download/vX.Y.Z/install.yaml \
#   -o controller/envoy-gateway-vX.Y.Z-install.yaml

# Verify controller is running
kubectl get pods -n envoy-gateway-system

# You should see:
# - envoy-gateway-<hash> pod in Running status
# - eg-gateway-helm-certgen-<hash> pod in Completed status
```

**Note**: The Envoy Gateway install.yaml bundles its own Gateway API CRD versions. When
applied after a newer standard-install.yaml, you will see annotation-size or conflict errors.
These are harmless — all necessary resources are created successfully.

Now create the GatewayClass (this tells Envoy Gateway to start managing Gateways):

```bash
# Create GatewayClass
kubectl apply -f controller/gatewayclass.yaml

# Verify GatewayClass is accepted
kubectl get gatewayclass
```

Expected output:
```
NAME   CONTROLLER                                      ACCEPTED   AGE
eg     gateway.envoyproxy.io/gatewayclass-controller   True       5s
```

The GatewayClass named `eg` should show `ACCEPTED=True`.

### Step 3: Deploy Gateway Resource

The Gateway is the entry point for all traffic, similar to the nginx ingress controller.

```bash
# Deploy the Gateway and its NodePort service
kubectl apply -f gateway/weather-gateway.yaml

# Verify Gateway is ready
kubectl get gateway -n envoy-gateway-system
kubectl get svc -n envoy-gateway-system envoy-gateway-nodeport
```

Expected:
- Gateway `weather-gateway` will show `PROGRAMMED=False` with `AddressNotAssigned` — this is
  normal when using NodePort instead of LoadBalancer. The data plane proxy pod still runs and
  routes traffic correctly. Confirm the proxy is up: `kubectl get pods -n envoy-gateway-system`
- Service `envoy-gateway-nodeport` exposed on NodePort 30458

### Step 4: Deploy HTTPRoutes

Deploy routing rules for all 6 weather services:

```bash
# Deploy all HTTPRoutes
kubectl apply -f routes/

# Verify HTTPRoutes are accepted
kubectl get httproutes -n default
```

All routes should show `ACCEPTED=True` and `PARENTS` referencing `weather-gateway`.

## Migration Process (Zero Downtime)

The migration uses a **side-by-side** approach where both Ingress and Gateway API run simultaneously.

### Phase 1: Parallel Deployment (Current State)

Both systems are running:
- **Ingress**: NodePort 30457 (serving production traffic)
- **Gateway API**: NodePort 30458 (ready for testing)

### Phase 2: Testing

Test each route through the new Gateway API endpoint:

```bash
# From a machine that can reach the cluster
# Test each hostname by temporarily pointing it to the new port

curl -H "Host: camptonhillsweather.com" http://<node-ip>:30458/
curl -H "Host: camptonhillsweather.net" http://<node-ip>:30458/
curl -H "Host: napervilleweather.com" http://<node-ip>:30458/
curl -H "Host: napervilleweather.net" http://<node-ip>:30458/
curl -H "Host: old.sancapweather.com" http://<node-ip>:30458/
curl -H "Host: sancapweather.com" http://<node-ip>:30458/
```

Each should return the expected website content.

### Phase 3: Cloudflare Tunnel Migration

Update Cloudflare tunnel routes **one at a time**:

1. In Cloudflare Zero Trust Dashboard → Access → Tunnels → Your Tunnel
2. For each Public Hostname route:
   - **Old cluster**: `http://<old-node-ip>:30457` (or 30458 if already on Gateway API)
   - **New cluster**: `http://<new-node-ip>:30458`
3. Save and test the site
4. If successful, move to next site
5. If issues occur, revert to port 30457

**Recommended migration order** (least critical to most critical):
1. old.sancapweather.com (scwcom)
2. camptonhillsweather.net (chwnet)
3. napervilleweather.net (nwnet)
4. camptonhillsweather.com (chwcom)
5. napervilleweather.com (nwcom)
6. sancapweather.com (scwvuecom)

### Phase 4: Verify All Traffic Migrated

```bash
# Check Ingress traffic (should drop to zero)
kubectl logs -n ingress-nginx deployment/ingress-nginx-controller --tail=100

# Check Gateway traffic (should show activity)
kubectl logs -n envoy-gateway-system deployment/envoy-gateway --tail=100
```

### Phase 5: Cleanup (After Full Migration)

**WARNING**: Only perform after ALL sites successfully migrated and stable for 24-48 hours.

```bash
# Remove Ingress resources
kubectl delete ingress chwcom-ingress
kubectl delete ingress chwnet-ingress
kubectl delete ingress nwcom-ingress
kubectl delete ingress nwnet-ingress
kubectl delete ingress scwcom-ingress
kubectl delete ingress scwvuecom-ingress

# Note: nscwcom ingress was not migrated and can be deleted separately if needed:
# kubectl delete ingress nscwcom

# Optionally uninstall nginx ingress controller
helm uninstall ingress-nginx -n ingress-nginx
kubectl delete namespace ingress-nginx
```

## Rollback Procedures

If issues occur during migration:

### Rollback Individual Site
Simply change Cloudflare tunnel back to port 30457 for affected hostname.

### Complete Rollback
```bash
# Delete all HTTPRoutes
kubectl delete -f routes/

# Delete Gateway
kubectl delete -f gateway/weather-gateway.yaml

# Uninstall Envoy Gateway (optional)
helm uninstall eg -n envoy-gateway-system

# Uninstall Gateway API CRDs (optional)
kubectl delete -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.2.1/standard-install.yaml
```

Your Ingress setup remains untouched and continues serving traffic.

## Troubleshooting

### Envoy Gateway Installation Issues

**CRD annotation size error during installation:**
```
The CustomResourceDefinition "envoyproxies.gateway.envoyproxy.io" is invalid:
metadata.annotations: Too long: may not be more than 262144 bytes
```

This is a known issue with the install.yaml. Despite the error, all necessary resources are created successfully. You can safely ignore this error.

**GatewayClass not found:**
```bash
kubectl get gatewayclass
# No resources found
```

The GatewayClass is not included in the install.yaml and must be created manually:
```bash
kubectl apply -f controller/gatewayclass.yaml
```

**Helm installation fails:**
If you try using Helm and get a 404 error for the repository, this is expected. Use the kubectl installation method documented in Step 2 instead.

### Gateway Not Becoming Ready

```bash
# Check Gateway status
kubectl describe gateway weather-gateway -n envoy-gateway-system

# Check Envoy Gateway controller logs
kubectl logs -n envoy-gateway-system deployment/envoy-gateway
```

### HTTPRoute Not Accepted

```bash
# Check HTTPRoute status
kubectl describe httproute <route-name> -n default

# Common issues:
# - Service doesn't exist
# - Service port mismatch
# - Gateway not ready
```

### No Traffic Reaching Backend

```bash
# Verify service exists and has endpoints
kubectl get svc <service-name> -n default
kubectl get endpoints <service-name> -n default

# Check Gateway logs for routing
kubectl logs -n envoy-gateway-system -l gateway.envoy-gateway.io/owning-gateway-name=weather-gateway
```

### Service Port Verification

If backends aren't reachable, verify the actual service ports:

```bash
# Check each service port
kubectl get svc chwcom chwnet nscwcom nwcom nwnet scwcom scwvuecom -n default

# If ports differ from 80, update the corresponding HTTPRoute
# Edit routes/<service>-httproute.yaml and change backendRefs[].port
```

## Important Notes

### Service Port Configuration
The HTTPRoute manifests assume all backend services listen on **port 80**. If your services use different ports, update the `backendRefs[].port` value in each HTTPRoute file.

To check service ports:
```bash
kubectl get svc -n default | grep -E 'chwcom|chwnet|nscwcom|nwcom|nwnet|scwcom|scwvuecom'
```

### Namespace Assumptions
- Backend services are in: `default` namespace
- Gateway API controller in: `envoy-gateway-system` namespace
- Gateway resource in: `envoy-gateway-system` namespace
- HTTPRoutes in: `default` namespace

If your services are in different namespaces, update the `namespace:` fields in the HTTPRoute files.

### No TLS Configuration
Since Cloudflare handles all TLS termination, the Gateway only listens on HTTP port 80. This is intentional and matches your current Ingress setup.

## Future Cluster Rebuilds

To deploy this on a new cluster:

```bash
# 1. Check latest versions before starting:
#    Gateway API CRDs: https://github.com/kubernetes-sigs/gateway-api/releases
#    Envoy Gateway:    https://github.com/envoyproxy/gateway/releases

# 2. Install Gateway API CRDs (update version as needed)
kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.5.1/standard-install.yaml

# 3. Download and save the Envoy Gateway install.yaml for the repo
cd ~/projects/gatewayapi
curl -fsSL https://github.com/envoyproxy/gateway/releases/download/v1.5.1/install.yaml \
  -o controller/envoy-gateway-v1.5.1-install.yaml

# 4. Install Envoy Gateway
kubectl apply -f controller/envoy-gateway-v1.5.1-install.yaml

# 5. Create GatewayClass
kubectl apply -f controller/gatewayclass.yaml

# 6. Deploy Gateway (NodePort 30458) and verify proxy pod is Running
kubectl apply -f gateway/
kubectl get pods -n envoy-gateway-system

# 7. Apply kuard route first for end-to-end smoke test
kubectl apply -f routes/kuard-httproute.yaml
curl -H "Host: kuard.kozik.net" http://<node-ip>:30458/

# 8. Once verified, apply remaining routes one at a time
#    (or all at once after kuard smoke test passes)
kubectl apply -f routes/

# 9. Update Cloudflare tunnel hostnames to point to <node-ip>:30458
#    Update Cluster History table in this README
```

## Day-to-Day Operations Tutorial

### Essential kubectl Commands

Gateway API resources work just like Ingress, but with different resource names:

```bash
# List all Gateways (equivalent to: kubectl get ingress)
kubectl get gateway -A
kubectl get gtw -A                    # Short name

# List all HTTPRoutes
kubectl get httproute -A

# See both together (most useful)
kubectl get gateway,httproute -A

# List GatewayClasses (like IngressClasses)
kubectl get gatewayclass
kubectl get gc                        # Short name

# Describe for details
kubectl describe gateway weather-gateway -n envoy-gateway-system
kubectl describe httproute chwcom-route -n default

# Watch for changes
kubectl get httproute -w -n default
```

**Quick Reference - Short Names:**
| Resource | Short Name | Example |
|----------|------------|---------|
| Gateway | `gtw` | `kubectl get gtw -A` |
| HTTPRoute | *(none)* | `kubectl get httproute -A` |
| GatewayClass | `gc` | `kubectl get gc` |

**Recommended Bash Aliases** (add to `~/.bashrc`):
```bash
alias kgw='kubectl get gateway -A'
alias kgr='kubectl get httproute -A'
alias kgwr='kubectl get gateway,httproute -A'
```

### Adding New Services to Gateway API

**The key concept:** One Gateway can serve MANY HTTPRoutes (just like one nginx ingress controller served many Ingress resources).

#### Option 1: Use Existing Gateway (Recommended)

For most use cases, just create a new HTTPRoute pointing to the existing `weather-gateway`:

```bash
# Create a new HTTPRoute file
cat > routes/myapp-httproute.yaml <<'EOF'
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: myapp-route
  namespace: default
spec:
  parentRefs:
  - name: weather-gateway              # Reuse existing Gateway
    namespace: envoy-gateway-system
  hostnames:
  - "myapp.example.com"
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: "/"
    backendRefs:
    - name: myapp-service              # Your service name
      port: 80                          # Your service port
EOF

# Deploy it
kubectl apply -f routes/myapp-httproute.yaml

# Verify
kubectl get httproute myapp-route -n default

# Add to Cloudflare tunnel pointing to: http://<node-ip>:30458
```

That's it! The same Gateway will now route `myapp.example.com` to your new service.

#### Option 2: Create Separate Gateway (Advanced)

Only create a separate Gateway if you need:
- Different teams/security boundaries
- Different protocols (TCP vs HTTP vs gRPC)
- Different configurations (timeouts, rate limits)
- Multi-tenancy isolation

Example separate Gateway:
```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: admin-gateway
  namespace: envoy-gateway-system
spec:
  gatewayClassName: eg
  listeners:
  - name: https
    protocol: HTTPS
    port: 443
    tls:
      mode: Terminate
      certificateRefs:
      - name: admin-cert
```

### Managing Multiple Services - Best Practices

**File organization:**
```bash
routes/
├── chwcom-httproute.yaml        # RETIRED (commented out)
├── chwnet-httproute.yaml        # RETIRED (commented out)
├── nwcom-httproute.yaml
├── myapp-httproute.yaml         # Your new app
├── blog-httproute.yaml          # Another app
└── api-httproute.yaml           # API service
```

**Deploy all at once:**
```bash
kubectl apply -f routes/

# Or selectively
kubectl apply -f routes/myapp-httproute.yaml
```

**Common patterns:**

1. **Path-based routing** (same hostname, different paths):
```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: multi-path-route
spec:
  parentRefs:
  - name: weather-gateway
    namespace: envoy-gateway-system
  hostnames:
  - "example.com"
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: "/api"
    backendRefs:
    - name: api-service
      port: 8080
  - matches:
    - path:
        type: PathPrefix
        value: "/blog"
    backendRefs:
    - name: blog-service
      port: 80
  - matches:
    - path:
        type: PathPrefix
        value: "/"
    backendRefs:
    - name: frontend-service
      port: 80
```

2. **Multiple backends** (load balancing):
```yaml
spec:
  rules:
  - backendRefs:
    - name: app-v1
      port: 80
      weight: 90
    - name: app-v2
      port: 80
      weight: 10    # 10% traffic to new version
```

3. **Header-based routing**:
```yaml
spec:
  rules:
  - matches:
    - headers:
      - name: "X-API-Version"
        value: "v2"
    backendRefs:
    - name: api-v2
      port: 8080
```

### Kubernetes Cluster Upgrades

Gateway API is designed to be upgrade-friendly and independent of Kubernetes versions.

#### Before Upgrading Kubernetes (v1.33 → v1.34+)

```bash
# 1. Check current Gateway API version
kubectl get crd gateways.gateway.networking.k8s.io -o jsonpath='{.spec.versions[*].name}'

# 2. Check current Envoy Gateway version
kubectl get deployment envoy-gateway -n envoy-gateway-system \
  -o jsonpath='{.spec.template.spec.containers[0].image}'

# 3. (Optional) Upgrade Gateway API CRDs first
# Check latest: https://github.com/kubernetes-sigs/gateway-api/releases
kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.2.1/standard-install.yaml

# 4. Verify everything still works
kubectl get gateway,httproute -A
curl -H "Host: camptonhillsweather.com" http://<node-ip>:30458/ -I
```

#### After Upgrading Kubernetes

```bash
# 1. Verify Gateway API resources survived
kubectl get gatewayclass
kubectl get gateway -A
kubectl get httproute -A

# 2. Check Envoy Gateway is healthy
kubectl get pods -n envoy-gateway-system
kubectl logs -n envoy-gateway-system deployment/envoy-gateway --tail=50

# 3. Test all routes
for host in camptonhillsweather.com napervilleweather.com sancapweather.com; do
  echo "Testing $host..."
  curl -H "Host: $host" http://<node-ip>:30458/ -I -s | head -1
done

# 4. (Optional) Upgrade Envoy Gateway if needed
# Check compatibility: https://gateway.envoyproxy.io/docs/install/
kubectl apply -f https://github.com/envoyproxy/gateway/releases/download/v1.2.4/install.yaml
```

#### Gateway API Upgrade Policy

**Good news:** Gateway API v1 is stable with proper versioning:
- ✅ **No breaking changes** in v1.x releases
- ✅ **Deprecations** have minimum 1-year notice
- ✅ **Independent** of Kubernetes version
- ✅ **Backward compatible** within major version

**What won't break:**
- Your HTTPRoute manifests
- Your Gateway configuration
- Your existing traffic routing

**When to upgrade Gateway API:**
- New features you want to use
- Security patches
- Before Kubernetes upgrade (optional but safe)

### Monitoring and Troubleshooting

**Check Gateway health:**
```bash
# Gateway status
kubectl get gateway weather-gateway -n envoy-gateway-system
kubectl describe gateway weather-gateway -n envoy-gateway-system

# Should show: Accepted=True, Programmed=True
```

**Check HTTPRoute status:**
```bash
# List all routes and their status
kubectl get httproute -A

# Detail on specific route
kubectl describe httproute chwcom-route -n default

# Look for: Accepted=True, ResolvedRefs=True
```

**Check backend services:**
```bash
# Verify service exists and has endpoints
kubectl get svc chwcom -n default
kubectl get endpoints chwcom -n default

# Service should have at least one endpoint IP
```

**View logs:**
```bash
# Envoy Gateway controller logs
kubectl logs -n envoy-gateway-system deployment/envoy-gateway --tail=100 -f

# Envoy proxy logs (actual traffic)
kubectl logs -n envoy-gateway-system \
  -l gateway.envoyproxy.io/owning-gateway-name=weather-gateway --tail=100 -f
```

**Test connectivity:**
```bash
# From outside cluster
curl -H "Host: camptonhillsweather.com" http://<node-ip>:30458/ -v

# From inside cluster
kubectl run -it --rm debug --image=curlimages/curl --restart=Never -- \
  curl -H "Host: camptonhillsweather.com" http://envoy-gateway-nodeport.envoy-gateway-system.svc.cluster.local/
```

### Common Maintenance Tasks

**Update an HTTPRoute:**
```bash
# Edit the file
vim routes/chwcom-httproute.yaml

# Apply changes
kubectl apply -f routes/chwcom-httproute.yaml

# Changes take effect immediately (no pod restarts needed)
```

**Temporarily disable a route:**
```bash
# Delete HTTPRoute (Gateway stays running)
kubectl delete httproute chwcom-route -n default

# Re-enable later
kubectl apply -f routes/chwcom-httproute.yaml
```

**Change backend service:**
```bash
# Just edit the HTTPRoute file and change the backendRef:
spec:
  rules:
  - backendRefs:
    - name: new-service-name    # Change this
      port: 8080                 # And/or this
```

**Add www redirect:**
```bash
# Create redirect HTTPRoute
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: www-redirect
spec:
  parentRefs:
  - name: weather-gateway
    namespace: envoy-gateway-system
  hostnames:
  - "www.camptonhillsweather.com"
  rules:
  - filters:
    - type: RequestRedirect
      requestRedirect:
        hostname: camptonhillsweather.com
        statusCode: 301
```

### Monitoring and Observability

Gateway API provides rich monitoring capabilities through logs, metrics, and admin interfaces.

#### Quick Monitoring Scripts

Three helper scripts are available in `scripts/`:

```bash
# View overall Gateway stats and recent traffic
./scripts/gateway-stats.sh

# Watch live traffic in real-time
./scripts/watch-traffic.sh

# Show errors and slow requests
./scripts/error-logs.sh
```

#### Viewing Logs

**Controller logs** (manages Gateway/HTTPRoute resources):
```bash
# View controller logs
kubectl logs -n envoy-gateway-system deployment/envoy-gateway --tail=100 -f

# Search for specific events
kubectl logs -n envoy-gateway-system deployment/envoy-gateway | grep -i httproute
kubectl logs -n envoy-gateway-system deployment/envoy-gateway | grep -i error
```

**Traffic logs** (actual HTTP requests):
```bash
# View traffic logs (JSON format)
kubectl logs -n envoy-gateway-system \
  -l gateway.envoyproxy.io/owning-gateway-name=weather-gateway \
  --tail=100 -f --all-containers=true

# Parse with jq for readable output
kubectl logs -n envoy-gateway-system \
  -l gateway.envoyproxy.io/owning-gateway-name=weather-gateway \
  --tail=20 --all-containers=true | \
  jq -r '[.start_time, .":authority", .method, .response_code, .duration + "ms"] | @tsv'
```

**Log fields explained:**
- `start_time`: Request timestamp
- `:authority`: Hostname (camptonhillsweather.com, etc.)
- `method`: HTTP method (GET, POST, etc.)
- `x-envoy-origin-path`: Request path
- `response_code`: HTTP status (200, 404, 500, etc.)
- `duration`: Request duration in milliseconds
- `upstream_host`: Backend pod that handled the request
- `route_name`: Which HTTPRoute matched
- `x-forwarded-for`: Client IP address
- `user-agent`: Client browser/tool

#### Envoy Admin Interface

Access the Envoy admin interface for detailed stats and configuration:

```bash
# Run the helper script
./scripts/envoy-admin.sh

# Or manually port-forward
POD=$(kubectl get pod -n envoy-gateway-system \
  -l gateway.envoyproxy.io/owning-gateway-name=weather-gateway \
  -o jsonpath='{.items[0].metadata.name}')

kubectl port-forward -n envoy-gateway-system pod/$POD 19000:19000
```

Then open in browser: `http://localhost:19000`

**Useful endpoints:**
- `/` - Admin home page
- `/stats` - Detailed Prometheus-format metrics
- `/config_dump` - Current Envoy configuration (JSON)
- `/clusters` - Backend cluster health status
- `/listeners` - Listener configuration
- `/server_info` - Envoy version and uptime
- `/runtime` - Runtime configuration values

#### Common Monitoring Tasks

**Check traffic volume by hostname:**
```bash
kubectl logs -n envoy-gateway-system \
  -l gateway.envoyproxy.io/owning-gateway-name=weather-gateway \
  --tail=1000 --all-containers=true | \
  jq -r '.":authority"' | sort | uniq -c | sort -rn
```

**Find slow requests (>1000ms):**
```bash
kubectl logs -n envoy-gateway-system \
  -l gateway.envoyproxy.io/owning-gateway-name=weather-gateway \
  --tail=1000 --all-containers=true | \
  jq 'select(.duration | tonumber > 1000) | {time: .start_time, host: .":authority", duration: .duration, path: .x-envoy-origin-path}'
```

**Find all errors (non-200 responses):**
```bash
kubectl logs -n envoy-gateway-system \
  -l gateway.envoyproxy.io/owning-gateway-name=weather-gateway \
  --tail=1000 --all-containers=true | \
  jq 'select(.response_code != "200") | {time: .start_time, host: .":authority", code: .response_code, path: .x-envoy-origin-path}'
```

**Check which backends are receiving traffic:**
```bash
kubectl logs -n envoy-gateway-system \
  -l gateway.envoyproxy.io/owning-gateway-name=weather-gateway \
  --tail=100 --all-containers=true | \
  jq -r '[.":authority", .upstream_host] | @tsv' | sort | uniq
```

#### Prometheus Metrics (Advanced)

Envoy Gateway exposes Prometheus metrics on the admin interface:

```bash
# Get metrics
curl http://localhost:19000/stats/prometheus

# Key metrics to watch:
# - envoy_http_downstream_rq_total - Total requests
# - envoy_http_downstream_rq_xx - Requests by status code (2xx, 4xx, 5xx)
# - envoy_http_downstream_rq_time - Request duration histogram
# - envoy_cluster_upstream_rq_total - Requests to backends
# - envoy_cluster_membership_healthy - Healthy backend count
```

If you set up Prometheus/Grafana, scrape: `http://envoy-pod:19001/stats/prometheus`

#### Log Retention

Gateway logs are ephemeral (pod logs). For long-term retention, consider:

1. **Kubernetes logging solution** (recommended):
   - Loki + Grafana (lightweight)
   - ELK stack (feature-rich)
   - Cloud-native logging if on EKS/GKE/AKS

2. **Simple file-based logging**:
   ```bash
   # Save logs to file for analysis
   kubectl logs -n envoy-gateway-system \
     -l gateway.envoyproxy.io/owning-gateway-name=weather-gateway \
     --tail=10000 --all-containers=true > gateway-logs-$(date +%Y%m%d).json
   ```

#### Health Checks

Check if Gateway is healthy and serving traffic:

```bash
# Gateway resource status
kubectl get gateway weather-gateway -n envoy-gateway-system

# HTTPRoute status
kubectl get httproute -n default

# Pod health
kubectl get pods -n envoy-gateway-system

# Test connectivity
curl -H "Host: napervilleweather.com" http://<node-ip>:30458/ -I
```

### Performance and Scaling

**Gateway API is more efficient than Ingress:**
- Routes update instantly (no nginx reload)
- Better resource utilization
- More granular control

**Scaling Envoy Gateway:**
```bash
# Increase replicas if needed
kubectl scale deployment envoy-gateway -n envoy-gateway-system --replicas=3

# Or edit the deployment
kubectl edit deployment envoy-gateway -n envoy-gateway-system
```

**Resource limits** (already set by default, but can be adjusted):
```bash
kubectl set resources deployment envoy-gateway -n envoy-gateway-system \
  --limits=cpu=1000m,memory=1Gi \
  --requests=cpu=100m,memory=256Mi
```

## Additional Resources

- [Gateway API Documentation](https://gateway-api.sigs.k8s.io/)
- [Envoy Gateway Documentation](https://gateway.envoyproxy.io/)
- [Gateway API v1 Release Notes](https://kubernetes.io/blog/2023/10/31/gateway-api-ga/)

## Best Practices Restored

This migration returns your cluster to Kubernetes best practices:
- ✅ Using official Kubernetes APIs (Gateway API)
- ✅ Proper traffic routing through ingress layer
- ✅ No direct NodePort exposure to services
- ✅ Separation of infrastructure and application concerns

## Support

For issues:
- Check troubleshooting section above
- Review Gateway API docs: https://gateway-api.sigs.k8s.io/
- Check Envoy Gateway issues: https://github.com/envoyproxy/gateway/issues
