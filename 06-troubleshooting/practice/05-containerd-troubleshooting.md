# Practice: containerd Troubleshooting

**Objective**: Get comfortable at the container-runtime layer — config file, service management, and restart behavior — since EKS-managed nodes hide this entirely from you.

**Time**: ~10 minutes

**Prerequisites**: A running kind cluster.

---

## Tasks

### 1. Exec into a worker node

```bash
docker exec -it cka-practice-worker bash
```

### 2. Check containerd's service status

```bash
systemctl status containerd
```

### 3. Look at its config

```bash
cat /etc/containerd/config.toml | head -40
```

Find:
- `sandbox_image` — the "pause" image used for every pod's network namespace
- The CRI plugin section (`[plugins."io.containerd.grpc.v1.cri"]`)

### 4. Confirm the CRI socket kubelet/crictl use

```bash
cat /etc/crictl.yaml
# runtime-endpoint: unix:///run/containerd/containerd.sock

ls -la /run/containerd/containerd.sock
```

### 5. Stop containerd and observe the blast radius

```bash
systemctl stop containerd
```

From your host:

```bash
kubectl get nodes
# cka-practice-worker eventually goes NotReady — the kubelet depends on
# the container runtime to report container status, so it can't function
# without it either
```

### 6. Diagnose

Back inside the container:

```bash
journalctl -u kubelet -n 20 --no-pager
# look for errors like "connection error" / "rpc error" referencing the
# containerd socket
crictl ps
# will fail outright: "connect: connection refused" — crictl needs a live
# containerd to talk to
```

### 7. Restart and verify

```bash
systemctl start containerd
systemctl status containerd
crictl ps        # works again immediately
exit
```

```bash
kubectl get nodes    # cka-practice-worker back to Ready
```

---

## Verification Checklist

- [ ] Located and read `/etc/containerd/config.toml`
- [ ] Confirmed the CRI socket path used by both kubelet and `crictl`
- [ ] Stopped containerd and watched the node go `NotReady`
- [ ] Diagnosed the failure via `journalctl -u kubelet` and a failing `crictl ps`
- [ ] Restarted containerd and confirmed full recovery

---

## Exam Tips

- The dependency chain is: **kubelet → CRI socket → containerd → runc**. A failure at any layer surfaces as the node going `NotReady`, so when you see that, don't assume it's the kubelet itself — check the runtime too.
- `crictl` failing with "connection refused" (rather than returning empty/partial results) is a strong signal the runtime process itself is down, not just misconfigured.
- On kubeadm/kind clusters the socket is always containerd's (`/run/containerd/containerd.sock`); some exam environments may use CRI-O instead (`/run/crio/crio.sock`) — check `/etc/crictl.yaml` or the kubelet's `--container-runtime-endpoint` flag rather than assuming.
