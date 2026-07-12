# Example Exam Questions: Services & Networking

These questions are written in CKA exam style — imperative, task-based, with a specific context and expected deliverable.

---

## Question 1 — Expose a Deployment

**Context**: Cluster `k8s-prod`, namespace `shop`. A Deployment `catalog` runs 3 replicas listening on container port `8080`.

**Task**: Expose it internally as a ClusterIP Service named `catalog` on port `80`, forwarding to the container's `8080`.

<details>
<summary>Hints</summary>

- `kubectl expose` with `--port` and `--target-port`
- Verify with Endpoints
</details>

<details>
<summary>Solution</summary>

```bash
kubectl expose deployment catalog -n shop \
  --name=catalog --port=80 --target-port=8080

kubectl get svc catalog -n shop
kubectl get endpoints catalog -n shop     # should list 3 pod IPs
```
</details>

---

## Question 2 — Service Returns No Traffic

**Context**: Cluster `k8s-prod`, namespace `web`. Service `frontend` exists but requests to it time out. The backing Deployment's pods are `Running`.

**Task**: Diagnose why traffic isn't reaching the pods and fix it.

<details>
<summary>Hints</summary>

- Check Endpoints first
- Compare the Service selector to the pod labels, and `targetPort` to the container port
</details>

<details>
<summary>Solution</summary>

```bash
kubectl get endpoints frontend -n web
```

If **empty**: the selector doesn't match the pods (or pods aren't Ready). Compare:

```bash
kubectl get svc frontend -n web -o jsonpath='{.spec.selector}'; echo
kubectl get pods -n web --show-labels
```

Fix the selector to match the pod labels (or fix a failing readiness probe). If endpoints are **populated** but it still times out, check `targetPort` matches the container's actual port:

```bash
kubectl get svc frontend -n web -o jsonpath='{.spec.ports[0].targetPort}'; echo
```
</details>

---

## Question 3 — NodePort

**Context**: Cluster `k8s-prod`, namespace `demo`. Deployment `hello` serves on port `80`.

**Task**: Expose it on every node at a fixed port `30081`.

<details>
<summary>Hints</summary>

- Type NodePort; `nodePort` must be in 30000–32767
- `kubectl expose` then patch, or write the manifest
</details>

<details>
<summary>Solution</summary>

```yaml
apiVersion: v1
kind: Service
metadata:
  name: hello
  namespace: demo
spec:
  type: NodePort
  selector:
    app: hello
  ports:
  - port: 80
    targetPort: 80
    nodePort: 30081
```

```bash
kubectl apply -f hello-np.yaml
kubectl get svc hello -n demo        # confirm nodePort 30081
```
</details>

---

## Question 4 — DNS Resolution

**Context**: Cluster `k8s-prod`. A pod in namespace `app` must confirm it can resolve the Service `db` in namespace `data`.

**Task**: From a temporary pod, resolve the correct FQDN of the `db` Service.

<details>
<summary>Hints</summary>

- FQDN: `<svc>.<namespace>.svc.cluster.local`
- Use `busybox:1.28` for a working nslookup
</details>

<details>
<summary>Solution</summary>

```bash
kubectl run -it --rm dns --image=busybox:1.28 --restart=Never -- \
  nslookup db.data.svc.cluster.local
```

(From namespace `app`, the short name `db` would NOT resolve — it needs at least `db.data`.)
</details>

---

## Question 5 — Ingress Path Routing

**Context**: Cluster `k8s-prod`, namespace `web`. An NGINX Ingress controller is installed (class `nginx`). Services `api` and `ui` both listen on port `80`.

**Task**: Create an Ingress `web` that routes `/api` to `api` and everything else (`/`) to `ui`.

<details>
<summary>Hints</summary>

- `pathType: Prefix` is required
- More specific paths should be listed; `/` is the catch-all
</details>

<details>
<summary>Solution</summary>

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: web
  namespace: web
