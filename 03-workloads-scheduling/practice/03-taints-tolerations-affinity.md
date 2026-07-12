# Practice: Taints, Tolerations, and Pod Affinity

**Objective**: Repel pods from a node with taints, allow specific pods back with tolerations, and control pod-to-pod placement with anti-affinity and topology spread.

**Time**: ~20 minutes

**Prerequisites**: A running kind cluster.

---

## Setup

```bash
kubectl create namespace taint-lab
kubectl config set-context --current --namespace=taint-lab
```

---

## Part 1: Taints and Tolerations

### 1. Taint a worker node

```bash
kubectl taint node cka-practice-worker dedicated=gpu:NoSchedule
kubectl describe node cka-practice-worker | grep Taints
```

### 2. Show that ordinary pods now avoid it

```bash
kubectl create deployment plain --image=nginx --replicas=4
kubectl get pods -l app=plain -o wide
# none land on cka-practice-worker (control-plane is also tainted, so they
# pack onto cka-practice-worker2)
```

### 3. Add a matching toleration

```yaml
# gpu-pod.yaml
apiVersion: v1
kind: Pod
metadata:
  name: gpu-pod
spec:
  tolerations:
  - key: "dedicated"
    operator: "Equal"
    value: "gpu"
    effect: "NoSchedule"
  containers:
  - name: nginx
    image: nginx
```

```bash
kubectl apply -f gpu-pod.yaml
kubectl get pod gpu-pod -o wide
```

> Note: the toleration *allows* the pod onto the tainted node but doesn't *force* it there — the scheduler could still pick `worker2`. To pin it, add a nodeSelector/affinity for that node too.

### 4. Try NoExecute — eviction of running pods

```bash
# Put a plain pod on worker2, then taint worker2 with NoExecute
kubectl taint node cka-practice-worker2 maintenance=true:NoExecute
kubectl get pods -o wide -w
# intolerant pods on worker2 get evicted; watch them terminate & reschedule
```

Clean up the taints:

```bash
kubectl taint node cka-practice-worker dedicated=gpu:NoSchedule-
kubectl taint node cka-practice-worker2 maintenance=true:NoExecute-
```

## Part 2: Pod Anti-Affinity (spread replicas)

### 5. Force replicas onto different nodes

```yaml
# spread.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: spread
spec:
  replicas: 2
  selector:
    matchLabels:
      app: spread
  template:
    metadata:
      labels:
        app: spread
    spec:
      affinity:
        podAntiAffinity:
          requiredDuringSchedulingIgnoredDuringExecution:
          - labelSelector:
              matchLabels:
                app: spread
            topologyKey: kubernetes.io/hostname
      containers:
      - name: nginx
        image: nginx
```

```bash
kubectl apply -f spread.yaml
kubectl get pods -l app=spread -o wide
# the two replicas land on different nodes (same-node placement forbidden)
```

### 6. Watch anti-affinity block scheduling when it can't be satisfied

```bash
kubectl scale deployment spread --replicas=5
kubectl get pods -l app=spread -o wide
# only as many as there are schedulable nodes become Running; the rest stay
# Pending — required anti-affinity can't place two on the same host
kubectl describe pod <a-pending-one> | grep -A5 Events
```

## Part 3: Topology Spread Constraints

### 7. Even distribution with maxSkew

```yaml
# in a pod/deployment template spec:
  topologySpreadConstraints:
  - maxSkew: 1
    topologyKey: kubernetes.io/hostname
    whenUnsatisfiable: DoNotSchedule
    labelSelector:
      matchLabels:
        app: spread
```

`maxSkew: 1` means the pod count per node may differ by at most 1. `DoNotSchedule` makes it a hard rule (vs `ScheduleAnyway`).

### 8. Clean up

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace taint-lab
```

---

## Verification Checklist

- [ ] Tainted a node and confirmed plain pods avoid it
- [ ] Added a matching toleration and scheduled a pod onto the tainted node
- [ ] Observed `NoExecute` evict running intolerant pods
- [ ] Removed taints with the trailing `-`
- [ ] Used required pod anti-affinity to spread replicas across nodes
- [ ] Saw excess replicas stay `Pending` when anti-affinity can't be met
- [ ] Understand `maxSkew` / `whenUnsatisfiable` in topology spread

---

## Exam Tips

- Taint **on the node**, toleration **on the pod** — and a toleration only *permits*, it doesn't *attract*. Combine with affinity/nodeSelector to actually pin a pod to a dedicated node.
- Taint effects: `NoSchedule` (block new), `PreferNoSchedule` (soft), `NoExecute` (block new **and evict** running). Remove any taint by repeating it with a trailing `-`.
- `operator: Exists` (no value) tolerates *any* taint with that key — handy but broad.
- Required pod anti-affinity can leave pods `Pending` if there aren't enough distinct topology domains — a common "why won't my 5th replica schedule" gotcha on a 3-node cluster.
- Cross-reference node-level cordon/drain taint behavior in [01-cluster-architecture/practice/05](../../01-cluster-architecture/practice/05-node-management.md).
