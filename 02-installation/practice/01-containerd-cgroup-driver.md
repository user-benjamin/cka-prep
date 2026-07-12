# Practice: containerd and the cgroup Driver

**Objective**: Inspect the container runtime configuration that `kubeadm` depends on, and understand the #1 install-time failure — a cgroup driver mismatch between the kubelet and containerd.

**Time**: ~15 minutes

**Prerequisites**: A running kind cluster (see [01-cluster-architecture/labs/01](../../01-cluster-architecture/labs/01-multi-node-cluster-kind.md)).

---

## Background

For a node to run pods, the **kubelet** and the **container runtime** (containerd) must agree on which cgroup driver manages resource limits. On modern systemd-based distros that driver is `systemd`. If they disagree — one on `systemd`, one on `cgroupfs` — the kubelet and pods flap with `failed to get cgroup stats` errors. `kubeadm` sets both to `systemd` by default now, but the exam can hand you a mismatched node to fix.

---

## Tasks

### 1. Confirm the kubelet's cgroup driver

From your host:

```bash
kubectl get cm -n kube-system kubelet-config -o yaml | grep cgroupDriver
# cgroupDriver: systemd
```

This ConfigMap is the cluster-wide kubelet config kubeadm wrote at init time.

### 2. Confirm containerd's cgroup driver

Exec into a node and read the containerd config:

```bash
docker exec -it cka-practice-control-plane bash
grep -i SystemdCgroup /etc/containerd/config.toml
# SystemdCgroup = true
```

`SystemdCgroup = true` is containerd's equivalent of the kubelet's `cgroupDriver: systemd`. **These two must match.**

### 3. Find the sandbox (pause) image

Still inside the container:

```bash
grep sandbox_image /etc/containerd/config.toml
# sandbox_image = "registry.k8s.io/pause:3.10"
```

Every pod gets a `pause` container that holds its network namespace open. If this image can't be pulled, *no* pod can start — a subtle install failure worth recognizing.

### 4. Confirm the CRI socket everything agrees on

```bash
cat /etc/crictl.yaml
# runtime-endpoint: unix:///run/containerd/containerd.sock

ls -la /run/containerd/containerd.sock
```

This is the socket the kubelet's `--container-runtime-endpoint` and `crictl` both use.

### 5. See what a full containerd config looks like

kind ships a trimmed config. On a real kubeadm node you'd generate the default with:

```bash
containerd config default > /etc/containerd/config.toml
# then set SystemdCgroup = true and restart:
# systemctl restart containerd
```

Look at the CRI plugin section that holds both settings you inspected:

```bash
grep -n -A2 "SystemdCgroup\|sandbox_image" /etc/containerd/config.toml
```

### 6. (Read-only) How a mismatch would present

You don't need to actually break this — recognize the symptom. If containerd were set to `SystemdCgroup = false` while the kubelet used `systemd`, you'd see in `journalctl -u kubelet`:

```
failed to get cgroup stats for "/kubepods/...": ... cgroup deleted
```

and pods stuck in `ContainerCreating` / flapping. The fix is to make them match and `systemctl restart containerd && systemctl restart kubelet`.

```bash
exit
```

---

## Verification Checklist

- [ ] Read the kubelet cgroup driver from the `kubelet-config` ConfigMap (`systemd`)
- [ ] Read containerd's `SystemdCgroup = true` from `/etc/containerd/config.toml`
- [ ] Confirmed the two match
- [ ] Located the `sandbox_image` (pause) and the CRI socket path
- [ ] Know the command to regenerate a default containerd config and where to flip the cgroup driver

---

## Exam Tips

- **kubelet and runtime cgroup drivers must match** — this is the most-tested install gotcha. Kubelet: `cgroupDriver` in its config. containerd: `SystemdCgroup` in `/etc/containerd/config.toml`.
- After editing `/etc/containerd/config.toml`, you must `systemctl restart containerd` — it doesn't hot-reload.
- `containerd config default` regenerates a fresh config; the *only* line you typically change afterward is `SystemdCgroup = true`.
- If pods won't start and `journalctl -u kubelet` mentions cgroups, suspect this before anything else. Related runtime troubleshooting: [06-troubleshooting/practice/05](../../06-troubleshooting/practice/05-containerd-troubleshooting.md).
