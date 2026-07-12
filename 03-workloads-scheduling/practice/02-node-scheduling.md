# Practice: Node Scheduling — nodeSelector, Affinity, nodeName

**Objective**: Control which node a pod lands on using labels + nodeSelector, node affinity (hard and soft rules), and direct `nodeName` placement.

**Time**: ~20 minutes

**Prerequisites**: A running kind cluster (nodes: `cka-practice-control-plane`, `cka-practice-worker`, `cka-practice-worker2`).

---

## Setup

```bash
kubectl create namespace sched-lab
kubectl config set-context --current --namespace=sched-lab
```

---

## Tasks

### 1. Label a node

```bash
kubectl label node cka-practice-worker disktype=ssd
kubectl get nodes -L disktype        # extra column shows the label
```

### 2. Schedule with nodeSelector

```yaml
# ssd-pod.yaml
apiVersion: v1
kind: Pod
metadata:
  name: ssd-pod
spec:
  nodeSelector:
    disktype: ssd
  containers:
  - name: nginx
    image: nginx
```

```bash
kubectl apply -f ssd-pod.yaml
kubectl get pod ssd-pod -o wide      # NODE == cka-practice-worker
```

### 3. Prove the negative — unschedulable selector stays Pending

```bash
kubectl run no-node --image=nginx --overrides='{"spec":{"nodeSelector":{"disktype":"nvme"}}}'
kubectl get pod no-node              # Pending (no node has disktype=nvme)
kubectl describe pod no-node | grep -A5 Events
# FailedScheduling ... didn't match Pod's node affinity/selector
kubectl delete pod no-node
```

### 4. Node affinity — required (hard) rule

```yaml
# affinity-pod.yaml
apiVersion: v1
kind: Pod
metadata:
  name: affinity-pod
spec:
  affinity:
    nodeAffinity:
      requiredDuringSchedulingIgnoredDuringExecution:
        nodeSelectorTerms:
        - matchExpressions:
          - key: disktype
            operator: In
            values: ["ssd", "nvme"]
  containers:
  - name: nginx
    image: nginx
```

```bash
kubectl apply -f affinity-pod.yaml
kubectl get pod affinity-pod -o wide   # lands on the ssd node
```

### 5. Node affinity — preferred (soft) rule

Change the pod to *prefer* but not require a label, and use a label no node has — it should still schedule (soft rule ignored when unsatisfiable):

```yaml
  affinity:
    nodeAffinity:
      preferredDuringSchedulingIgnoredDuringExecution:
      - weight: 1
        preference:
          matchExpressions:
          - key: zone
            operator: In
            values: ["east"]
```

```bash
# recreate the pod with this block instead — it schedules anywhere,
# preferring a zone=east node if one existed
```

### 6. Manual scheduling with nodeName (bypass the scheduler)

```yaml
# manual-pod.yaml
apiVersion: v1
kind: Pod
metadata:
  name: manual-pod
spec:
  nodeName: cka-practice-worker2      # scheduler is skipped entirely
  containers:
  - name: nginx
    image: nginx
```

```bash
kubectl apply -f manual-pod.yaml
kubectl get pod manual-pod -o wide    # NODE == cka-practice-worker2, no scheduler involved
```

`nodeName` skips all filtering/scoring — no nodeSelector, taint, or resource checks. (Deeper dive on what the scheduler does when it's gone: [06-troubleshooting/practice/04](../../06-troubleshooting/practice/04-manual-scheduling.md).)

### 7. Clean up

```bash
kubectl label node cka-practice-worker disktype-
kubectl config set-context --current --namespace=default
kubectl delete namespace sched-lab
```

---

## Verification Checklist

- [ ] Added a node label and viewed it with `-L`
- [ ] Scheduled a pod onto a specific node with nodeSelector
- [ ] Saw a pod stay `Pending` with a `FailedScheduling` event for an unmatchable selector
- [ ] Used `requiredDuringScheduling` node affinity with `In` / multiple values
- [ ] Understand preferred (soft) affinity still schedules when unsatisfiable
- [ ] Placed a pod directly with `nodeName`, bypassing the scheduler

---

## Exam Tips

- **nodeSelector** is the fastest tool when the match is a single label equality; reach for **node affinity** only when you need `In`/`NotIn`/`Exists` or soft preferences.
- `requiredDuringScheduling...` = hard filter (Pending if unmet). `preferredDuringScheduling...` = soft score (schedules anyway if unmet).
- A `Pending` pod with a `FailedScheduling` event citing "node affinity/selector" means no node matches — check your labels with `kubectl get nodes -L <key>`.
- `nodeName` is the manual-scheduling escape hatch and a useful diagnostic, but never a real placement strategy (it ignores taints and resource fit).
