# Practice: Static Pod Manifest Recovery

**Objective**: Break a control plane component on purpose, then diagnose and fix it *without* `kubectl` — because once the apiserver is down, `kubectl` is useless and you're down to `crictl` + `journalctl` + reading YAML. This is the classic "cluster 3" style CKA scenario.

**Time**: ~20 minutes

**Prerequisites**: A running kind cluster (see [labs/01-multi-node-cluster-kind.md](../../01-cluster-architecture/labs/01-multi-node-cluster-kind.md)).

---

## Setup

Exec into the control plane container — do all work from here:

```bash
docker exec -it cka-practice-control-plane bash
```

## Scenario 1: Bad flag in the manifest

### 1. Confirm the cluster is healthy first

From a **second terminal** (outside the container), keep this running so you can watch the impact:

```bash
watch kubectl get pods -n kube-system
```

### 2. Break the apiserver manifest

Inside the container, edit the manifest and introduce a typo'd flag:

```bash
vi /etc/kubernetes/manifests/kube-apiserver.yaml
```

Change `--secure-port=6443` to `--secure-port=64430` (or any invalid value), save, and exit.

### 3. Watch it fail

Within a few seconds the apiserver pod starts crash-looping. Your `watch kubectl get pods` terminal will freeze or start erroring — **this is expected**: the apiserver itself is down, so `kubectl` (which talks to the apiserver) can't function either.

### 4. Diagnose using crictl instead of kubectl

Back in the container:

```bash
# List all containers, including stopped/crashed ones
crictl ps -a | grep apiserver

# Grab the container ID of the most recent (crashed) apiserver container
crictl logs <container-id>
```

The logs will show the flag parse error and exactly which flag is invalid.

### 5. Fix it

```bash
vi /etc/kubernetes/manifests/kube-apiserver.yaml
# revert --secure-port back to 6443
```

The kubelet watches `/etc/kubernetes/manifests/` and restarts the pod automatically on save — no need to delete/restart anything manually.

### 6. Confirm recovery

```bash
crictl ps | grep apiserver     # should show a fresh, running container
exit
kubectl get nodes              # kubectl works again
kubectl get pods -n kube-system
```

---

## Scenario 2: Wrong volume mount (cert path mismatch)

### 1. Break the etcd manifest

```bash
docker exec -it cka-practice-control-plane bash
vi /etc/kubernetes/manifests/etcd.yaml
```

Find the `--cert-file` flag and change its path slightly (e.g. add a typo like `/etc/kubernetes/pki/etcd/server.crtX`).

### 2. Diagnose

```bash
crictl ps -a | grep etcd
crictl logs <container-id>
```

Look for a "no such file or directory" or TLS-related error referencing the bad path.

### 3. Fix and verify

Revert the flag, save, then confirm:

```bash
crictl ps | grep etcd
exit
kubectl get pods -n kube-system
```

---

## Verification Checklist

- [ ] Reproduced an apiserver crash-loop from a bad static pod flag
- [ ] Diagnosed it using only `crictl ps -a` / `crictl logs` (not `kubectl`)
- [ ] Fixed it by editing the manifest and letting the kubelet auto-restart the pod
- [ ] Repeated the same flow for etcd with a bad cert path
- [ ] Comfortable reading `crictl logs` output to find the root cause line

---

## Exam Tips

- **`kubectl` is not your only tool.** If a question says "the apiserver is down" or "nodes show NotReady," and `kubectl` itself hangs or errors, you're expected to SSH/exec into the control plane and work with `crictl` and `journalctl` directly.
- Static pod manifests are watched by the kubelet (`--pod-manifest-path`, default `/etc/kubernetes/manifests/`) — any save triggers a restart. You never need `kubectl delete pod` for these.
- `crictl ps -a` shows **exited** containers too — that's how you find the crash-looping one to pull logs from. `crictl ps` alone only shows running ones.
- A moved-away-and-back manifest (`mv ... /tmp/ && mv /tmp/... back`) is a reliable way to force a static pod restart when the content itself hasn't changed but you still want a fresh container (e.g. after a cert renewal — see [certificate-management.md](../../01-cluster-architecture/practice/06-certificate-management.md)).
