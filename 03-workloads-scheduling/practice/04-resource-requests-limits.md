# Practice: Resource Requests, Limits, and Their Effect on Scheduling

**Objective**: See how **requests** drive scheduling (and cause `Pending` pods), how **limits** are enforced at runtime (OOMKill vs. throttle), and how LimitRanges and ResourceQuotas constrain a namespace.

**Time**: ~20 minutes

**Prerequisites**: A running kind cluster. Worker nodes show `16 cpu / ~8Gi` allocatable (`kubectl describe node cka-practice-worker | grep -A5 Allocatable`).

---

## Setup

```bash
kubectl create namespace res-lab
kubectl config set-context --current --namespace=res-lab
```

---

## Tasks

### 1. A pod with requests and limits

```yaml
# guaranteed.yaml
apiVersion: v1
kind: Pod
metadata:
  name: sized
spec:
  containers:
  - name: app
    image: nginx
    resources:
      requests:
        cpu: "250m"
        memory: "64Mi"
      limits:
        cpu: "500m"
        memory: "128Mi"
```

```bash
kubectl apply -f guaranteed.yaml
kubectl describe pod sized | grep -A6 Requests
```

### 2. Force a Pending pod with an impossible request

Request more CPU than any node has allocatable:

```bash
kubectl run toobig --image=nginx \
  --overrides='{"spec":{"containers":[{"name":"toobig","image":"nginx","resources":{"requests":{"cpu":"64"}}}]}}'

kubectl get pod toobig                       # Pending
kubectl describe pod toobig | grep -A5 Events
# 0/3 nodes are available: ... Insufficient cpu
```

Key point: **scheduling looks at `requests`, not `limits`**, and compares against node **allocatable**. Delete it:

```bash
kubectl delete pod toobig
```

### 3. Watch a memory limit get enforced (OOMKilled)

```yaml
# oom.yaml
apiVersion: v1
kind: Pod
metadata:
  name: oom
spec:
  containers:
  - name: hog
    image: polinux/stress
    resources:
      limits:
        memory: "64Mi"
    command: ["stress"]
    args: ["--vm", "1", "--vm-bytes", "150M", "--vm-hang", "1"]
```

```bash
kubectl apply -f oom.yaml
kubectl get pod oom -w
# container tries to use 150M against a 64Mi limit -> OOMKilled -> CrashLoopBackOff
kubectl describe pod oom | grep -A3 "Last State"
# Reason: OOMKilled
kubectl delete pod oom
```

> Memory over limit = **killed**. CPU over limit = **throttled** (never killed) — a distinction the exam likes.

### 4. Understand QoS classes

```bash
kubectl get pod sized -o jsonpath='{.status.qosClass}'; echo
```

- **Guaranteed**: requests == limits for every container/resource.
- **Burstable**: has requests but not matching limits.
- **BestEffort**: no requests or limits at all.

QoS drives eviction order under node memory pressure (BestEffort evicted first).

### 5. Constrain the namespace with a LimitRange

```yaml
# limitrange.yaml
apiVersion: v1
kind: LimitRange
metadata:
  name: defaults
spec:
  limits:
  - default:              # applied as limits if pod omits them
      cpu: "500m"
      memory: "128Mi"
    defaultRequest:       # applied as requests if pod omits them
      cpu: "100m"
      memory: "64Mi"
    type: Container
```

```bash
kubectl apply -f limitrange.yaml
kubectl run defaulted --image=nginx
kubectl describe pod defaulted | grep -A6 Requests   # inherited the defaults
```

### 6. Cap total usage with a ResourceQuota

```yaml
# quota.yaml
apiVersion: v1
kind: ResourceQuota
metadata:
  name: team-quota
spec:
  hard:
    requests.cpu: "1"
    requests.memory: 512Mi
    pods: "5"
```

```bash
kubectl apply -f quota.yaml
kubectl describe quota team-quota
# Try to exceed it:
kubectl create deployment big --image=nginx --replicas=10
kubectl get deploy big          # fewer than 10 available
kubectl get events | grep -i quota   # forbidden: exceeded quota
```

### 7. Clean up

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace res-lab
```

---

## Verification Checklist

- [ ] Created a pod with explicit requests + limits and read them back
- [ ] Forced a `Pending` pod with `Insufficient cpu` by over-requesting
- [ ] Confirmed scheduling uses **requests** vs node **allocatable**
- [ ] Saw a memory-limit violation produce `OOMKilled`
- [ ] Identified a pod's QoS class and know the three classes
- [ ] Applied a LimitRange (defaults) and a ResourceQuota (hard caps)

---

## Exam Tips

- **Scheduling = requests, runtime enforcement = limits.** A `Pending` pod with `Insufficient cpu/memory` means requests don't fit any node's allocatable — lower the request or free capacity.
- Memory over limit → `OOMKilled` (check `Last State` in `describe`). CPU over limit → throttled, never killed.
- QoS: requests==limits → **Guaranteed**; partial → **Burstable**; none → **BestEffort**. Matters for eviction order.
- A **LimitRange** injects defaults into pods that omit resources; a **ResourceQuota** caps namespace totals and *rejects* creates that would exceed it (with a `forbidden: exceeded quota` event).
- With a ResourceQuota on requests/limits in place, pods that specify **no** resources get rejected — LimitRange defaults are how you keep that working.
