# Practice: crictl Deep Dive

**Objective**: Get fluent with `crictl` — your only window into container state when the apiserver is unreachable and `kubectl` can't help you.

**Time**: ~15 minutes

**Prerequisites**: A running kind cluster.

---

## Tasks

### 1. Exec into the control plane container

```bash
docker exec -it cka-practice-control-plane bash
```

### 2. List pods and containers at the CRI level

```bash
# Pods, as the container runtime sees them (not kubectl's view)
crictl pods

# All containers, including stopped ones
crictl ps -a

# Just running containers
crictl ps
```

Compare this to `kubectl get pods -n kube-system` (from outside the container) — same information, different lens. `crictl` talks straight to containerd; `kubectl` talks to the apiserver, which talks to etcd. When the apiserver is broken, only `crictl`'s view is available.

### 3. Inspect a specific container

```bash
# Grab an apiserver container ID
crictl ps | grep apiserver

crictl inspect <container-id> | less
```

Look for:
- `state` — running, exited, etc.
- `image` — confirm the exact image/tag in use
- Mounted volumes and env vars — same info you'd get from `kubectl describe pod`, but read from the runtime directly

### 4. Pull logs

```bash
crictl logs <container-id>

# Follow, like kubectl logs -f
crictl logs -f <container-id>

# Last N lines
crictl logs --tail=20 <container-id>
```

### 5. Inspect images

```bash
crictl images
crictl imagepull <image>          # manually pull an image
```

Useful when diagnosing `ImagePullBackOff` from the node side rather than via events.

### 6. Inspect pod sandboxes

Every pod gets a "pause" sandbox container that owns its network namespace:

```bash
crictl pods --state ready
crictl inspectp <pod-sandbox-id>
```

### 7. Check runtime info and stats

```bash
crictl info                        # containerd version, runtime config
crictl stats                       # live CPU/mem per container, like `docker stats`
```

### 8. Execute a command inside a container via crictl (no kubectl needed)

```bash
crictl exec -it <container-id> sh
exit
```

### 9. Exit

```bash
exit
```

---

## Verification Checklist

- [ ] Listed pods/containers with `crictl pods` and `crictl ps -a`
- [ ] Pulled logs from a specific container by ID with `crictl logs`
- [ ] Used `crictl inspect` to read a container's state, image, and mounts
- [ ] Listed and pulled images with `crictl images` / `crictl imagepull`
- [ ] Used `crictl exec` to get a shell in a container without `kubectl`

---

## Exam Tips

- `crictl` needs to know which runtime socket to talk to. On kubeadm/kind clusters this is pre-configured (`/etc/crictl.yaml` points at containerd's socket) — if it isn't, pass `--runtime-endpoint unix:///run/containerd/containerd.sock` explicitly.
- Container IDs from `crictl` are **not** the same as pod names — always `crictl ps -a | grep <component>` first to find the ID you need.
- `crictl ps -a` is the single most useful troubleshooting command when `kubectl` is unusable: it shows crashed containers that `crictl ps` (running-only) would hide.
- Don't confuse `crictl` (Kubernetes CRI-level: pods, sandboxes) with `ctr` (containerd's own low-level client, no pod concept) — the exam expects `crictl` for anything Kubernetes-related.
