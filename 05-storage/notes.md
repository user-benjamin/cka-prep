# Storage

## Learning Objectives

- Distinguish ephemeral volumes (emptyDir, hostPath) from persistent storage
- Provision storage statically (PV + PVC) and dynamically (StorageClass)
- Understand access modes, reclaim policies, and volume binding modes
- Give StatefulSet pods per-pod persistent storage with `volumeClaimTemplates`

> **kind caveats (read first)** — the default provisioner shapes what you can practice:
> - kind's default StorageClass `standard` uses **`rancher.io/local-path`** with **`WaitForFirstConsumer`** binding — a dynamically-provisioned PVC stays `Pending` until a Pod actually uses it. That's expected, not a bug ([practice/03](./practice/03-storageclass-dynamic.md)).
> - local-path is **ReadWriteOnce only** — you can't demo `ReadWriteMany` without an NFS-style backend (noted in [practice/02](./practice/02-pv-pvc-static.md)).
> - The default SC has **`allowVolumeExpansion: false`** — resizing needs a custom expandable SC.

## The Storage Stack

```
Pod  --mounts-->  PVC (namespaced request)  --binds-->  PV (cluster resource)  --backed by-->  real storage
                          \                                     /
                           \-- StorageClass (dynamic: creates the PV on demand) --/
```

- **Volume**: storage attached to a Pod. Ephemeral ones (emptyDir) die with the Pod; PVC-backed ones outlive it.
- **PersistentVolume (PV)**: a cluster-scoped piece of storage. Created by an admin (static) or auto-created by a provisioner (dynamic).
- **PersistentVolumeClaim (PVC)**: a namespaced *request* for storage (size + access mode + optional class). Binds 1:1 to a PV.
- **StorageClass (SC)**: a template for **dynamic** provisioning — names a provisioner and parameters. A PVC referencing an SC gets a PV created automatically.

## Ephemeral Volumes

| Type | Lifetime | Use |
|------|----------|-----|
| `emptyDir` | pod lifetime (deleted when pod dies) | scratch space; sharing files between containers in a pod |
| `hostPath` | node's disk (survives pod, tied to that node) | node-level access; **avoid for apps** — breaks if the pod reschedules elsewhere |
| `configMap` / `secret` | from the object | inject config/creds as files (see [03-workloads/practice/05](../03-workloads-scheduling/practice/05-configmaps-secrets.md)) |
| `downwardAPI` | from pod metadata | expose labels/annotations/resource fields as files |

`emptyDir` can be memory-backed with `medium: Memory` (a tmpfs). Hands-on: [practice/01](./practice/01-volumes-emptydir-hostpath.md).

## Persistent Volumes & Claims

### Static provisioning (admin pre-creates the PV)

```yaml
apiVersion: v1
kind: PersistentVolume
metadata:
  name: pv-data
spec:
  capacity:
    storage: 1Gi
  accessModes: ["ReadWriteOnce"]
  persistentVolumeReclaimPolicy: Retain
  storageClassName: manual          # must match the PVC's class (or "" )
  hostPath:                          # demo backend; real clusters use NFS/cloud/CSI
    path: /mnt/data
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: pvc-data
spec:
  accessModes: ["ReadWriteOnce"]
  resources:
    requests:
      storage: 500Mi
  storageClassName: manual
```

**Binding rules**: a PVC binds to a PV whose `storageClassName` matches, whose `accessModes` include the requested one, and whose `capacity` ≥ the request. The bind is 1:1 and exclusive — a bound PV can't be claimed by another PVC even if there's spare capacity. Hands-on: [practice/02](./practice/02-pv-pvc-static.md).

### Dynamic provisioning (SC creates the PV)

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: pvc-dyn
spec:
  accessModes: ["ReadWriteOnce"]
  resources:
    requests:
      storage: 1Gi
  storageClassName: standard        # kind's default; omit to use the default SC
```

No PV needed — the provisioner creates one when the PVC is used. Hands-on: [practice/03](./practice/03-storageclass-dynamic.md).

## Access Modes

| Mode | Short | Meaning |
|------|-------|---------|
| ReadWriteOnce | RWO | mounted read-write by a **single node** (many pods on that node OK) |
| ReadOnlyMany | ROX | read-only by **many nodes** |
| ReadWriteMany | RWX | read-write by **many nodes** (needs NFS/CephFS-style backend) |
| ReadWriteOncePod | RWOP | read-write by a **single pod** (strictest) |

> RWO is per-**node**, not per-pod — a common misconception. Only RWOP restricts to one pod. local-path (kind default) supports **RWO only**.

## Reclaim Policies (what happens to the PV when its PVC is deleted)

| Policy | Effect |
|--------|--------|
| **Retain** | PV kept, data preserved, PV goes to `Released` — admin must manually clean up / reuse |
| **Delete** | PV **and** the underlying storage are deleted (default for most dynamic SCs, incl. kind's `standard`) |
| Recycle | deprecated — don't use |

A `Released` PV won't auto-rebind to a new PVC until you clear its `spec.claimRef`. Hands-on: [practice/04](./practice/04-reclaim-and-lifecycle.md).

## Volume Binding Modes (on the StorageClass)

| Mode | Behavior |
|------|----------|
| `Immediate` | PV is provisioned as soon as the PVC is created |
| `WaitForFirstConsumer` | provisioning waits until a **Pod** using the PVC is scheduled — so the volume lands on the right node/zone |

kind's `standard` SC uses `WaitForFirstConsumer`: **a new PVC sits `Pending` with no PV until a Pod mounts it.** Expected behavior — not a failure.

## StatefulSet Storage: volumeClaimTemplates

StatefulSets give each pod its **own** PVC from a template — `web-0` gets `data-web-0`, `web-1` gets `data-web-1`, etc. These PVCs are **not** deleted when the StatefulSet scales down or is deleted (data safety). Hands-on: [practice/05](./practice/05-statefulset-volumeclaimtemplates.md).

```yaml
  volumeClaimTemplates:
  - metadata:
      name: data
    spec:
      accessModes: ["ReadWriteOnce"]
      resources:
        requests:
          storage: 1Gi
```

## Volume Expansion

If the SC has `allowVolumeExpansion: true`, edit the PVC's `spec.resources.requests.storage` upward and the volume grows (shrinking is never allowed). kind's default SC has expansion **disabled**, so this needs a custom SC to practice.

## Debugging Flow

1. `kubectl get pvc` — `Pending`? → `kubectl describe pvc <name>` events.
2. `Pending` + `WaitForFirstConsumer` → normal; schedule a Pod that uses it.
3. `Pending` otherwise → no matching PV (static): check class, accessModes, capacity. Or no provisioner (dynamic): check the SC exists / is default.
4. Pod stuck `ContainerCreating` with `FailedMount` → the PVC isn't bound, or the node can't attach the volume.
5. `kubectl get pv` — is a PV `Released`/`Available`/`Bound` as expected?

## Commands

```bash
kubectl get pv,pvc,storageclass
kubectl describe pvc <name>            # events explain Pending/binding
kubectl get sc                          # which is (default)

# Make an SC the default (and unset another)
kubectl patch sc standard -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'
kubectl patch sc old -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"false"}}}'

# Expand a PVC (SC must allow it)
kubectl patch pvc <name> -p '{"spec":{"resources":{"requests":{"storage":"2Gi"}}}}'

# Clear a Released PV's claimRef so it can rebind (Retain workflow)
kubectl patch pv <name> --type=json -p='[{"op":"remove","path":"/spec/claimRef"}]'
```

## Notes

*Add your notes here as you study this domain*
