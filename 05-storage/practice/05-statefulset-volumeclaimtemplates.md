# Practice: StatefulSet Storage with volumeClaimTemplates

**Objective**: Give each StatefulSet pod its own persistent volume via `volumeClaimTemplates`, and see that per-pod PVCs persist across pod deletion and scale-down (the data-safety guarantee).

**Time**: ~20 minutes

**Prerequisites**: A running kind cluster. Builds on the StatefulSet basics in [03-workloads/practice/06](../../03-workloads-scheduling/practice/06-jobs-cronjobs-daemonsets.md).

---

## Setup

```bash
kubectl create namespace sts-lab
kubectl config set-context --current --namespace=sts-lab
```

---

## Tasks

### 1. Headless Service + StatefulSet with a volumeClaimTemplate

```yaml
# sts.yaml
apiVersion: v1
kind: Service
metadata:
  name: web
  namespace: sts-lab
spec:
  clusterIP: None            # headless — required by the StatefulSet
  selector: { app: web }
  ports:
  - port: 80
---
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: web
  namespace: sts-lab
spec:
  serviceName: web
  replicas: 3
  selector:
    matchLabels: { app: web }
  template:
    metadata:
      labels: { app: web }
    spec:
      containers:
      - name: nginx
        image: nginx
        volumeMounts:
        - name: data
          mountPath: /usr/share/nginx/html
  volumeClaimTemplates:
  - metadata:
      name: data
    spec:
      accessModes: ["ReadWriteOnce"]
      resources:
        requests:
          storage: 1Gi
```

```bash
kubectl apply -f sts.yaml
kubectl get pods -l app=web -w         # web-0, web-1, web-2 created in order
```

### 2. Observe one PVC per pod, auto-named

```bash
kubectl get pvc
# data-web-0   Bound
# data-web-1   Bound
# data-web-2   Bound
```

The PVC name is `<template-name>-<statefulset>-<ordinal>`. Each is an independent volume — `web-0` cannot see `web-1`'s data.

### 3. Write unique data to each pod's volume

```bash
for i in 0 1 2; do
  kubectl exec web-$i -- sh -c "echo 'I am web-$i' > /usr/share/nginx/html/id.txt"
done
kubectl exec web-1 -- cat /usr/share/nginx/html/id.txt      # I am web-1
```

### 4. Delete a pod — the SAME identity and volume come back

```bash
kubectl delete pod web-1
kubectl get pods -l app=web -w         # web-1 recreated (same name)
kubectl exec web-1 -- cat /usr/share/nginx/html/id.txt      # STILL "I am web-1"
```

The recreated `web-1` re-attaches to its existing PVC `data-web-1` — stable identity **and** stable storage. Contrast a Deployment, where a replacement pod gets a random name and (with a shared PVC) no per-pod data.

### 5. Scale down — PVCs are retained, not deleted

```bash
kubectl scale statefulset web --replicas=1
kubectl get pods -l app=web            # only web-0 remains
kubectl get pvc                         # data-web-1 and data-web-2 STILL EXIST
```

This is deliberate: StatefulSet PVCs survive scale-down so you don't lose data. Scaling back up reuses them:

```bash
kubectl scale statefulset web --replicas=3
kubectl exec web-2 -- cat /usr/share/nginx/html/id.txt      # "I am web-2" — data preserved
```

### 6. Full delete leaves the PVCs too

```bash
kubectl delete statefulset web
kubectl get pvc                         # data-web-0..2 remain — must be deleted explicitly
kubectl delete pvc -l app=web 2>/dev/null || kubectl delete pvc data-web-0 data-web-1 data-web-2
```

### 7. Clean up

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace sts-lab
```

---

## Verification Checklist

- [ ] Deployed a StatefulSet with a `volumeClaimTemplates` block behind a headless Service
- [ ] Saw one auto-named PVC per pod (`data-web-0..2`)
- [ ] Wrote distinct data to each pod's volume and confirmed isolation
- [ ] Deleted a pod and saw the same identity + volume + data return
- [ ] Scaled down and confirmed the orphaned PVCs are retained
- [ ] Know deleting the StatefulSet leaves PVCs behind (delete them explicitly)

---

## Exam Tips

- `volumeClaimTemplates` creates a **separate** PVC per pod, named `<template>-<sts>-<ordinal>` — not one shared PVC. That's the whole point of a StatefulSet for stateful apps.
- StatefulSet PVCs are **not** garbage-collected on scale-down or delete — data safety by design. If a task says "reclaim the storage," you delete the PVCs yourself.
- A StatefulSet requires a **headless Service** (`clusterIP: None`) named by `serviceName` for stable per-pod DNS (`web-0.web.sts-lab.svc.cluster.local`) — ties to [04-services/practice/02](../../04-services-networking/practice/02-dns-service-discovery.md).
- Deleting a StatefulSet pod re-attaches the replacement to the same PVC — use this to demonstrate "stable storage" if asked.
