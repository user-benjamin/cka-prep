# Practice: kubelet Troubleshooting

**Objective**: Diagnose a `NotReady` node by working directly with the kubelet's systemd service — a skill EKS never exposes since AWS manages the kubelet for you (on Fargate) or restricts node OS access.

**Time**: ~15 minutes

**Prerequisites**: A running kind cluster. kind's node image runs systemd, so `systemctl`/`journalctl` work exactly as they would on the exam.

---

## Tasks

### 1. Confirm the baseline

```bash
kubectl get nodes
```

All nodes should show `Ready`.

### 2. Exec into a worker node and check kubelet status

```bash
docker exec -it cka-practice-worker bash
systemctl status kubelet
```

### 3. Stop the kubelet and observe the impact

```bash
systemctl stop kubelet
exit
```

From your host:

```bash
kubectl get nodes
# cka-practice-worker will flip to NotReady after the node-monitor-grace-period (~40s default)
```

### 4. Diagnose with journalctl

```bash
docker exec -it cka-practice-worker bash
journalctl -u kubelet -n 50 --no-pager
```

Since the kubelet is just stopped (not broken), logs will look clean — this confirms it's simply not running rather than crash-looping.

### 5. Restart it and confirm recovery

```bash
systemctl start kubelet
systemctl status kubelet
exit
```

```bash
kubectl get nodes    # back to Ready within ~10-20s
```

### 6. Now break the kubelet config instead of just stopping it

This simulates the more exam-realistic scenario: kubelet is running but misconfigured.

```bash
docker exec -it cka-practice-worker bash

# Back up the kubeconfig first
cp /etc/kubernetes/kubelet.conf /tmp/kubelet.conf.bak

# Corrupt the server address kubelet uses to reach the apiserver
sed -i 's/server:.*/server: https:\/\/127.0.0.1:1/' /etc/kubernetes/kubelet.conf

systemctl restart kubelet
```

### 7. Diagnose the failure

```bash
journalctl -u kubelet -f
# look for "connection refused" or dial tcp errors referencing the bad address
```

Press `Ctrl+C` to stop following.

### 8. Fix and verify

```bash
cp /tmp/kubelet.conf.bak /etc/kubernetes/kubelet.conf
systemctl restart kubelet
systemctl status kubelet
exit
```

```bash
kubectl get nodes    # cka-practice-worker back to Ready
```

---

## Verification Checklist

- [ ] Stopped kubelet and watched the node go `NotReady`
- [ ] Used `journalctl -u kubelet` to read kubelet logs directly (no `kubectl logs` — the kubelet isn't a pod)
- [ ] Restarted kubelet and confirmed the node recovered
- [ ] Corrupted `kubelet.conf` and diagnosed a connection error from logs
- [ ] Restored the config and confirmed recovery

---

## Exam Tips

- The kubelet is **not** a pod — you can't `kubectl logs` it. It's always a systemd (or init) service on the node itself: `systemctl status kubelet` / `journalctl -u kubelet`.
- Common kubelet failure causes worth recognizing fast: wrong `server:` address in `/etc/kubernetes/kubelet.conf`, missing/expired client cert, wrong `--container-runtime-endpoint`, or a bad `/var/lib/kubelet/config.yaml`.
- `systemctl status kubelet` gives you the last few log lines inline — often enough, jump to full `journalctl -u kubelet` only when you need more context.
- A `NotReady` node from a stopped kubelet looks different in `kubectl describe node` (stale `Ready` condition, old heartbeat timestamp) than a node that's `NotReady` due to CNI/network problems — check `kubectl describe node <name>` conditions section to tell them apart before you start digging into the kubelet itself.
