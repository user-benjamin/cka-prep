# Practice: Multi-Container Pods, Init Containers, and Probes

**Objective**: Build robust, self-healing pods — init containers for ordered setup, sidecars that share the pod, and liveness/readiness/startup probes that drive restarts and Service membership.

**Time**: ~20 minutes

**Prerequisites**: A running kind cluster.

---

## Setup

```bash
kubectl create namespace pod-lab
kubectl config set-context --current --namespace=pod-lab
```

---

## Tasks

### 1. Init container — run setup before the app

```yaml
# init-pod.yaml
apiVersion: v1
kind: Pod
metadata:
  name: init-demo
spec:
  initContainers:
  - name: wait-for-it
    image: busybox
    command: ["sh", "-c", "echo initializing; sleep 5; echo ready"]
  containers:
  - name: app
    image: nginx
```

```bash
kubectl apply -f init-pod.yaml
kubectl get pod init-demo -w
# STATUS: Init:0/1 -> PodInitializing -> Running
kubectl logs init-demo -c wait-for-it
```

Init containers run **to completion, in order**, before any app container starts. If one fails, the pod restarts it (per `restartPolicy`) and the app never starts.

### 2. Multi-container pod sharing a volume

```yaml
# sidecar-pod.yaml
apiVersion: v1
kind: Pod
metadata:
  name: shared
spec:
  volumes:
  - name: data
    emptyDir: {}
  containers:
  - name: writer
    image: busybox
    command: ["sh", "-c", "while true; do date >> /data/log.txt; sleep 2; done"]
    volumeMounts:
    - { name: data, mountPath: /data }
  - name: reader
    image: busybox
    command: ["sh", "-c", "sleep 3600"]
    volumeMounts:
    - { name: data, mountPath: /data }
```

```bash
kubectl apply -f sidecar-pod.yaml
kubectl exec shared -c reader -- tail -3 /data/log.txt   # sees writer's output
```

Both containers share the pod's network (same localhost) and the `emptyDir` volume — the basis of the sidecar pattern.

### 3. Native sidecar (init container with restartPolicy: Always)

The modern sidecar is an init container that keeps running:

```yaml
  initContainers:
  - name: log-shipper
    image: busybox
    restartPolicy: Always            # <- makes it a sidecar; starts before app, runs alongside
    command: ["sh", "-c", "sleep infinity"]
```

Unlike a plain extra container, a native sidecar is guaranteed to start **before** the main app containers and shut down after them.

### 4. Liveness probe — restart an unhealthy container

```yaml
# liveness.yaml
apiVersion: v1
kind: Pod
metadata:
  name: liveness
spec:
  containers:
  - name: app
    image: busybox
    command: ["sh", "-c", "touch /tmp/healthy; sleep 30; rm /tmp/healthy; sleep 600"]
    livenessProbe:
      exec:
        command: ["cat", "/tmp/healthy"]
      initialDelaySeconds: 5
      periodSeconds: 5
      failureThreshold: 3
```

```bash
kubectl apply -f liveness.yaml
kubectl get pod liveness -w
# after ~30s the file is gone, probe fails 3x, RESTARTS increments
kubectl describe pod liveness | grep -A3 "Liveness\|Killing"
```

### 5. Readiness probe — gate Service traffic

```yaml
    readinessProbe:
      httpGet:
        path: /
        port: 80
      initialDelaySeconds: 3
      periodSeconds: 5
```

A failing readiness probe removes the pod from its Service's endpoints **without** restarting it — the pod stays `Running` but `READY 0/1`. Confirm the endpoints effect:

```bash
# with an nginx pod behind a service, a failing readiness probe drops it here:
kubectl get endpoints <svc>          # pod IP disappears while not ready
```

### 6. Startup probe — protect slow starters

```yaml
    startupProbe:
      httpGet:
        path: /
        port: 80
      failureThreshold: 30
      periodSeconds: 10        # allows up to 300s to start before liveness kicks in
```

While a startup probe is running, liveness/readiness are disabled — so a slow-booting app isn't killed prematurely.

### 7. Clean up

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace pod-lab
```

---

## Verification Checklist

- [ ] Ran an init container and watched `Init:0/1 → Running`
- [ ] Shared an `emptyDir` between two containers in one pod
- [ ] Know the native sidecar form (init container + `restartPolicy: Always`)
- [ ] Saw a failing liveness probe increment `RESTARTS`
- [ ] Understand readiness gates Service endpoints without restarting
- [ ] Know startup probes suppress liveness/readiness during slow boot

---

## Exam Tips

- **Liveness** restarts a container; **readiness** removes it from Service endpoints; **startup** guards slow starts. Mixing up liveness vs readiness is a classic trap — "not receiving traffic but not restarting" = readiness.
- Probe types: `exec` (command exit 0), `httpGet` (2xx/3xx), `tcpSocket` (port open). Tune with `initialDelaySeconds`, `periodSeconds`, `failureThreshold`.
- Init containers are ideal for "wait until dependency X is up" or one-time setup; they must **complete** before the app runs.
- `kubectl describe pod` shows probe failures and `Killing`/`Started` events — your first stop when a pod is flapping (`RESTARTS` climbing) or stuck `0/1` Ready.
- Cross-reference CrashLoopBackOff triage in [06-troubleshooting/notes.md](../../06-troubleshooting/notes.md).
