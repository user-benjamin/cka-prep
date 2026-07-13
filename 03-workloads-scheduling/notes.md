# Workloads & Scheduling

## Learning Objectives

- Deploy and manage applications with Deployments; perform rolling updates and rollbacks
- Scale applications and understand self-healing primitives
- Use ConfigMaps and Secrets to configure applications
- Understand how resource requests/limits affect Pod scheduling
- Control placement with nodeSelector, affinity, taints/tolerations, and topology spread
- Configure workload autoscaling with the HorizontalPodAutoscaler

> Unlike domains 01–02, almost everything here runs as plain `kubectl` against the kind cluster — no exec-into-the-control-plane needed. That makes this domain the best one for building raw kubectl speed, which is what the exam clock rewards. Every exercise in [practice/](./practice/) is fully runnable in kind.

## Speed setup (do this first, every session)

```bash
alias k=kubectl
export do="--dry-run=client -o yaml"    # generate manifests fast:  k run x --image=nginx $do
export now="--force --grace-period=0"    # delete pods immediately
kubectl config set-context --current --namespace=<ns>   # stop typing -n
```

`kubectl explain <resource>.spec --recursive` is your in-exam field reference when you forget a YAML path.

## Workload Resources

| Resource | Use it for | Key trait |
|----------|-----------|-----------|
| **Pod** | Smallest unit; rarely created directly | One or more containers sharing net + storage |
| **ReplicaSet** | Maintains N replicas | You almost never make these directly — Deployments own them |
| **Deployment** | Stateless apps | Rolling updates + rollback via ReplicaSet revisions |
| **StatefulSet** | Stateful apps (DBs) | Stable pod identity (`pod-0`, `pod-1`), ordered rollout, per-pod PVCs |
| **DaemonSet** | One pod per node (agents) | Auto-schedules to new nodes; tolerates node taints |
| **Job** | Run-to-completion batch | Retries via `backoffLimit`; `completions`/`parallelism` |
| **CronJob** | Scheduled Jobs | `schedule:` cron; creates a Job per run |

### Deployments — rollout & rollback

A Deployment owns ReplicaSets; each image/template change creates a new ReplicaSet (a "revision"). Rolling update is governed by strategy:

```yaml
spec:
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 25%          # extra pods allowed above desired during rollout
      maxUnavailable: 25%    # pods allowed down during rollout
```

```bash
kubectl set image deploy/web nginx=nginx:1.26   # trigger a rollout
kubectl rollout status deploy/web               # watch it
kubectl rollout history deploy/web              # list revisions
kubectl rollout undo deploy/web                 # roll back one revision
kubectl rollout undo deploy/web --to-revision=2 # roll back to a specific one
kubectl rollout pause deploy/web                # stage multiple edits, then resume
kubectl rollout resume deploy/web
```

Hands-on: [practice/01](./practice/01-deployments-rollout-rollback.md).

## Scheduling

The scheduler picks a node in two phases: **filtering** (which nodes *can* run this pod — taints, resource fit, nodeSelector, required affinity) then **scoring** (which is *best* — preferred affinity, spread). Setting `spec.nodeName` bypasses the scheduler entirely.

### nodeSelector — simplest placement

```yaml
spec:
  nodeSelector:
    disktype: ssd        # pod only lands on nodes labeled disktype=ssd
```

### Node affinity — expressive placement

```yaml
spec:
  affinity:
    nodeAffinity:
      requiredDuringSchedulingIgnoredDuringExecution:      # hard rule
        nodeSelectorTerms:
        - matchExpressions:
          - key: disktype
            operator: In          # In, NotIn, Exists, DoesNotExist, Gt, Lt
            values: ["ssd"]
      preferredDuringSchedulingIgnoredDuringExecution:      # soft rule
      - weight: 1
        preference:
          matchExpressions:
          - key: zone
            operator: In
            values: ["us-east-1a"]
```

"IgnoredDuringExecution" = the rule is only checked at schedule time; a running pod isn't evicted if labels later change. Hands-on: [practice/02](./practice/02-node-scheduling.md).

### Taints & Tolerations — nodes repelling pods

Taints are on **nodes**; tolerations are on **pods**. A taint repels pods that don't tolerate it. This is the inverse of affinity (which *attracts*). The control plane node carries `node-role.kubernetes.io/control-plane:NoSchedule` by default — that's why workloads avoid it.

```bash
kubectl taint node <node> gpu=true:NoSchedule       # add
kubectl taint node <node> gpu=true:NoSchedule-      # remove (trailing -)
```

```yaml
spec:
  tolerations:
  - key: "gpu"
    operator: "Equal"      # or "Exists" (ignores value)
    value: "true"
    effect: "NoSchedule"   # NoSchedule | PreferNoSchedule | NoExecute
```

- `NoSchedule` — new intolerant pods rejected; existing ones stay.
- `NoExecute` — also **evicts** running intolerant pods (with optional `tolerationSeconds`).

