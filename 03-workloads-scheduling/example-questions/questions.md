# Example Exam Questions: Workloads & Scheduling

These questions are written in CKA exam style — imperative, task-based, with a specific context and expected deliverable.

---

## Question 1 — Rolling Update and Rollback

**Context**: Cluster `k8s-prod`, namespace `web`. A Deployment named `frontend` runs `nginx:1.25` with 4 replicas.

**Task**: Update `frontend` to `nginx:1.26`, record the change cause, then roll it back to the previous revision.

<details>
<summary>Hints</summary>

- `kubectl set image` triggers the rollout
- `rollout history` lists revisions; `rollout undo` reverts
</details>

<details>
<summary>Solution</summary>

```bash
kubectl set image deployment/frontend nginx=nginx:1.26 -n web
kubectl annotate deployment/frontend -n web \
  kubernetes.io/change-cause="update to nginx 1.26"
kubectl rollout status deployment/frontend -n web

# Roll back
kubectl rollout undo deployment/frontend -n web
kubectl rollout history deployment/frontend -n web
```
</details>

---

## Question 2 — Schedule onto a Specific Node

**Context**: Cluster `k8s-prod`. Node `worker-1` has SSDs and is labeled for it. You must ensure a new pod `cache` only runs on SSD nodes.

**Task**: Label `worker-1` with `disktype=ssd` and create pod `cache` (image `redis`) that is required to run only on SSD nodes.

<details>
<summary>Hints</summary>

- `kubectl label node`
- Either `nodeSelector` or `requiredDuringScheduling` node affinity satisfies "required"
</details>

<details>
<summary>Solution</summary>

```bash
kubectl label node worker-1 disktype=ssd
```

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: cache
spec:
  nodeSelector:
    disktype: ssd
  containers:
  - name: redis
    image: redis
```

```bash
kubectl apply -f cache.yaml
kubectl get pod cache -o wide     # must be on worker-1
```
</details>

---

## Question 3 — Dedicated Node with Taint + Toleration

**Context**: Cluster `k8s-prod`. Node `gpu-1` must be reserved for GPU workloads only.

**Task**: Taint `gpu-1` so ordinary pods avoid it, then create a Deployment `ml-job` (image `nginx`, 2 replicas) that is *allowed* to run there.

<details>
<summary>Hints</summary>

- Taint the node with `NoSchedule`
- Add a matching toleration to the pod template
- A toleration only permits — you don't need to *force* placement for this task
</details>

<details>
<summary>Solution</summary>

```bash
kubectl taint node gpu-1 dedicated=gpu:NoSchedule
```

Pod template tolerations:

```yaml
      tolerations:
      - key: "dedicated"
        operator: "Equal"
        value: "gpu"
        effect: "NoSchedule"
```

```bash
kubectl create deployment ml-job --image=nginx --replicas=2 --dry-run=client -o yaml > ml.yaml
# add the tolerations block under spec.template.spec, then:
kubectl apply -f ml.yaml
```
</details>

---

## Question 4 — Diagnose a Pending Pod

**Context**: Cluster `k8s-prod`. A pod `analytics` is stuck `Pending`. Nodes appear healthy.

**Task**: Determine why it isn't scheduling and state the fix.

<details>
<summary>Hints</summary>

- `kubectl describe pod` events
- Scheduling uses `requests`, compared to node allocatable
</details>

<details>
<summary>Solution</summary>

```bash
kubectl describe pod analytics | grep -A5 Events
```

If the event says `Insufficient cpu` / `Insufficient memory`, the pod's **requests** exceed any node's allocatable — lower the requests or add capacity. If it says "node(s) didn't match node affinity/selector" or "had taint that the pod didn't tolerate," fix the label/selector or add a toleration.

```bash
kubectl get pod analytics -o jsonpath='{.spec.containers[0].resources.requests}'
kubectl describe nodes | grep -A5 Allocatable
```
</details>

---

## Question 5 — ConfigMap and Secret Injection

**Context**: Cluster `k8s-dev`, namespace `app`. Pod `api` needs `LOG_LEVEL=info` from a ConfigMap and `API_KEY=abc123` from a Secret, both as environment variables.

**Task**: Create the ConfigMap and Secret and a pod that consumes both as env vars.

<details>
<summary>Hints</summary>

- `kubectl create configmap`/`secret generic` with `--from-literal`
- `configMapKeyRef` / `secretKeyRef` in `env`
</details>

<details>
<summary>Solution</summary>

```bash
kubectl create configmap app-cfg --from-literal=LOG_LEVEL=info -n app
kubectl create secret generic app-sec --from-literal=API_KEY=abc123 -n app
```

```yaml
    env:
    - name: LOG_LEVEL
      valueFrom:
        configMapKeyRef: { name: app-cfg, key: LOG_LEVEL }
    - name: API_KEY
      valueFrom:
        secretKeyRef: { name: app-sec, key: API_KEY }
