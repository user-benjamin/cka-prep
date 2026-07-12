# Practice: Ephemeral Volumes — emptyDir and hostPath

**Objective**: Use `emptyDir` to share data between containers in a pod and see it disappear with the pod; use `hostPath` to reach the node's filesystem and understand why it's fragile for apps.

**Time**: ~15 minutes

**Prerequisites**: A running kind cluster.

---

## Setup

```bash
kubectl create namespace vol-lab
kubectl config set-context --current --namespace=vol-lab
```

---

## Tasks

### 1. emptyDir shared between two containers

```yaml
# emptydir.yaml
apiVersion: v1
kind: Pod
metadata:
  name: shared
spec:
  volumes:
  - name: scratch
    emptyDir: {}
  containers:
  - name: writer
    image: busybox
    command: ["sh", "-c", "while true; do date >> /data/out.txt; sleep 2; done"]
    volumeMounts:
    - { name: scratch, mountPath: /data }
  - name: reader
    image: busybox
    command: ["sh", "-c", "sleep 3600"]
    volumeMounts:
    - { name: scratch, mountPath: /data }
```

```bash
kubectl apply -f emptydir.yaml
sleep 6
kubectl exec shared -c reader -- cat /data/out.txt      # sees writer's data
```

Both containers mount the **same** emptyDir — that's the sidecar data-sharing pattern.

### 2. Prove emptyDir is ephemeral

```bash
kubectl delete pod shared
kubectl apply -f emptydir.yaml
sleep 3
kubectl exec shared -c reader -- cat /data/out.txt      # only NEW entries — old data gone
```

emptyDir is created empty when the pod starts and **deleted when the pod is removed**. It survives container restarts within the same pod, but not pod deletion.

### 3. Memory-backed emptyDir (tmpfs)

```yaml
  volumes:
  - name: scratch
    emptyDir:
      medium: Memory        # tmpfs — fast, counts against the container's memory
      sizeLimit: 64Mi
```

Useful for caches you never want written to disk.

### 4. hostPath — reach the node's filesystem

```yaml
# hostpath.yaml
apiVersion: v1
kind: Pod
metadata:
  name: host-reader
spec:
  nodeName: cka-practice-worker      # pin it so we know which node's disk we're on
  volumes:
  - name: host
    hostPath:
      path: /var/log
      type: Directory
  containers:
  - name: app
    image: busybox
    command: ["sh", "-c", "ls /host; sleep 3600"]
    volumeMounts:
    - { name: host, mountPath: /host, readOnly: true }
```

```bash
kubectl apply -f hostpath.yaml
kubectl exec host-reader -- ls /host        # the worker node's /var/log
```

### 5. Understand why hostPath is fragile for apps

The data lives on **one specific node**. If the pod reschedules to another node (drain, failure), it sees a *different* `/var/log` — or nothing. That's why apps use PVCs (next exercises), not hostPath. hostPath is for node-level agents (log collectors, monitoring) that intentionally want the local node's files.

### 6. Clean up

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace vol-lab
```

---

## Verification Checklist

- [ ] Shared an `emptyDir` between two containers in one pod
- [ ] Confirmed emptyDir data is lost when the pod is deleted (but not on container restart)
- [ ] Know how to make a memory-backed (`medium: Memory`) emptyDir
- [ ] Mounted a node directory with `hostPath`
- [ ] Can explain why hostPath breaks when a pod reschedules to another node

---

## Exam Tips

- **emptyDir** = pod-scoped scratch, gone when the pod is deleted; ideal for sharing files between a pod's containers.
- **hostPath** ties a pod to one node's disk — fine for node agents (DaemonSets), wrong for portable app data. If a question involves app data surviving reschedule, you need a **PVC**, not hostPath.
- emptyDir survives container crashes/restarts within the same pod — only pod deletion clears it.
- `hostPath.type` matters: `Directory` requires it to already exist; `DirectoryOrCreate` makes it if missing (same pattern you saw in the etcd restore manifest, [01-cluster-architecture/practice/04](../../01-cluster-architecture/practice/04-etcd-backup-restore.md)).
