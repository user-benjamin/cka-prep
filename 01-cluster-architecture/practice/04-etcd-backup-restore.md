# Practice: etcd Backup and Restore

**Objective**: Take a snapshot of etcd, verify it, then restore the cluster from that snapshot.

**Time**: ~20 minutes

**Why this matters**: etcd backup/restore is a common, high-value CKA exam task. Know the exact flags cold.

---

## Prerequisites

- Access to the control plane node (SSH)
- `etcdctl` installed (usually present on kubeadm clusters)
- Know where the etcd TLS certs live: `/etc/kubernetes/pki/etcd/`

---

## Part 1: Take a Snapshot

### 1. Confirm etcd is running and find its endpoint

```bash
kubectl describe pod etcd-<control-plane-node> -n kube-system | grep -E "listen-client|trusted-ca|cert-file|key-file"
```

Or look directly at the static pod manifest:
```bash
cat /etc/kubernetes/manifests/etcd.yaml | grep -E "listen-client|trusted-ca|cert-file|key-file"
```

Typical values:
- Endpoint: `https://127.0.0.1:2379`
- CA cert: `/etc/kubernetes/pki/etcd/ca.crt`
- Client cert: `/etc/kubernetes/pki/etcd/server.crt`
- Client key: `/etc/kubernetes/pki/etcd/server.key`

### 2. Take the snapshot

```bash
ETCDCTL_API=3 etcdctl snapshot save /opt/etcd-backup.db \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key
```

### 3. Verify the snapshot

```bash
ETCDCTL_API=3 etcdctl snapshot status /opt/etcd-backup.db --write-out=table
```

Output should show: hash, revision, total keys, total size.

---

## Part 2: Restore from Snapshot

> Restoring replaces etcd's data directory. The static pod must be updated to point to the new directory.

### 1. Restore to a new data directory

```bash
ETCDCTL_API=3 etcdctl snapshot restore /opt/etcd-backup.db \
  --data-dir=/var/lib/etcd-restore
```

### 2. Update the etcd static pod manifest

Edit the manifest to point to the restored data directory:

```bash
vi /etc/kubernetes/manifests/etcd.yaml
```

Find the `--data-dir` flag and the `hostPath` volume mount — update both:

```yaml
# In spec.containers[0].command:
- --data-dir=/var/lib/etcd-restore    # was /var/lib/etcd

# In spec.volumes (the etcd-data volume):
hostPath:
  path: /var/lib/etcd-restore         # was /var/lib/etcd
  type: DirectoryOrCreate
```

> The kubelet watches `/etc/kubernetes/manifests/` and will restart the etcd pod automatically when the file changes.

### 3. Wait for etcd to restart

```bash
# Watch the etcd pod restart
watch kubectl get pod etcd-<control-plane-node> -n kube-system

# Or check directly via crictl on the control plane node
crictl ps | grep etcd
```

### 4. Verify the cluster is healthy

```bash
kubectl get nodes
kubectl get pods -n kube-system
```

---

## Verification Checklist

- [ ] Snapshot taken with correct cert flags and saved to expected path
- [ ] `snapshot status` confirms snapshot is valid
- [ ] Restore creates a new data directory
- [ ] etcd static pod manifest updated for both `--data-dir` and the volume `hostPath`
- [ ] Cluster returns to healthy state after restart

---

## Exam Tips

- **Memorize the flag set**: `--endpoints`, `--cacert`, `--cert`, `--key`. Getting one wrong means the command silently fails or errors — verify with `snapshot status`.
- The exam will tell you where to save the backup (e.g., `/opt/etcd-backup.db`). Use that exact path.
- After restore, check **two** places in the manifest: the `--data-dir` flag in `command` AND the `hostPath` in `volumes`. Missing the volume mount is the #1 mistake.
- `ETCDCTL_API=3` must be set — etcdctl defaults to v2 API without it.
