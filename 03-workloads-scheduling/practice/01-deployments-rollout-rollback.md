# Practice: Deployments — Rollout and Rollback

**Objective**: Create and scale a Deployment, drive a rolling update, inspect revision history, and roll back — the single most common workload task set on the exam.

**Time**: ~20 minutes

**Prerequisites**: A running kind cluster.

---

## Setup

```bash
alias k=kubectl
export do="--dry-run=client -o yaml"
kubectl create namespace rollout-lab
kubectl config set-context --current --namespace=rollout-lab
```

---

## Tasks

### 1. Create and scale a Deployment

```bash
kubectl create deployment web --image=nginx:1.25 --replicas=3
kubectl get deploy web
kubectl get rs               # one ReplicaSet, owned by the deployment
kubectl get pods -o wide

kubectl scale deployment web --replicas=5
kubectl get pods -l app=web
```

### 2. Set the rollout strategy explicitly

```bash
kubectl edit deployment web
```

Under `spec.strategy`, confirm/set:

```yaml
strategy:
  type: RollingUpdate
  rollingUpdate:
    maxSurge: 1          # at most 1 extra pod above 5 during rollout
    maxUnavailable: 1    # at most 1 pod down during rollout
```

### 3. Trigger a rolling update and watch it

```bash
kubectl set image deployment/web nginx=nginx:1.26
kubectl rollout status deployment/web

# In another view, watch the ReplicaSet handoff (old scales down, new scales up)
kubectl get rs -w
```

You'll see a **second** ReplicaSet appear — each template change creates a new revision.

### 4. Inspect revision history

```bash
kubectl rollout history deployment/web
```

To get useful change-cause annotations, trigger changes with `--record` or annotate:

```bash
kubectl annotate deployment/web kubernetes.io/change-cause="bump to nginx 1.26"
kubectl rollout history deployment/web
kubectl rollout history deployment/web --revision=2   # detail for one revision
```

### 5. Break a rollout and observe it stall

```bash
kubectl set image deployment/web nginx=nginx:doesnotexist
kubectl rollout status deployment/web --timeout=30s     # will not complete
kubectl get pods         # new pod stuck ImagePullBackOff
```

Note `maxUnavailable` protects you: the old pods keep serving because the new one never becomes Ready.

### 6. Roll back

```bash
kubectl rollout undo deployment/web            # back to previous good revision
kubectl rollout status deployment/web
kubectl get pods                                # all Running again

# Roll back to a specific revision instead
kubectl rollout undo deployment/web --to-revision=1
```

### 7. Pause / resume for batching multiple edits

```bash
kubectl rollout pause deployment/web
kubectl set image deployment/web nginx=nginx:1.27
kubectl set resources deployment/web -c nginx --limits=cpu=200m,memory=128Mi
# nothing has rolled out yet — both changes are staged
kubectl rollout resume deployment/web           # single rollout applies both
```

### 8. Clean up

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace rollout-lab
```

---

## Verification Checklist

- [ ] Created, scaled, and confirmed a Deployment owns a ReplicaSet
- [ ] Set `maxSurge`/`maxUnavailable` and watched the RS handoff during an update
- [ ] Read `rollout history` and a specific revision
- [ ] Watched a bad-image rollout stall without taking down old pods
- [ ] Rolled back with `undo` and with `--to-revision`
- [ ] Used `pause`/`resume` to batch changes into one rollout

---

## Exam Tips

- `kubectl set image deployment/<name> <container>=<image>` is the fast path for an update — no YAML editing.
- `kubectl rollout undo` with no flag goes back exactly one revision; use `--to-revision=N` (from `rollout history`) to target a specific one.
- A stalled rollout (new pods not Ready) does **not** take down the old ReplicaSet — that's `maxUnavailable` doing its job. Fix the image and it proceeds.
- Set `kubernetes.io/change-cause` annotations so `rollout history` is actually useful; otherwise the CHANGE-CAUSE column is `<none>`.
- `kubectl scale` and `kubectl set image`/`set resources` are all imperative one-liners — reach for them before editing YAML on the clock.