```

```bash
kubectl exec api -n app -- sh -c 'echo "$LOG_LEVEL / $API_KEY"'
```
</details>

---

## Question 6 — CronJob

**Context**: Cluster `k8s-prod`, namespace `ops`. You need a task that runs every 5 minutes and prints the date.

**Task**: Create a CronJob named `clock` (image `busybox`) on a `*/5 * * * *` schedule, keeping at most 3 successful job histories.

<details>
<summary>Hints</summary>

- `kubectl create cronjob --schedule=...`
- `successfulJobsHistoryLimit` isn't settable via the create flag — edit after
</details>

<details>
<summary>Solution</summary>

```bash
kubectl create cronjob clock --image=busybox --schedule="*/5 * * * *" \
  -n ops -- sh -c 'date'

kubectl patch cronjob clock -n ops \
  -p '{"spec":{"successfulJobsHistoryLimit":3}}'

kubectl get cronjob clock -n ops
```
</details>

---

## Question 7 — DaemonSet on All Nodes Including Control Plane

**Context**: Cluster `k8s-prod`. A logging agent must run on **every** node, including the control plane node (which carries the default control-plane taint).

**Task**: Create a DaemonSet `logger` (image `busybox`, command `sleep infinity`) that schedules onto all nodes.

<details>
<summary>Hints</summary>

- DaemonSets don't tolerate arbitrary taints automatically
- Tolerate `node-role.kubernetes.io/control-plane`
</details>

<details>
<summary>Solution</summary>

```yaml
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: logger
spec:
  selector:
    matchLabels: { app: logger }
  template:
    metadata:
      labels: { app: logger }
    spec:
      tolerations:
      - key: node-role.kubernetes.io/control-plane
        operator: Exists
        effect: NoSchedule
      containers:
      - name: agent
        image: busybox
        command: ["sh", "-c", "sleep infinity"]
```

```bash
kubectl apply -f logger.yaml
kubectl get pods -l app=logger -o wide   # one per node, control plane included
```
</details>

---

## Question 8 — Fix a Flapping Pod

**Context**: Cluster `k8s-prod`. Pod `web` shows a climbing `RESTARTS` count. Its `livenessProbe` hits `/healthz` on port 8080, but the app actually serves health on port 80.

**Task**: Identify the misconfiguration and correct it.

<details>
<summary>Hints</summary>

- A failing liveness probe restarts the container
- `kubectl describe pod` shows the probe failures
</details>

<details>
<summary>Solution</summary>

```bash
kubectl describe pod web | grep -A3 -i liveness
# Liveness probe failed: connection refused on :8080
```

The liveness probe points at the wrong port. Edit the probe to port 80:

```bash
kubectl edit pod web    # or edit the Deployment template
# livenessProbe.httpGet.port: 80
```

Restarts stop once the probe succeeds. (Liveness fails → restart; if it were readiness, the pod would stay up but be pulled from Service endpoints instead.)
</details>

---

## Scoring Reference

| Question | Topic | Approximate Difficulty |
|----------|-------|------------------------|
| 1 | Rolling update + rollback | Easy |
| 2 | nodeSelector placement | Easy |
| 3 | Taint + toleration | Medium |
| 4 | Diagnose Pending pod | Medium |
| 5 | ConfigMap + Secret env | Easy |
| 6 | CronJob + history limit | Medium |
| 7 | DaemonSet tolerating control plane | Medium |
| 8 | Liveness vs readiness debugging | Medium |
