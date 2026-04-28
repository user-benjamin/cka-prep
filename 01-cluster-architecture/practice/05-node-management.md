# Practice: Node Management

**Objective**: Cordon, drain, and uncordon nodes — and work with labels, taints, and tolerations.

**Time**: ~15 minutes

---

## Tasks

### 1. View node status and details

```bash
kubectl get nodes
kubectl get nodes -o wide          # shows IPs, OS, container runtime
kubectl describe node <node-name>  # full detail: taints, labels, conditions, capacity
```

### 2. Cordon a node

Cordoning marks a node as unschedulable — no new pods will be placed on it, but existing pods keep running.

```bash
kubectl cordon <node-name>

# Verify
kubectl get nodes   # node shows SchedulingDisabled
```

### 3. Drain a node

Draining evicts all pods from the node (except DaemonSet pods, which are ignored by default). Used before maintenance.

```bash
kubectl drain <node-name> --ignore-daemonsets --delete-emptydir-data
```

Flags explained:
- `--ignore-daemonsets`: skip DaemonSet-managed pods (they can't be evicted anyway)
- `--delete-emptydir-data`: allow eviction of pods using `emptyDir` volumes (data will be lost)

```bash
# Verify no non-DaemonSet pods remain on the node
kubectl get pods -o wide --all-namespaces | grep <node-name>
```

### 4. Uncordon the node

After maintenance, restore the node to schedulable:

```bash
kubectl uncordon <node-name>
kubectl get nodes   # should show Ready again
```

### 5. Work with node labels

```bash
# View labels on a node
kubectl get node <node-name> --show-labels

# Add a label
kubectl label node <node-name> disk=ssd

# Remove a label
kubectl label node <node-name> disk-

# Use nodeSelector in a pod to target labeled nodes
```

Example pod using `nodeSelector`:
```yaml
apiVersion: v1
kind: Pod
metadata:
  name: ssd-pod
spec:
  nodeSelector:
    disk: ssd
  containers:
  - name: nginx
    image: nginx
```

### 6. Work with taints and tolerations

Taints repel pods from a node. Only pods with a matching toleration are scheduled there.

```bash
# Add a taint
kubectl taint node <node-name> key=value:NoSchedule

# Remove a taint (note the trailing -)
kubectl taint node <node-name> key=value:NoSchedule-

# View taints on a node
kubectl describe node <node-name> | grep Taint
```

Taint effects:
- `NoSchedule` — new pods without toleration won't be scheduled
- `PreferNoSchedule` — scheduler tries to avoid the node
- `NoExecute` — new pods won't schedule AND existing pods without toleration are evicted

Example toleration in a pod:
```yaml
spec:
  tolerations:
  - key: "key"
    operator: "Equal"
    value: "value"
    effect: "NoSchedule"
```

---

## Verification Checklist

- [ ] Node shows `SchedulingDisabled` after `cordon`
- [ ] `drain` evicts pods (excluding DaemonSets)
- [ ] Node is `Ready` and schedulable after `uncordon`
- [ ] Can add/remove labels and use `nodeSelector` to target nodes
- [ ] Can add/remove taints and understand the three effects

---

## Exam Tips

- **Drain before maintenance** — always `drain` (not just `cordon`) if the question asks you to prepare a node for maintenance.
- The `--delete-emptydir-data` flag is frequently needed. If `drain` hangs or errors, add it.
- Control plane nodes are tainted with `node-role.kubernetes.io/control-plane:NoSchedule` by default — that's why workloads don't run there.
- `kubectl cordon` is implicitly done by `kubectl drain` — you don't need both.
