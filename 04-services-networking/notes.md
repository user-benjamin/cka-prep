# Services & Networking

## Learning Objectives

- Understand pod-to-pod connectivity and the Kubernetes networking model
- Expose apps with ClusterIP, NodePort, and LoadBalancer Services; understand Endpoints
- Resolve Services and Pods via CoreDNS
- Route HTTP with Ingress (and the newer Gateway API)
- Define and enforce NetworkPolicies

> **kind caveats (read first)** — this domain has two, handled honestly in the exercises:
> 1. **kindnet (kind's default CNI) does NOT enforce NetworkPolicies.** You can create them, but nothing blocks traffic. [practice/04](./practice/04-network-policies.md) spins up an optional Calico-backed cluster to actually see enforcement.
> 2. **kind has no cloud LoadBalancer and no Ingress controller by default.** `type: LoadBalancer` stays `<pending>` and Ingress does nothing until you install a controller. [practice/03](./practice/03-ingress.md) installs the NGINX ingress controller; LoadBalancer options are noted in [practice/01](./practice/01-services-and-endpoints.md).

## The Networking Model (four rules)

1. Every Pod gets its own cluster-wide **unique IP**.
2. Pods on any node can reach any other Pod **without NAT**.
3. Nodes can reach all Pods (and vice versa).
4. The IP a Pod sees as its own is the same IP others use to reach it.

The **CNI plugin** (kindnet, Calico, Flannel, Cilium…) implements rules 1–4. **kube-proxy** implements Services on top by programming iptables/IPVS. On our cluster kube-proxy runs in **iptables** mode.

## Services

A Service gives a stable virtual IP (ClusterIP) + DNS name in front of a changing set of Pods. It selects Pods by label; the matching Pod IPs become its **Endpoints** (now also **EndpointSlices**).

| Type | Reachable from | Notes |
|------|----------------|-------|
| **ClusterIP** (default) | inside the cluster | stable virtual IP from the service CIDR (`10.96.0.0/16` here) |
| **NodePort** | `<anyNodeIP>:<30000-32767>` | also gets a ClusterIP; opens a port on every node |
| **LoadBalancer** | external LB IP | superset of NodePort; needs a cloud/LB provider (kind: `<pending>` without one) |
| **ExternalName** | CNAME alias | no proxying; maps the Service DNS to an external hostname |

### port vs targetPort vs nodePort

```yaml
spec:
  ports:
  - port: 80          # the Service's own port (ClusterIP:80)
    targetPort: 8080  # the container port traffic is forwarded to
    nodePort: 30080   # (NodePort only) the port opened on every node
```

### Endpoints — the #1 debugging tool

```bash
kubectl get endpoints <svc>        # or: kubectl get endpointslices
```

**No endpoints = the Service selector doesn't match any ready Pod.** This is the first thing to check when "the Service isn't working." Causes: wrong selector labels, Pods not `Ready` (failing readiness probe), or wrong `targetPort`. Hands-on: [practice/01](./practice/01-services-and-endpoints.md).

### Fast creation

```bash
kubectl expose deployment web --port=80 --target-port=8080            # ClusterIP
kubectl expose deployment web --port=80 --type=NodePort
kubectl create service clusterip web --tcp=80:8080 --dry-run=client -o yaml
```

## DNS & Service Discovery (CoreDNS)

CoreDNS runs as a Deployment in `kube-system`, fronted by the `kube-dns` Service at **10.96.0.10**. Every Pod's `/etc/resolv.conf` points there.

- **Service A record**: `<svc>.<namespace>.svc.cluster.local` → ClusterIP
- **Same namespace** shortcut: just `<svc>` resolves.
- **Pod A record** (rarely needed): `<pod-ip-dashes>.<namespace>.pod.cluster.local` (e.g. `10-244-1-5.default.pod...`).
- **Headless Service** (`clusterIP: None`): DNS returns the **Pod IPs directly** (no virtual IP) — used by StatefulSets so `web-0.web.default.svc...` addresses individual pods.

```bash
kubectl run -it --rm dns --image=busybox:1.28 --restart=Never -- nslookup <svc>.<ns>
```

> Use `busybox:1.28` for `nslookup` — newer busybox images have a broken nslookup. Hands-on: [practice/02](./practice/02-dns-service-discovery.md).

## Ingress

An **Ingress** resource defines HTTP/HTTPS routing rules (host + path → Service). It does nothing without an **Ingress controller** (NGINX, Traefik…) running in the cluster to implement it.

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: shop
spec:
  ingressClassName: nginx
  rules:
  - host: shop.example.com
    http:
      paths:
      - path: /api
        pathType: Prefix
        backend:
          service:
            name: api-svc
            port:
              number: 80
```

- `pathType`: `Prefix` (matches `/api`, `/api/x`) | `Exact` | `ImplementationSpecific`.
- TLS: reference a Secret of type `kubernetes.io/tls` under `spec.tls`.
- `ingressClassName` selects which controller handles it. Hands-on (with controller install): [practice/03](./practice/03-ingress.md).

## Gateway API (newer, now in CKA scope)

The successor to Ingress — more expressive, role-oriented. Three core resources:

- **GatewayClass** — the controller implementation (like IngressClass).
- **Gateway** — a listener (port/protocol/host) provisioned by that class.
- **HTTPRoute** — routing rules attached to a Gateway (host/path/header → backend Service).

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: shop
spec:
  parentRefs:
  - name: my-gateway
  rules:
  - matches:
    - path: { type: PathPrefix, value: /api }
    backendRefs:
    - name: api-svc
      port: 80
```

Gateway API is CRD-based — the CRDs + a controller must be installed. Study + optional install: [practice/05](./practice/05-gateway-api.md).

## NetworkPolicies

By default **all Pods can talk to all Pods**. A NetworkPolicy restricts this — but only if the CNI enforces it (kindnet does **not**; Calico/Cilium do).

Key semantics:
- A policy selects Pods via `podSelector`. Once *any* policy selects a Pod for a direction (Ingress/Egress), that Pod switches to **default-deny** for that direction — only explicitly allowed traffic passes.
- `podSelector: {}` selects **all** Pods in the namespace (common for a default-deny rule).
- Peers combine `podSelector` / `namespaceSelector` / `ipBlock`.

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: deny-all-ingress
spec:
  podSelector: {}          # all pods in this namespace
  policyTypes: ["Ingress"] # with no ingress rules below = deny all inbound
```

```yaml
# allow only pods labeled role=frontend to reach role=backend on 8080
spec:
  podSelector:
    matchLabels: { role: backend }
  policyTypes: ["Ingress"]
  ingress:
  - from:
    - podSelector:
        matchLabels: { role: frontend }
    ports:
    - protocol: TCP
      port: 8080
```

> Gotcha: `namespaceSelector` and `podSelector` in the **same `from` element** (one list item) mean AND (pods matching *both*). As **separate list items** they mean OR. Hands-on: [practice/04](./practice/04-network-policies.md).

## Debugging Flow (memorize)

1. `kubectl get endpoints <svc>` — empty? selector/readiness problem.
2. `kubectl get svc <svc> -o wide` — right `targetPort`? right type?
3. DNS: `nslookup <svc>.<ns>` from a debug pod — resolves?
4. From a pod: `wget -qO- <svc>.<ns>:<port>` or `curl` — connectivity?
5. NetworkPolicy in play? `kubectl get netpol -A` — is traffic being denied?
6. kube-proxy healthy? `kubectl get pods -n kube-system -l k8s-app=kube-proxy`.

## Commands

```bash
# Services
kubectl expose deploy web --port=80 --target-port=8080 [--type=NodePort|LoadBalancer]
kubectl get svc,endpoints,endpointslices
kubectl describe svc <svc>

# DNS
kubectl run -it --rm dns --image=busybox:1.28 --restart=Never -- nslookup <svc>.<ns>
kubectl get svc -n kube-system kube-dns
kubectl get cm -n kube-system coredns -o yaml     # the Corefile

# Ingress / Gateway
kubectl get ingress,ingressclass
kubectl get gateway,httproute,gatewayclass

# NetworkPolicy
kubectl get netpol -A
kubectl describe netpol <name>

# Connectivity test from a throwaway pod
kubectl run -it --rm net --image=nicolaka/netshoot --restart=Never -- bash
```

## Notes

*Add your notes here as you study this domain*
