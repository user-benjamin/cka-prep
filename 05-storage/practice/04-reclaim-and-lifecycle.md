# Practice: Reclaim Policies and Volume Lifecycle

**Objective**: See what happens to a PV when its PVC is deleted under `Delete` vs `Retain`, and practice releasing and reusing a `Retain` PV — plus PVC expansion mechanics.

**Time**: ~20 minutes

**Prerequisites**: A running kind cluster.

---

## Setup

```bash
kubectl create namespace life-lab
kubectl config set-context --current --namespace=life-lab
```

---

## Part 1: Delete policy (dynamic default)

### 1. Create a dynamic PVC + consumer

```bash
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: PersistentVolumeClaim
metadata: { name: pvc-del, namespace: life-lab }
spec:
  accessModes: ["ReadWriteOnce"]
  resources: { requests: { storage: 1Gi } }
  storageClassName: standard
EOF

kubectl run app --image=busybox --restart=Never \
  --overrides='{"spec":{"volumes":[{"name":"d","persistentVolumeClaim":{"claimName":"pvc-del"}}],"containers":[{"name":"app","image":"busybox","command":["sh","-c","sleep 3600"],"volumeMounts":[{"name":"d","mountPath":"/data"}]}]}}'

kubectl get pvc pvc-del             # Bound
PVNAME=$(kubectl get pvc pvc-del -o jsonpath='{.spec.volumeName}'); echo $PVNAME
```

### 2. Delete the PVC and watch the PV vanish

```bash
kubectl delete pod app
kubectl delete pvc pvc-del
kubectl get pv $PVNAME              # gone — Delete policy removed PV + backing storage
```

With `persistentVolumeReclaimPolicy: Delete` (the default for the `standard` SC), deleting the claim destroys the volume **and its data**.

## Part 2: Retain policy (data safety)

### 3. Create a static PV with Retain + PVC

```bash
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: PersistentVolume
metadata: { name: pv-retain }
spec:
  capacity: { storage: 1Gi }
  accessModes: ["ReadWriteOnce"]
  persistentVolumeReclaimPolicy: Retain
  storageClassName: manual
  hostPath: { path: /mnt/pv-retain, type: DirectoryOrCreate }
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata: { name: pvc-retain, namespace: life-lab }
spec:
  accessModes: ["ReadWriteOnce"]
  resources: { requests: { storage: 1Gi } }
  storageClassName: manual
EOF

kubectl get pv pv-retain           # Bound
```

### 4. Delete the PVC — PV is Released, not deleted

```bash
kubectl delete pvc pvc-retain
kubectl get pv pv-retain
# STATUS: Released   (data preserved, but NOT automatically reusable)
```

A `Released` PV still holds a reference (`claimRef`) to the deleted PVC, so a **new** PVC won't bind to it — even a matching one.

### 5. Release it for reuse (clear the claimRef)

```bash
kubectl get pv pv-retain -o jsonpath='{.spec.claimRef}'; echo   # still set
kubectl patch pv pv-retain --type=json -p='[{"op":"remove","path":"/spec/claimRef"}]'
kubectl get pv pv-retain           # STATUS: Available again
```

### 6. Bind a fresh PVC to the reclaimed PV

```bash
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: PersistentVolumeClaim
metadata: { name: pvc-reuse, namespace: life-lab }
spec:
  accessModes: ["ReadWriteOnce"]
  resources: { requests: { storage: 1Gi } }
  storageClassName: manual
EOF

kubectl get pvc pvc-reuse          # Bound to pv-retain
```

## Part 3: Change a policy in place

```bash
# Flip an existing PV from Retain to Delete (or vice versa) with patch:
kubectl patch pv pv-retain -p '{"spec":{"persistentVolumeReclaimPolicy":"Delete"}}'
kubectl get pv pv-retain -o jsonpath='{.spec.persistentVolumeReclaimPolicy}'; echo
```

## Part 4: Clean up

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace life-lab
kubectl delete pv pv-retain --ignore-not-found
```

---

## Verification Checklist

- [ ] Saw a `Delete`-policy dynamic PV disappear when its PVC was deleted
- [ ] Saw a `Retain`-policy PV go to `Released` (data kept) instead of deleted
- [ ] Cleared a `Released` PV's `claimRef` to make it `Available` again
- [ ] Bound a new PVC to the reclaimed PV
- [ ] Changed a PV's reclaim policy in place with `kubectl patch`

---

## Exam Tips

- **Delete** (default for dynamic SCs) destroys the volume and data with the PVC. **Retain** keeps the PV as `Released` for manual handling. Recycle is deprecated — never use it.
- A `Released` PV will **not** auto-rebind — you must remove its `spec.claimRef` (`kubectl patch pv ... --type=json ... remove /spec/claimRef`) to return it to `Available`.
- If a task says "ensure data survives PVC deletion," set/verify `persistentVolumeReclaimPolicy: Retain` on the PV.
- You can flip a PV's reclaim policy after creation with `kubectl patch` — a quick fix if a PV was created with the wrong policy.