spec:
  ingressClassName: nginx
  rules:
  - http:
      paths:
      - path: /api
        pathType: Prefix
        backend:
          service: { name: api, port: { number: 80 } }
      - path: /
        pathType: Prefix
        backend:
          service: { name: ui, port: { number: 80 } }
```

```bash
kubectl apply -f web-ingress.yaml
kubectl describe ingress web -n web
```

Or imperatively:

```bash
kubectl create ingress web -n web --class=nginx \
  --rule="/api=api:80" --rule="/=ui:80"
```
</details>

---

## Question 6 — Default-Deny Then Allow

**Context**: Cluster `k8s-prod` (CNI enforces NetworkPolicy), namespace `secure`. Pods labeled `app=db` must only accept traffic from pods labeled `app=api` in the same namespace, on TCP 5432.

**Task**: Write the NetworkPolicy.

<details>
<summary>Hints</summary>

- Select the db pods with `podSelector`
- Allow from `app=api` on port 5432; everything else is denied implicitly
</details>

<details>
<summary>Solution</summary>

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: db-allow-api
  namespace: secure
spec:
  podSelector:
    matchLabels:
      app: db
  policyTypes: ["Ingress"]
  ingress:
  - from:
    - podSelector:
        matchLabels:
          app: api
    ports:
    - protocol: TCP
      port: 5432
```

Selecting the db pods and providing exactly one allow rule makes all *other* ingress denied automatically.
</details>

---

## Question 7 — Cross-Namespace NetworkPolicy

**Context**: Cluster `k8s-prod` (policy-enforcing CNI). Pods `app=web` in namespace `frontend` must reach `app=api` pods in namespace `backend` on port 80. The `frontend` namespace is labeled `team=web`.

**Task**: Write the ingress policy on the `api` side.

<details>
<summary>Hints</summary>

- Peer needs `namespaceSelector` (for the frontend ns) AND `podSelector` (for app=web)
- AND vs OR depends on whether they're in the same `from` element
</details>

<details>
<summary>Solution</summary>

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: api-allow-web
  namespace: backend
spec:
  podSelector:
    matchLabels:
      app: api
  policyTypes: ["Ingress"]
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          team: web
      podSelector:              # same list element as namespaceSelector = AND
        matchLabels:
          app: web
    ports:
    - protocol: TCP
      port: 80
```

Both selectors in the **same** `from` element = pods that are `app=web` **and** live in a `team=web` namespace. Splitting them into two `-` items would wrongly allow either condition alone.
</details>

---

## Question 8 — Gateway API Route

**Context**: Cluster `k8s-prod`. Gateway API CRDs and a controller (class `nginx`) are installed. A Gateway `main-gw` exists with an HTTP listener on port 80.

**Task**: Create an HTTPRoute `store` attached to `main-gw` that sends `/checkout` to Service `checkout:80`.

<details>
<summary>Hints</summary>

- `parentRefs` links to the Gateway
- Path match type is `PathPrefix`
</details>

<details>
<summary>Solution</summary>

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: store
spec:
  parentRefs:
  - name: main-gw
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /checkout
    backendRefs:
    - name: checkout
      port: 80
```

```bash
kubectl apply -f store-route.yaml
kubectl get httproute store -o jsonpath='{.status.parents[0].conditions[*].type}'; echo
# Accepted ResolvedRefs -> wired correctly
```
</details>

---

## Scoring Reference

| Question | Topic | Approximate Difficulty |
|----------|-------|------------------------|
| 1 | Expose ClusterIP | Easy |
| 2 | Debug Service via Endpoints | Medium |
| 3 | NodePort fixed port | Easy |
| 4 | DNS FQDN resolution | Easy |
| 5 | Ingress path routing | Medium |
| 6 | NetworkPolicy allow rule | Medium |
| 7 | Cross-namespace policy (AND) | Hard |
| 8 | Gateway API HTTPRoute | Medium |
