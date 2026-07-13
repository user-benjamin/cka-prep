# Troubleshooting

## Learning Objectives

- Triage a broken cluster fast: decide whether the app, the Service/DNS layer, a node, or the control plane is at fault
- Debug pod failures (CrashLoopBackOff, ImagePullBackOff, Pending, OOMKilled) from events and logs
- Recover `NotReady` nodes by working with the kubelet and container runtime directly
- Diagnose control plane failures when `kubectl` itself is down (`crictl`, `journalctl`, static pod manifests)
- Monitor cluster and application resource usage (`metrics-server`, `kubectl top`)
- Manage and evaluate container output streams

> **This domain is 30% of the exam — the single biggest chunk.** It rewards *method* over memorization: every question is "something is broken — find it, fix it, prove it's fixed." All the practice files here run on the kind cluster, including the ones that break it on purpose. On the exam you `ssh node01` to reach a node; here the equivalent is `docker exec -it cka-practice-worker bash`.

## Triage: Decide Which Layer Is Broken

Work top-down; each check routes you to a section below.

1. **One app misbehaving?** `kubectl get pods -o wide` — bad status → [Application Failures](#application-failures).
2. **Pods Running but unreachable?** → [Services & Networking](#services--networking).
3. **A node down?** `kubectl get nodes` shows `NotReady` → [Node Failures](#node-failures).
4. **`kubectl` itself failing?** Connection refused/timeout to `:6443` → [Control Plane Failures](#control-plane-failures).

`kubectl get events -A --sort-by=.metadata.creationTimestamp` is the fastest "what just happened" view — recent events at the bottom.

## Application Failures

| Status | Meaning | First move |
|--------|---------|-----------|
| `Pending` | Scheduler can't place it (or scheduler is down) | `kubectl describe pod` → Events |
| `ImagePullBackOff` / `ErrImagePull` | Image name/tag typo, private registry, no `imagePullSecrets` | `kubectl describe pod` → Events |
| `CrashLoopBackOff` | Container starts then exits; kubelet backs off between restarts | `kubectl logs <pod> --previous` |
| `OOMKilled` (in last state) | Exceeded its **memory** limit | `kubectl describe pod` → Last State |
| `CreateContainerConfigError` | References a missing ConfigMap/Secret | `kubectl describe pod` → Events |
| `Running` but not `Ready` | Failing **readiness** probe → removed from Service endpoints | `kubectl describe pod` → probe events |

Key distinctions to reason with:

- **`--previous` is the CrashLoop command.** The current container may have no logs yet; the *previous* instance holds the crash reason: `kubectl logs <pod> --previous`.
- **Pending** is a *scheduling* problem: `describe` Events show `FailedScheduling` with the exact reason — `Insufficient cpu/memory` (requests don't fit any node's allocatable), `untolerated taint`, or unmatched `nodeSelector`/affinity. No events at all? The scheduler itself may be down — see [practice/04](./practice/04-manual-scheduling.md).
- **Liveness probe failing** → container restarts (looks like CrashLoop). **Readiness probe failing** → pod stays up but drops out of endpoints (looks like a networking problem). Check `Restart Count` and probe config in `describe` to tell them apart.
- **OOMKilled** vs CPU: exceeding a memory limit kills the container; exceeding a CPU limit only throttles it.

## Node Failures

The `NotReady` flow — drilled in [practice/02](./practice/02-kubelet-troubleshooting.md) and [practice/05](./practice/05-containerd-troubleshooting.md):

```bash
kubectl get nodes                          # which node, how long
kubectl describe node <node>               # Conditions table + recent events
# then get onto the node (exam: ssh <node>; kind: docker exec -it <node> bash)
systemctl status kubelet                   # running? crash-looping?
journalctl -u kubelet -n 100 --no-pager    # WHY it's failing
systemctl status containerd                # runtime healthy?
```

Common kubelet failure causes, and where they show in `journalctl`:

| Cause | Signature |
|-------|-----------|
| kubelet simply stopped/not enabled | clean logs, `inactive (dead)` status — just `systemctl start kubelet` |
| Wrong path in service drop-in (e.g. bad `--config` or kubeconfig path) | `failed to load Kubelet config file` / `no such file or directory` |
| Broken `/var/lib/kubelet/config.yaml` | YAML parse errors at startup |
| Wrong apiserver address/port in `/etc/kubernetes/kubelet.conf` | `dial tcp ...: connect: connection refused` (node stays NotReady, kubelet runs) |
| Expired/bad client certs | `x509: certificate` errors |
| containerd down | `failed to get CRI status`, `connection refused` on the CRI socket |
| Swap enabled | kubelet refuses to start (`running with swap on is not supported`) |

After any fix: `systemctl daemon-reload && systemctl restart kubelet`, then confirm the node flips back to `Ready` (takes ~10–40s).

## Control Plane Failures

When the apiserver is down, `kubectl` is useless — you work at the runtime layer. Drilled hard in [practice/01](./practice/01-static-pod-manifest-recovery.md) and [practice/03](./practice/03-crictl-deep-dive.md).

- Control plane components are **static pods**: the kubelet runs them straight from `/etc/kubernetes/manifests/`. A typo'd flag there = the component crash-loops and no `kubectl delete` can help; **fix the file** and the kubelet restarts it.
- Your toolkit on the control plane node:

```bash
crictl ps -a                        # all containers incl. exited — is kube-apiserver running?
crictl logs <container-id>          # the component's own crash output
journalctl -u kubelet | grep -i apiserver   # kubelet complaining about the static pod
ls /etc/kubernetes/manifests/       # all four files present? (etcd, apiserver, cm, scheduler)
```

- Symptom → component mapping:
  - `kubectl` connection refused → **kube-apiserver** (or etcd, which the apiserver needs — check `crictl ps` for both).
  - Pods stuck `Pending` with *no events* → **kube-scheduler** (see [practice/04](./practice/04-manual-scheduling.md); `spec.nodeName` bypasses it manually).
  - Deployments not creating pods, nodes not being marked NotReady → **kube-controller-manager**.
- `kubectl get componentstatuses` is deprecated — instead check `kubectl get pods -n kube-system` and `kubectl get --raw='/readyz?verbose'`.

## Services & Networking

Full debugging flow lives in [04-services-networking/notes.md](../04-services-networking/notes.md#debugging-flow-memorize) — the short version:

1. `kubectl get endpoints <svc>` — **empty endpoints = selector mismatch or pods not Ready.** This is the #1 cause.
2. Wrong `targetPort` is the #2 cause — endpoints exist but connections fail.
3. DNS: `kubectl run -it --rm dns --image=busybox:1.28 --restart=Never -- nslookup <svc>.<ns>`.
4. CoreDNS itself: `kubectl -n kube-system get deploy coredns` (scaled to 0? crash-looping?), `kubectl -n kube-system logs -l k8s-app=kube-dns`. Recover with `kubectl -n kube-system rollout restart deploy coredns`.
5. NetworkPolicy denying traffic? `kubectl get netpol -A`.
6. kube-proxy: `kubectl -n kube-system get pods -l k8s-app=kube-proxy` — if it's broken, Service VIPs don't work but pod-to-pod IPs still do (that asymmetry is the tell).

## Monitoring Resource Usage

`kubectl top` requires **metrics-server**, which is not installed by default (install on kind, including the `--kubelet-insecure-tls` caveat, is covered in [03-workloads-scheduling/practice/08](../03-workloads-scheduling/practice/08-hpa-autoscaling.md)).

```bash
kubectl top nodes
kubectl top pods -A --sort-by=cpu            # or --sort-by=memory
kubectl top pods -n <ns> --containers        # per-container breakdown
```

Classic exam task: "find the pod consuming the most CPU matching label X and write its name to a file" — that's `kubectl top pods -l <label> --sort-by=cpu --no-headers | head -1`.

## Container Output Streams (logs)

Containers should log to **stdout/stderr**; the runtime writes those streams to disk on the node and `kubectl logs` reads them back through the kubelet.

```bash
kubectl logs <pod>                        # current container instance
kubectl logs <pod> --previous             # previous instance (crashed one)
kubectl logs <pod> -c <container>         # specific container in multi-container pod
kubectl logs <pod> --all-containers
kubectl logs deploy/<name>                # a pod from a workload
kubectl logs <pod> -f --tail=50 --since=1h
kubectl logs <pod> > /opt/answer.txt      # exam: redirect answers to files
```

When the apiserver is down, go to the node: `crictl logs <container-id>`, or the raw files in `/var/log/containers/` (symlinks into `/var/log/pods/`). The kubelet and containerd are **systemd services, not pods** — their logs are in `journalctl -u kubelet` / `journalctl -u containerd`, never in `kubectl logs`.

## Commands

```bash
# Events — first look at any incident
kubectl get events -A --sort-by=.metadata.creationTimestamp
kubectl get events --field-selector involvedObject.name=<pod>,reason=FailedScheduling

# Pods
kubectl describe pod <pod>
kubectl logs <pod> --previous
kubectl get pod <pod> -o yaml | grep -A5 state:      # last state / exit codes

# Nodes (on the node itself)
systemctl status kubelet containerd
journalctl -u kubelet -n 100 --no-pager
systemctl daemon-reload && systemctl restart kubelet

# Control plane (apiserver down)
crictl ps -a
crictl logs <container-id>
ls /etc/kubernetes/manifests/

# API health
kubectl get --raw='/readyz?verbose'

# Resource usage (needs metrics-server)
kubectl top nodes
kubectl top pods -A --sort-by=cpu
```

Test yourself: [example-questions/questions.md](./example-questions/questions.md).

## Notes

*Add your notes here as you study this domain*
