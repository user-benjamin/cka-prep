# Practice: Manual Scheduling (When the Scheduler Is Down)

**Objective**: Understand exactly what `kube-scheduler` does by breaking it, watching pods stay `Pending`, and manually placing a pod on a node yourself.

**Time**: ~10 minutes

**Prerequisites**: A running kind cluster.

---

## Tasks

### 1. Confirm scheduling works normally

```bash
kubectl run test-pod-1 --image=nginx
kubectl get pod test-pod-1 -o wide
# should show a Node assigned and status Running shortly after
kubectl delete pod test-pod-1
```

### 2. Break the scheduler

```bash
docker exec -it cka-practice-control-plane bash
mv /etc/kubernetes/manifests/kube-scheduler.yaml /tmp/kube-scheduler.yaml.bak
exit
```

Moving the manifest out of the watched directory causes the kubelet to stop and remove the static pod entirely.

### 3. Confirm the scheduler is gone

```bash
kubectl get pods -n kube-system | grep scheduler
# no results
```

### 4. Create a pod and watch it hang

```bash
kubectl run test-pod-2 --image=nginx
kubectl get pod test-pod-2 -o wide
# STATUS: Pending, NODE: <none>
```

### 5. Confirm why, via events

```bash
kubectl describe pod test-pod-2 | tail -15
# No scheduling events at all — contrast this with a normal Pending pod
# caused by resource pressure or taints, which *does* get a
# "FailedScheduling" event from the scheduler. Here there's no
# scheduler running to emit any event.
```

### 6. Manually schedule the pod yourself

`spec.nodeName` is what the scheduler ultimately sets — you can set it directly, bypassing the scheduler entirely. Note this field is immutable once set, so you can't patch a `Pending` pod's `nodeName` in place — delete and recreate it with the field included from the start:

```bash
kubectl get pod test-pod-2 -o yaml > /tmp/test-pod-2.yaml
kubectl delete pod test-pod-2
```

Edit `/tmp/test-pod-2.yaml`, adding under `spec:`:

```yaml
spec:
  nodeName: cka-practice-worker
```

(strip `status:` and any `resourceVersion`/`uid` metadata before reapplying)

```bash
kubectl apply -f /tmp/test-pod-2.yaml
kubectl get pod test-pod-2 -o wide
# Running, NODE: cka-practice-worker — placed without the scheduler's involvement
```

### 7. Clean up and restore the scheduler

```bash
kubectl delete pod test-pod-2

docker exec -it cka-practice-control-plane bash
mv /tmp/kube-scheduler.yaml.bak /etc/kubernetes/manifests/kube-scheduler.yaml
exit
```

### 8. Confirm recovery

```bash
kubectl get pods -n kube-system | grep scheduler
# Running

kubectl run test-pod-3 --image=nginx
kubectl get pod test-pod-3 -o wide
# scheduled normally again
kubectl delete pod test-pod-3
```

---

## Verification Checklist

- [ ] Removed the scheduler's static pod and confirmed it disappears from `kube-system`
- [ ] Created a pod and observed it stay `Pending` with no scheduling events
- [ ] Manually set `spec.nodeName` to place the pod without the scheduler
- [ ] Understand `nodeName` is immutable post-creation (delete/recreate, not patch)
- [ ] Restored the scheduler and confirmed normal scheduling resumed

---

## Exam Tips

- `spec.nodeName` vs `spec.nodeSelector`/affinity: `nodeName` is a direct, unconditional placement — it skips the scheduler's filtering and scoring entirely (no taint/toleration checks, no resource-fit checks). Only use it as a diagnostic/workaround, never as a real scheduling strategy.
- A `Pending` pod with **no events at all** is a strong signal the scheduler itself is down, not that the pod failed to match a node. A `Pending` pod with a `FailedScheduling` event means the scheduler is running but couldn't find a fit — a very different investigation path.
- This same "static pod missing → move manifest back" pattern applies to `kube-controller-manager` too: pull its manifest, watch `Deployments` stop reconciling replica counts, then restore it.
