# Example Exam Questions: Storage

These questions are written in CKA exam style — imperative, task-based, with a specific context and expected deliverable.

---

## Question 1 — Static PV + PVC + Pod

**Context**: Cluster `k8s-prod`, namespace `data`. You must provide 1Gi of ReadWriteOnce storage to a pod.

**Task**: Create a PV `pv-logs` (1Gi, RWO, hostPath `/mnt/logs`, class `manual`), a PVC `pvc-logs` (500Mi, class `manual`), and a pod `writer` (image `busybox`) mounting it at `/logs`.

<details>
<summary>Hints</summary>

- Class, accessModes, and capacity must all be compatible to bind
- Pod references the PVC via `persistentVolumeClaim.claimName`
</details>

<details>
<summary>Solution</summary>

```yaml
apiVersion: v1
kind: PersistentVolume
metadata: { name: pv-logs }
spec:
  capacity: { storage: 1Gi }
  accessModes: ["ReadWriteOnce"]
  storageClassName: manual
  hostPath: { path: /mnt/logs, type: DirectoryOrCreate }
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata: { name: pvc-logs, namespace: data }
spec:
  accessModes: ["ReadWriteOnce"]
  resources: { requests: { storage: 500Mi } }
  storageClassName: manual
---
apiVersion: v1
kind: Pod
metadata: { name: writer, namespace: data }
spec:
  volumes:
  - name: v
    persistentVolumeClaim: { claimName: pvc-logs }
  containers:
  - name: c
    image: busybox
    command: ["sh","-c","sleep 3600"]
    volumeMounts:
    - { name: v, mountPath: /logs }
```

```bash
kubectl get pvc pvc-logs -n data      # Bound
```
</details>

---

## Question 2 — Diagnose a Pending PVC

**Context**: Cluster `k8s-prod`. A PVC `cache` is `Pending`. The cluster's default StorageClass uses `volumeBindingMode: WaitForFirstConsumer`.

**Task**: Explain why it's Pending and make it bind.

<details>
<summary>Hints</summary>

- Check the PVC events
- WaitForFirstConsumer delays binding until a consumer exists
</details>

<details>
<summary>Solution</summary>

```bash
kubectl describe pvc cache | grep -A5 Events
# "waiting for first consumer to be created before binding"
```

Nothing is wrong — `WaitForFirstConsumer` provisions only when a Pod uses the PVC. Create a Pod that mounts `cache`:

```bash
kubectl run app --image=nginx \
  --overrides='{"spec":{"volumes":[{"name":"d","persistentVolumeClaim":{"claimName":"cache"}}],"containers":[{"name":"app","image":"nginx","volumeMounts":[{"name":"d","mountPath":"/data"}]}]}}'

kubectl get pvc cache     # now Bound
```
</details>

---

## Question 3 — Preserve Data on PVC Deletion

**Context**: Cluster `k8s-prod`. A PV `pv-critical` is bound to a PVC. Company policy: deleting the claim must NOT destroy the data.

**Task**: Ensure the PV retains its data when the PVC is removed.

<details>
<summary>Hints</summary>

- Reclaim policy controls this
- It can be patched on an existing PV
</details>

<details>
<summary>Solution</summary>

```bash
kubectl patch pv pv-critical \
  -p '{"spec":{"persistentVolumeReclaimPolicy":"Retain"}}'

kubectl get pv pv-critical -o jsonpath='{.spec.persistentVolumeReclaimPolicy}'; echo
# Retain
```

Now deleting the PVC leaves the PV as `Released` with data intact (rather than `Delete`, which would destroy it).
</details>

---

## Question 4 — Reuse a Released PV

**Context**: Cluster `k8s-prod`. PV `pv-archive` (policy `Retain`) is `Released` after its PVC was deleted. A new PVC that matches its size/class stays `Pending`.

**Task**: Make `pv-archive` bindable again and bind the new PVC to it.

<details>
<summary>Hints</summary>

- A Released PV keeps a stale `claimRef`
- Remove it to return the PV to Available
</details>

<details>
<summary>Solution</summary>

```bash
kubectl patch pv pv-archive --type=json \
  -p='[{"op":"remove","path":"/spec/claimRef"}]'

kubectl get pv pv-archive     # Available
# The pending PVC (matching class/accessModes/capacity) now binds automatically
kubectl get pvc               # Bound
```
</details>

---

## Question 5 — Change the Default StorageClass

**Context**: Cluster `k8s-prod` has two StorageClasses, `standard` (currently default) and `fast`. New PVCs without a class should use `fast`.

**Task**: Make `fast` the default and remove default status from `standard`.

<details>
<summary>Hints</summary>

- The default is an annotation
- Only one SC should be default
</details>

<details>
<summary>Solution</summary>

```bash
kubectl patch sc standard \
  -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"false"}}}'

kubectl patch sc fast \
  -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'

kubectl get sc     # (default) now on fast
```
</details>

---

## Question 6 — Per-Pod Storage for a StatefulSet

**Context**: Cluster `k8s-prod`, namespace `db`. A StatefulSet `pg` (3 replicas, image `nginx` for the drill) needs each pod to have its own 2Gi RWO volume mounted at `/data`.

**Task**: Add the storage via `volumeClaimTemplates`.

<details>
<summary>Hints</summary>

- `volumeClaimTemplates` makes one PVC per pod
- Needs a headless Service
</details>

<details>
<summary>Solution</summary>

```yaml
spec:
  serviceName: pg
  replicas: 3
  # ... selector/template ...
  template:
    spec:
      containers:
      - name: pg
        image: nginx
        volumeMounts:
        - { name: data, mountPath: /data }
  volumeClaimTemplates:
  - metadata: { name: data }
    spec:
      accessModes: ["ReadWriteOnce"]
      resources: { requests: { storage: 2Gi } }
```

```bash
kubectl get pvc -n db     # data-pg-0, data-pg-1, data-pg-2
```
</details>

---

## Question 7 — Expand a PVC

**Context**: Cluster `k8s-prod`. PVC `uploads` is 1Gi and nearly full. Its StorageClass has `allowVolumeExpansion: true`.

**Task**: Grow it to 5Gi.

<details>
<summary>Hints</summary>

- Edit the PVC's requested storage upward
- Expansion only works if the SC allows it; shrinking is never allowed
</details>

<details>
<summary>Solution</summary>

```bash
kubectl patch pvc uploads \
  -p '{"spec":{"resources":{"requests":{"storage":"5Gi"}}}}'

kubectl get pvc uploads    # CAPACITY grows to 5Gi (may show FileSystemResizePending briefly)
```

If the SC had `allowVolumeExpansion: false`, the patch would be rejected — you'd need an expandable class.
</details>

---

## Scoring Reference

| Question | Topic | Approximate Difficulty |
|----------|-------|------------------------|
| 1 | Static PV/PVC/Pod | Easy |
| 2 | Pending PVC (WaitForFirstConsumer) | Medium |
| 3 | Reclaim policy → Retain | Easy |
| 4 | Reuse a Released PV | Hard |
| 5 | Change default StorageClass | Easy |
| 6 | StatefulSet volumeClaimTemplates | Medium |
| 7 | PVC expansion | Medium |
