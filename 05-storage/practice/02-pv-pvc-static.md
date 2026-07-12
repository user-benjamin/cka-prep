# Practice: Static Provisioning — PV and PVC

**Objective**: Manually create a PersistentVolume, claim it with a PVC, mount it in a Pod, and understand the binding rules (class, access mode, capacity) that decide whether a claim binds.

**Time**: ~20 minutes

**Prerequisites**: A running kind cluster.

---

## Setup

```bash
kubectl create namespace pv-lab
kubectl config set-context --current --namespace=pv-lab
```

---

## Tasks

### 1. Create a PV (static, admin-provisioned)

```yaml
# pv.yaml
apiVersion: v1
kind: PersistentVolume
metadata:
  name: pv-manual
spec:
  capacity:
    storage: 1Gi
  accessModes: ["ReadWriteOnce"]
  persistentVolumeReclaimPolicy: Retain
  storageClassName: manual
  hostPath:
    path: /mnt/pv-manual
    type: DirectoryOrCreate
```

```bash
kubectl apply -f pv.yaml
kubectl get pv pv-manual           # STATUS: Available (no claim yet)
```

> `storageClassName: manual` with no such StorageClass object is fine for static PVs — it's just a label PVCs match on. Using a made-up class name also stops the *dynamic* provisioner from interfering.

### 2. Create a PVC that matches

```yaml
# pvc.yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: pvc-manual
  namespace: pv-lab
spec:
  accessModes: ["ReadWriteOnce"]
  resources:
    requests:
      storage: 500Mi        # <= PV capacity, so it fits
  storageClassName: manual
```

```bash
kubectl apply -f pvc.yaml
kubectl get pvc pvc-manual         # STATUS: Bound
kubectl get pv pv-manual           # STATUS: Bound, CLAIM pv-lab/pvc-manual
```

The PVC bound because **class matches** (`manual`), **access mode is satisfied** (RWO), and **capacity is enough** (1Gi ≥ 500Mi). Note it requested 500Mi but gets the whole 1Gi PV — binding is 1:1, not sliced.

### 3. Mount it in a Pod

```yaml
# pod.yaml
apiVersion: v1
kind: Pod
metadata:
  name: app
spec:
  volumes:
  - name: data
    persistentVolumeClaim:
      claimName: pvc-manual
  containers:
  - name: app
    image: busybox
    command: ["sh", "-c", "echo hello > /data/file.txt; sleep 3600"]
    volumeMounts:
    - { name: data, mountPath: /data }
```

```bash
kubectl apply -f pod.yaml
kubectl exec app -- cat /data/file.txt        # hello
```

### 4. Demonstrate a binding failure — capacity too small

```bash
kubectl delete pvc pvc-manual pod/app         # free the PV first
# recreate the PV (Retain leaves it Released; simplest is delete+recreate for this demo)
kubectl delete pv pv-manual; kubectl apply -f pv.yaml
```

```yaml
# too-big.yaml — request MORE than the PV offers
spec:
  accessModes: ["ReadWriteOnce"]
  resources:
    requests:
      storage: 5Gi
  storageClassName: manual
```

```bash
kubectl apply -f too-big.yaml
kubectl get pvc                     # STATUS: Pending
kubectl describe pvc <name> | grep -A5 Events
# no PV available that satisfies the request (5Gi > 1Gi)
```

### 5. Demonstrate a binding failure — class mismatch

```bash
# A PVC asking for storageClassName: gold finds no matching PV
kubectl get pvc                     # stays Pending
```

The lesson: **class, accessModes, and capacity must all be satisfiable** by some `Available` PV, or the PVC stays `Pending`.

### 6. (Study) Access modes and RWX

local-path/hostPath here support **ReadWriteOnce** only. `ReadWriteMany` requires a shared backend (NFS, CephFS, cloud file storage). On the exam, match the PVC's `accessModes` to what the PV/SC actually supports — asking for RWX against an RWO-only backend leaves the PVC `Pending`.

### 7. Clean up

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace pv-lab
kubectl delete pv pv-manual
```

---

## Verification Checklist

- [ ] Created an `Available` PV and a PVC that bound to it
- [ ] Confirmed binding is 1:1 (a 500Mi request consumes the whole 1Gi PV)
- [ ] Mounted the PVC in a Pod and wrote/read a file
- [ ] Saw a PVC stay `Pending` when the request exceeds PV capacity
- [ ] Understand class + accessModes + capacity must all match to bind
- [ ] Know RWX needs a shared backend (not available with local-path/hostPath)

---

## Exam Tips

- A `Pending` PVC = no `Available` PV satisfies **all** of: `storageClassName`, `accessModes`, and `capacity ≥ request`. `kubectl describe pvc` says which.
- Binding is **exclusive and whole-PV** — a PVC never gets a slice; leftover capacity is wasted. Size PVs sensibly.
- Set a non-default `storageClassName` (e.g. `manual`) on static PV/PVC pairs so the dynamic provisioner doesn't jump in and provision a different PV.
- `storageClassName: ""` (explicit empty string) disables dynamic provisioning and forces a match against a pre-created PV — useful when you must bind to a specific static PV.
