# Practice: Gateway API

**Objective**: Understand the Gateway API — the successor to Ingress, now in CKA scope — its three core resources (GatewayClass, Gateway, HTTPRoute), and how they relate. Optionally install the CRDs + NGINX Gateway Fabric to route traffic for real.

**Time**: ~20 minutes (study) / +20 (optional install)

**Prerequisites**: A running kind cluster.

> Gateway API is **CRD-based** and not installed by default — `kubectl get gatewayclass` returns "resource not found" until you install the CRDs and a controller. Part 1 is conceptual and can be done without installing anything; Part 2 is the optional hands-on install.

---

## Part 1: The model (study)

Gateway API splits Ingress's single resource into three, aligned to different roles:

| Resource | Analogy | Owned by | Purpose |
|----------|---------|----------|---------|
| **GatewayClass** | IngressClass | infra provider | Which controller implements Gateways |
| **Gateway** | the LB/listener | cluster operator | Listeners: port, protocol, hostname, TLS |
| **HTTPRoute** | Ingress rules | app developer | host/path/header matching → backend Services |

An HTTPRoute attaches to a Gateway via `parentRefs`; a Gateway references a GatewayClass via `spec.gatewayClassName`.

```
GatewayClass  <--- gatewayClassName ---  Gateway  <--- parentRefs ---  HTTPRoute  ---> Service
 (controller)                            (listener)                    (routing rules)
```

### Why it exists (vs Ingress)
- Ingress crams everything into one resource + controller-specific annotations. Gateway API is typed and portable — matching on headers, methods, query params, traffic splitting/weighting are first-class fields, not annotations.
- Role separation: operators own Gateways (and TLS/certs), developers own HTTPRoutes.

### Example manifests to know

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: web-gw
spec:
  gatewayClassName: nginx
  listeners:
  - name: http
    protocol: HTTP
    port: 80
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: shop
spec:
  parentRefs:
  - name: web-gw
  hostnames: ["shop.example.com"]
  rules:
  - matches:
    - path: { type: PathPrefix, value: /api }
    backendRefs:
    - name: api
      port: 80
  - matches:
    - path: { type: PathPrefix, value: /site }
    backendRefs:
    - name: site
      port: 80
```

### Traffic splitting (a Gateway API superpower)

```yaml
  rules:
  - backendRefs:
    - name: api-v1
      port: 80
      weight: 90
    - name: api-v2
      port: 80
      weight: 10        # 10% canary — no annotations needed
```

## Part 2 (Optional): Install and route for real

```bash
# 1. Install the Gateway API CRDs (standard channel)
kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.1.0/standard-install.yaml
kubectl get crd | grep gateway.networking.k8s.io

# 2. Install a controller — NGINX Gateway Fabric
kubectl apply -f https://github.com/nginxinc/nginx-gateway-fabric/releases/download/v1.4.0/crds.yaml
kubectl apply -f https://github.com/nginxinc/nginx-gateway-fabric/releases/download/v1.4.0/nginx-gateway.yaml
kubectl -n nginx-gateway wait --for=condition=available deploy/nginx-gateway --timeout=120s

kubectl get gatewayclass          # 'nginx' should appear
```

```bash
# 3. Backends
kubectl create namespace gw-lab
kubectl config set-context --current --namespace=gw-lab
kubectl create deployment api  --image=hashicorp/http-echo -- /http-echo -text="API"  -listen=:5678
kubectl create deployment site --image=hashicorp/http-echo -- /http-echo -text="SITE" -listen=:5678
kubectl expose deployment api  --port=80 --target-port=5678
kubectl expose deployment site --port=80 --target-port=5678

# 4. Apply the Gateway + HTTPRoute from Part 1 (adjust namespace), then:
kubectl get gateway,httproute
kubectl describe httproute shop      # check the Accepted/ResolvedRefs conditions
```

### Inspect status conditions

Gateway API leans heavily on status conditions to tell you whether wiring is valid:

```bash
kubectl get gateway web-gw -o jsonpath='{.status.conditions[*].type}'; echo
kubectl get httproute shop -o jsonpath='{.status.parents[0].conditions[*].type}'; echo
# Accepted / ResolvedRefs / Programmed — all True means it's wired correctly
```

## Part 3: Clean up

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace gw-lab
# CRDs/controller can be left installed or removed with the same apply -f ... | kubectl delete -f
```

---

## Verification Checklist

- [ ] Can name the three core resources and which role owns each
- [ ] Know how HTTPRoute → Gateway → GatewayClass link (`parentRefs`, `gatewayClassName`)
- [ ] Can write an HTTPRoute matching on path prefix to a backend Service
- [ ] Understand weighted `backendRefs` for traffic splitting
- [ ] (Optional) Installed CRDs + controller and read the Accepted/Programmed status conditions

---

## Exam Tips

- Memorize the trio and their links: **GatewayClass** (controller) ← **Gateway** (listeners) ← **HTTPRoute** (rules). `gatewayClassName` on the Gateway, `parentRefs` on the HTTPRoute.
- Gateway API is **CRD-based** — if `kubectl get gateway` errors with "resource not found," the CRDs aren't installed.
- When an HTTPRoute isn't routing, check its **status conditions** (`Accepted`, `ResolvedRefs`) — they explain misattachment or a bad backend ref, unlike Ingress which is more opaque.
- Path match uses `path: { type: PathPrefix, value: /x }` (note: `PathPrefix`, not Ingress's `Prefix`).
- It coexists with Ingress ([practice/03](./practice/03-ingress.md)) — know both; the exam may test either.
