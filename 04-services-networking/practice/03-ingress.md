# Practice: Ingress — HTTP Routing

**Objective**: Install an Ingress controller in kind, then route by host and path to different backend Services, and add TLS.

**Time**: ~30 minutes

**Prerequisites**: A running kind cluster.

> **kind caveat**: an Ingress *resource* does nothing without an Ingress *controller*. kind ships none by default. Part 1 installs the NGINX controller. For the controller to receive traffic on host ports 80/443, the cluster ideally had `extraPortMappings` set at creation — if yours didn't, you can still test from **inside** the cluster against the controller Service (shown below), which is enough to practice the Ingress objects themselves.

---

## Part 1: Install the NGINX Ingress controller

```bash
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml

# Wait for it to be ready
kubectl -n ingress-nginx wait --for=condition=ready pod \
  -l app.kubernetes.io/component=controller --timeout=120s

kubectl get ingressclass          # 'nginx' should now exist
```

---

## Part 2: Two backends to route between

```bash
kubectl create namespace ing-lab
kubectl config set-context --current --namespace=ing-lab

kubectl create deployment api --image=hashicorp/http-echo -- /http-echo -text="API" -listen=:5678
kubectl create deployment site --image=hashicorp/http-echo -- /http-echo -text="SITE" -listen=:5678
kubectl expose deployment api  --port=80 --target-port=5678
kubectl expose deployment site --port=80 --target-port=5678
```

## Part 3: Path-based routing

```yaml
# ingress-path.yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: apps
  namespace: ing-lab
spec:
  ingressClassName: nginx
  rules:
  - http:
      paths:
      - path: /api
        pathType: Prefix
        backend:
          service:
            name: api
            port:
              number: 80
      - path: /site
        pathType: Prefix
        backend:
          service:
            name: site
            port:
              number: 80
```

```bash
kubectl apply -f ingress-path.yaml
kubectl get ingress apps
kubectl describe ingress apps        # shows the rules and the controller address
```

### Test it (from inside the cluster, via the controller Service)

```bash
kubectl run -it --rm curl --image=curlimages/curl --restart=Never -- \
  sh -c 'curl -s http://ingress-nginx-controller.ingress-nginx/api;
         echo; curl -s http://ingress-nginx-controller.ingress-nginx/site'
# -> API
# -> SITE
```

## Part 4: Host-based routing

```yaml
# ingress-host.yaml
  rules:
  - host: api.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service: { name: api, port: { number: 80 } }
  - host: site.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service: { name: site, port: { number: 80 } }
```

Test by overriding the Host header (no real DNS needed):

```bash
kubectl run -it --rm curl --image=curlimages/curl --restart=Never -- \
  curl -s -H 'Host: api.example.com' http://ingress-nginx-controller.ingress-nginx/
# -> API
```

## Part 5: TLS termination

```bash
# Make a self-signed cert and load it as a tls Secret
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout /tmp/tls.key -out /tmp/tls.crt -subj "/CN=api.example.com"
kubectl create secret tls api-tls --cert=/tmp/tls.crt --key=/tmp/tls.key -n ing-lab
```

```yaml
# add to the Ingress spec:
spec:
  tls:
  - hosts: ["api.example.com"]
    secretName: api-tls
```

```bash
kubectl apply -f ingress-host.yaml       # with the tls block added
kubectl run -it --rm curl --image=curlimages/curl --restart=Never -- \
  curl -sk -H 'Host: api.example.com' https://ingress-nginx-controller.ingress-nginx/
```

## Part 6: Clean up

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace ing-lab
# optionally remove the controller:
# kubectl delete -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml
```

---

## Verification Checklist

- [ ] Installed the NGINX Ingress controller and confirmed the `nginx` IngressClass exists
- [ ] Routed `/api` and `/site` to different Services with `pathType: Prefix`
- [ ] Routed by `host:` and tested with a `Host:` header override
- [ ] Terminated TLS using a `kubernetes.io/tls` Secret referenced in `spec.tls`
- [ ] Used `kubectl describe ingress` to confirm rules and backend wiring

---

## Exam Tips

- An Ingress with no controller does **nothing** — if routing "isn't working," confirm a controller + IngressClass exist first (`kubectl get ingressclass`).
- `ingressClassName` must match an installed controller's class (`nginx` here). Forgetting it is a common "my ingress is ignored" cause.
- `pathType` is **required** in `networking.k8s.io/v1`. `Prefix` is the usual choice; `Exact` matches the whole path only.
- TLS = a Secret of type `kubernetes.io/tls` (keys `tls.crt`/`tls.key`), referenced under `spec.tls[].secretName` with matching `hosts`.
- `kubectl create ingress` exists for fast generation: `kubectl create ingress apps --rule="/api=api:80" --rule="/site=site:80" --class=nginx`.
