# Practice: DNS and Service Discovery

**Objective**: Resolve Services and Pods through CoreDNS, understand the FQDN format, use a headless Service for per-pod DNS, and inspect/troubleshoot CoreDNS itself.

**Time**: ~20 minutes

**Prerequisites**: A running kind cluster. CoreDNS is at ClusterIP `10.96.0.10` (`kube-dns` Service in `kube-system`).

---

## Setup

```bash
kubectl create namespace dns-lab
kubectl config set-context --current --namespace=dns-lab
kubectl create deployment web --image=nginx --replicas=2
kubectl expose deployment web --port=80 --name=web-svc
```

---

## Tasks

### 1. Confirm CoreDNS is the resolver

```bash
kubectl get svc -n kube-system kube-dns          # ClusterIP 10.96.0.10
kubectl get pods -n kube-system -l k8s-app=kube-dns

# A pod's resolv.conf points at CoreDNS:
kubectl run -it --rm r --image=busybox:1.28 --restart=Never -- cat /etc/resolv.conf
# nameserver 10.96.0.10
# search dns-lab.svc.cluster.local svc.cluster.local cluster.local
```

The `search` domains are why short names work.

### 2. Resolve a Service — full FQDN and short forms

```bash
kubectl run -it --rm dns --image=busybox:1.28 --restart=Never -- sh -c '
  nslookup web-svc.dns-lab.svc.cluster.local;
  echo "--- short name (same ns) ---";
  nslookup web-svc'
```

Both resolve to the Service ClusterIP. The FQDN form is `<svc>.<namespace>.svc.cluster.local`.

> Use `busybox:1.28` — later busybox images ship a broken `nslookup`.

### 3. Cross-namespace resolution

```bash
# From the default namespace, the short name won't resolve — you need the ns:
kubectl -n default run -it --rm dns --image=busybox:1.28 --restart=Never -- \
  nslookup web-svc.dns-lab            # works (ns qualified)
```

### 4. Pod DNS records

Pods get A records of the form `<ip-with-dashes>.<ns>.pod.cluster.local`:

```bash
POD_IP=$(kubectl get pod -l app=web -o jsonpath='{.items[0].status.podIP}')
DASHED=$(echo $POD_IP | tr '.' '-')
kubectl run -it --rm dns --image=busybox:1.28 --restart=Never -- \
  nslookup ${DASHED}.dns-lab.pod.cluster.local
```

### 5. Headless Service — DNS returns Pod IPs directly

```bash
kubectl create service clusterip web-headless --clusterip="None" --tcp=80:80 || \
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: Service
metadata:
  name: web-headless
  namespace: dns-lab
spec:
  clusterIP: None
  selector:
    app: web
  ports:
  - port: 80
    targetPort: 80
EOF

kubectl run -it --rm dns --image=busybox:1.28 --restart=Never -- \
  nslookup web-headless.dns-lab
# returns the individual pod IPs, not a single virtual IP
```

Headless Services back StatefulSets, where each pod is addressable as `<pod>.<svc>.<ns>.svc.cluster.local` (e.g. `web-0.web-headless.dns-lab...`).

### 6. Inspect CoreDNS configuration (the Corefile)

```bash
kubectl get cm -n kube-system coredns -o yaml
```

Look at the `Corefile` — the `kubernetes cluster.local ...` plugin block is what serves Service/Pod records; `forward . /etc/resolv.conf` sends everything else upstream.

### 7. Troubleshoot: what a broken CoreDNS looks like

```bash
kubectl get pods -n kube-system -l k8s-app=kube-dns
kubectl logs -n kube-system -l k8s-app=kube-dns --tail=20
# If pods are CrashLooping, in-cluster name resolution fails everywhere —
# apps report "could not resolve host". Check the Corefile and pod logs.
```

### 8. Clean up

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace dns-lab
```

---

## Verification Checklist

- [ ] Confirmed pod `/etc/resolv.conf` points at CoreDNS with the right search domains
- [ ] Resolved a Service by FQDN and short name (same namespace)
- [ ] Resolved a Service from another namespace with the `.<ns>` qualifier
- [ ] Looked up a Pod A record (`<dashed-ip>.<ns>.pod.cluster.local`)
- [ ] Created a headless Service and saw DNS return individual pod IPs
- [ ] Located the CoreDNS `Corefile` in the `coredns` ConfigMap

---

## Exam Tips

- Service FQDN: `<svc>.<namespace>.svc.cluster.local`. Within the same namespace, `<svc>` alone works; across namespaces, use at least `<svc>.<namespace>`.
- **Always use `busybox:1.28` for `nslookup`** on the exam — newer tags are broken and will waste your time.
- Headless (`clusterIP: None`) = DNS returns pod IPs directly; it's how StatefulSet pods get stable per-pod DNS names.
- Cluster-wide "can't resolve" symptoms → check CoreDNS pods and the `Corefile` ConfigMap first (ties to [06-troubleshooting/notes.md](../../06-troubleshooting/notes.md) DNS section).
- CoreDNS is a normal Deployment — you can scale it, read its logs, and edit its ConfigMap like any other workload.
