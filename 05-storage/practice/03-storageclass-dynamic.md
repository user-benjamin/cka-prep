# Practice: Dynamic Provisioning with StorageClasses

**Objective**: Let a StorageClass auto-create a PV from a PVC, understand the `WaitForFirstConsumer` binding mode (why a PVC sits `Pending` until a Pod uses it), and manage the default StorageClass.

**Time**: ~20 minutes

**Prerequisites**: A running kind cluster.

> kind's default SC `standard` uses provisioner `rancher.io/local-path` with `volumeBindingMode: WaitForFirstConsumer`. That binding mode is the key behavior this exercise makes concrete.

---

## Setup

```bash
kubectl create namespace sc-lab
kubectl config set-context --current --namespace=sc-lab
```

---

## Tasks

### 1. Inspect the default StorageClass

```bash
kubectl get sc
# standard (default)  rancher.io/local-path  Delete  WaitForFirstConsumer  ...
kubectl describe sc standard
```

Note four things: it's the **(default)**, provisioner **local-path**, reclaim **Delete**, binding **WaitForFirstConsumer**.

### 2. Create a PVC with no PV pre-created

```yaml
# pvc-dyn.yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: pvc-dyn
  namespace: sc-lab
spec:
  accessModes: ["ReadWriteOnce"]
  resources:
    requests:
      storage: 1Gi
  storageClassName: standard        # or omit entirely to use the default
```

```bash
kubectl apply -f pvc-dyn.yaml
kubectl get pvc pvc-dyn
# STATUS: Pending   (no PV yet!)
kubectl get pv                       # nothing new
kubectl describe pvc pvc-dyn | grep -A5 Events
# "waiting for first consumer to be created before binding"
```

**This `Pending` is expected** — `WaitForFirstConsumer` delays provisioning until a Pod that mounts the PVC is scheduled, so the volume can be placed on the right node.

### 3. Create a Pod that consumes it — provisioning triggers

```yaml
# pod-dyn.yaml
apiVersion: v1
kind: Pod
metadata:
  name: app
spec:
  volumes:
  - name: data
    persistentVolumeClaim:
      claimName: pvc-dyn
  containers:
  - name: app
    image: busybox
    command: ["sh", "-c", "echo dynamic > /data/f.txt; sleep 3600"]
    volumeMounts:
    - { name: data, mountPath: /data }
```

```bash
kubectl apply -f pod-dyn.yaml
kubectl get pvc pvc-dyn -w
# Pending -> Bound once the pod schedules
kubectl get pv                       # a PV now EXISTS, auto-created by the provisioner
kubectl exec app -- cat /data/f.txt  # dynamic
```

The provisioner created the PV on demand and bound it — no manual PV.

### 4. See where local-path put the data

```bash
kubectl get pv -o jsonpath='{.items[0].spec.local.path}{"\n"}' 2>/dev/null || \
kubectl get pv -o wide
# local-path stores it under /var/lib/... on the node that runs the pod
kubectl get pv -o jsonpath='{.items[0].spec.nodeAffinity}' | head -c 300; echo
# nodeAffinity pins the PV to that specific node — a property of local storage
```

### 5. Manage the default StorageClass

Create a second SC and see what "default" means:

```yaml
# sc-fast.yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: fast
provisioner: rancher.io/local-path
reclaimPolicy: Delete
volumeBindingMode: WaitForFirstConsumer
```

```bash
kubectl apply -f sc-fast.yaml
kubectl get sc

# Make 'fast' the default and unset 'standard'
kubectl patch sc standard -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"false"}}}'
kubectl patch sc fast -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'
kubectl get sc                       # (default) moved to fast
```

A PVC with **no** `storageClassName` uses whichever SC is marked default. Revert:

```bash
kubectl patch sc fast -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"false"}}}'
kubectl patch sc standard -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'
kubectl delete sc fast
```

### 6. Clean up

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace sc-lab      # deleting the PVC (Delete policy) removes the PV too
kubectl get pv                        # the dynamic PV is gone
```

---

## Verification Checklist

- [ ] Identified the default SC's provisioner, reclaim policy, and binding mode
- [ ] Created a PVC and saw it stay `Pending` under `WaitForFirstConsumer`
- [ ] Scheduled a consuming Pod and watched the PV auto-provision and bind
- [ ] Observed the dynamic PV's node affinity (local storage pins to a node)
- [ ] Changed which StorageClass is the cluster default via annotations
- [ ] Confirmed `Delete` reclaim removed the PV when the PVC was deleted

---

## Exam Tips

- A `Pending` PVC whose events say **"waiting for first consumer"** is **not** broken — it's `WaitForFirstConsumer`. Create/schedule a Pod that mounts it and it binds. Don't chase a nonexistent problem.
- A PVC with no `storageClassName` uses the **default** SC. If none is marked default, that PVC stays `Pending` forever — check `kubectl get sc` for the `(default)` marker.
- The default-class annotation is `storageclass.kubernetes.io/is-default-class: "true"`. Only one SC should be default at a time.
- Dynamic PVs from local/hostPath provisioners carry **node affinity** — the pod using them can only run on the node holding the data (relevant to scheduling, ties to [03-workloads/practice/02](../../03-workloads-scheduling/practice/02-node-scheduling.md)).
