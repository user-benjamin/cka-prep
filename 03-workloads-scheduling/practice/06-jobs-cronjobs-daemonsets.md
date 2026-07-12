# Practice: Jobs, CronJobs, DaemonSets, and StatefulSets

**Objective**: Create and reason about the non-Deployment workload controllers — run-to-completion Jobs, scheduled CronJobs, per-node DaemonSets, and stable-identity StatefulSets.

**Time**: ~25 minutes

**Prerequisites**: A running kind cluster.

---

## Setup

```bash
kubectl create namespace ctrl-lab
kubectl config set-context --current --namespace=ctrl-lab
export do="--dry-run=client -o yaml"
```

---

## Part 1: Jobs

### 1. Create a simple Job

```bash
kubectl create job pi --image=perl:5.34 $do -- \
  perl -Mbignum=bpi -wle 'print bpi(200)' > pi-job.yaml
kubectl apply -f pi-job.yaml

kubectl get job pi -w                # COMPLETIONS 0/1 -> 1/1
kubectl logs job/pi | tail -1        # the computed digits
```

### 2. Parallelism and completions

```yaml
# batch.yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: batch
spec:
  completions: 6        # total successful pods required
  parallelism: 2        # how many run at once
  backoffLimit: 4       # retries before the Job is marked Failed
  template:
    spec:
      restartPolicy: Never       # Jobs must use Never or OnFailure
      containers:
      - name: work
        image: busybox
        command: ["sh", "-c", "echo working; sleep 3"]
```

```bash
kubectl apply -f batch.yaml
kubectl get pods -l job-name=batch -w    # 2 at a time until 6 complete
```

### 3. See backoffLimit in action (failing job)

```bash
kubectl create job flaky --image=busybox $do -- sh -c 'exit 1' > flaky.yaml
# edit flaky.yaml: set spec.backoffLimit: 2
kubectl apply -f flaky.yaml
kubectl get job flaky -w            # retries, then marked Failed
kubectl describe job flaky | grep -A3 Events
```

## Part 2: CronJobs

### 4. Create a CronJob

```bash
kubectl create cronjob heartbeat --image=busybox \
  --schedule="*/1 * * * *" -- sh -c 'date; echo alive'

kubectl get cronjob heartbeat
kubectl get jobs -w                # a new Job appears each minute
kubectl logs job/<generated-job-name>
```

### 5. Key CronJob fields

```bash
kubectl explain cronjob.spec | grep -A2 -E "concurrencyPolicy|startingDeadline|successfulJobsHistoryLimit|suspend"
```

- `concurrencyPolicy`: `Allow` (default) | `Forbid` (skip if last still running) | `Replace`.
- `suspend: true` pauses scheduling without deleting.
- `successfulJobsHistoryLimit` / `failedJobsHistoryLimit` cap retained Jobs.

```bash
kubectl delete cronjob heartbeat
```

## Part 3: DaemonSets

### 6. Create a DaemonSet — one pod per node

```yaml
# ds.yaml
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: node-agent
spec:
  selector:
    matchLabels:
      app: node-agent
  template:
    metadata:
      labels:
        app: node-agent
    spec:
      containers:
      - name: agent
        image: busybox
        command: ["sh", "-c", "sleep infinity"]
```

```bash
kubectl apply -f ds.yaml
kubectl get ds node-agent
kubectl get pods -l app=node-agent -o wide
# one pod on each worker (control plane excluded by its taint unless tolerated)
```

### 7. Make it run on the control plane too

Add a toleration for the control-plane taint and reapply:

```yaml
    spec:
      tolerations:
      - key: node-role.kubernetes.io/control-plane
        operator: Exists
        effect: NoSchedule
```

```bash
kubectl get pods -l app=node-agent -o wide   # now includes the control-plane node
```

This is exactly how `kube-proxy` and CNI DaemonSets run everywhere.

## Part 4: StatefulSets

### 8. Create a StatefulSet

```yaml
# sts.yaml
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: web
spec:
  serviceName: web          # needs a (headless) Service for stable DNS
  replicas: 3
  selector:
    matchLabels:
      app: web
  template:
    metadata:
      labels:
        app: web
    spec:
      containers:
      - name: nginx
        image: nginx
```

```bash
kubectl apply -f sts.yaml
kubectl get pods -l app=web -w
# pods created IN ORDER: web-0, then web-1, then web-2 (stable, ordinal names)

kubectl delete pod web-1
kubectl get pods -l app=web        # recreated as web-1 (same identity, not a random hash)
```

Contrast with a Deployment, whose pods get random suffixes and no ordering guarantee.

### 9. Clean up

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace ctrl-lab
```

---

## Verification Checklist

- [ ] Ran a Job to completion and read its logs
- [ ] Used `completions` + `parallelism`, and saw `backoffLimit` fail a broken Job
- [ ] Created a CronJob and watched it spawn a Job per interval
- [ ] Know `concurrencyPolicy` and `suspend`
- [ ] Created a DaemonSet (one pod/node) and extended it to the control plane with a toleration
- [ ] Created a StatefulSet and saw ordered, stable-identity pods (`web-0..2`)

---

## Exam Tips

- Job pods **must** set `restartPolicy: Never` or `OnFailure` — `Always` is invalid for Jobs.
- `kubectl create job` and `kubectl create cronjob --schedule=...` generate the YAML instantly — start there, then add `parallelism`/`completions`/`concurrencyPolicy` by hand.
- DaemonSets auto-tolerate some node conditions but **not** arbitrary taints — add explicit tolerations to run on tainted nodes (like the control plane).
- StatefulSet = stable network identity + ordered rollout + per-pod storage (via `volumeClaimTemplates`, covered in [05-storage](../../05-storage/notes.md)). Reach for it only when the app actually needs identity/order; otherwise a Deployment is simpler.
- To run a one-off task, `kubectl run <name> --image=... --restart=Never` makes a bare Pod; `--restart=OnFailure` makes a Job.