> A toleration lets a pod *tolerate* a taint — it does **not** *force* the pod onto the tainted node. Pair with nodeSelector/affinity if you want to actually target it. Hands-on: [practice/03](./practice/03-taints-tolerations-affinity.md).

### Pod affinity / anti-affinity — place relative to other pods

```yaml
spec:
  affinity:
    podAntiAffinity:        # keep replicas apart (spread across nodes)
      requiredDuringSchedulingIgnoredDuringExecution:
      - labelSelector:
          matchLabels:
            app: web
        topologyKey: kubernetes.io/hostname
```

`topologyKey` defines the domain ("same node," "same zone"). Pod **anti**-affinity spreads; pod affinity co-locates (e.g. app near its cache).

### Topology spread constraints — even distribution

```yaml
spec:
  topologySpreadConstraints:
  - maxSkew: 1
    topologyKey: kubernetes.io/hostname
    whenUnsatisfiable: DoNotSchedule    # or ScheduleAnyway
    labelSelector:
      matchLabels:
        app: web
```

## Resources & Scheduling

Requests are what the **scheduler** reserves; limits are what the **kubelet/runtime** enforce at runtime.

```yaml
resources:
  requests:      # used for scheduling (must fit node allocatable)
    cpu: "250m"
    memory: "64Mi"
  limits:        # enforced at runtime
    cpu: "500m"
    memory: "128Mi"
```

- A pod stays **Pending** with `FailedScheduling / Insufficient cpu|memory` if no node has enough *allocatable* room for its **requests** (not limits).
- Exceeding a **memory** limit → container **OOMKilled**. Exceeding a **cpu** limit → throttled, not killed.
- Our worker nodes show `16 cpu / ~8Gi` allocatable — request more than that and the pod won't schedule. Hands-on: [practice/04](./practice/04-resource-requests-limits.md).

## Configuring Apps: ConfigMaps & Secrets

```bash
kubectl create configmap app-cfg --from-literal=LOG_LEVEL=debug --from-file=app.properties
kubectl create secret generic db-cred --from-literal=PASSWORD=s3cret
```

Consume as env vars or mounted files:

```yaml
envFrom:
- configMapRef: { name: app-cfg }     # all keys as env vars
env:
- name: DB_PASSWORD
  valueFrom:
    secretKeyRef: { name: db-cred, key: PASSWORD }
volumes:
- name: cfg
  configMap: { name: app-cfg }        # each key becomes a file
```

Secrets are only base64-encoded, not encrypted at rest by default. Hands-on: [practice/05](./practice/05-configmaps-secrets.md).

## Pod Design: multi-container, init, probes

- **Init containers** run to completion, in order, before app containers start — use for setup/waiting on a dependency.
- **Sidecars** (modern form: an init container with `restartPolicy: Always`) run alongside the app for the pod's lifetime.
- **Probes**: `livenessProbe` (restart if failing), `readinessProbe` (remove from Service endpoints if failing), `startupProbe` (protect slow-starting apps). Hands-on: [practice/07](./practice/07-multi-container-init-probes.md).

## Workload Autoscaling (HPA)

The **HorizontalPodAutoscaler** adjusts a Deployment's replica count based on observed metrics — most commonly CPU utilization, computed as `actual usage / requested CPU` averaged across pods. Two hard prerequisites, and both fail silently as `<unknown>` targets:

1. **metrics-server** must be installed (kind doesn't ship it — and on kind it needs `--kubelet-insecure-tls`).
2. Target pods must have **CPU requests** set — utilization is a percentage *of the request*.

```bash
kubectl autoscale deployment web --cpu-percent=50 --min=2 --max=10
kubectl get hpa                    # TARGETS column: current%/target%
kubectl describe hpa web           # scaling Events + conditions
```

Scale-up reacts within ~a minute; scale-down waits out a **5-minute stabilization window** by default (don't mistake the wait for a broken HPA). The declarative form is `autoscaling/v2` with a `metrics:` list. VPA (adjusts requests, not replicas) and Cluster Autoscaler (adds nodes) are related but distinct — know them conceptually. Hands-on, including the metrics-server install: [practice/08](./practice/08-hpa-autoscaling.md).

## Commands

```bash
# Deployments
kubectl create deployment web --image=nginx --replicas=3
kubectl scale deployment web --replicas=5
kubectl set image deployment/web nginx=nginx:1.26
kubectl rollout status|history|undo deployment/web
kubectl autoscale deployment web --min=2 --max=10 --cpu-percent=80

# Fast manifest generation (then edit the YAML)
kubectl run pod1 --image=nginx $do > pod.yaml
kubectl create job hello --image=busybox $do -- echo hi > job.yaml
kubectl create cronjob hello --image=busybox --schedule="*/1 * * * *" $do -- echo hi

# Scheduling inspection
kubectl get pod <p> -o wide                     # which node
kubectl describe pod <p> | grep -A10 Events      # why Pending
kubectl get events --field-selector reason=FailedScheduling

# Labels / taints
kubectl label node <node> disktype=ssd
kubectl taint node <node> key=val:NoSchedule
```

## Notes

*Add your notes here as you study this domain*
