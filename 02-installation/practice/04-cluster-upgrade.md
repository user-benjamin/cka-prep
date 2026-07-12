# Practice: Cluster Upgrade Mechanics

**Objective**: Learn the upgrade tooling and the strict ordering/skew rules — the parts that are graded — using the real `kubeadm` binary inside the kind node.

**Time**: ~15 minutes

**Prerequisites**: A running kind cluster.

> **kind caveat**: kind node images don't ship an apt package repo, so you can't run a full `apt-get install kubeadm=<newer>` + `kubeadm upgrade apply` end-to-end here. This exercise drills the commands, ordering, and version-skew rules — which is what the exam actually tests — plus the read-only tooling you *can* run in kind. For a full live upgrade you'd use real/VM nodes (out of scope for this repo per the no-VMs approach).

---

## The rules (memorize before touching commands)

1. **Upgrade `kubeadm` first** — it's the tool that drives everything else.
2. **Control plane before workers.**
3. **One minor version at a time** — 1.32 → 1.33 → 1.34, never skip.
4. **kubelet may lag the apiserver by up to 3 minor versions, never lead it.**
5. `kubeadm upgrade apply` = control plane. `kubeadm upgrade node` = workers + secondary control planes.

---

## Tasks

### 1. Confirm current versions

```bash
kubectl get nodes
# all nodes on v1.33.1

docker exec -it cka-practice-control-plane bash
kubeadm version -o short      # v1.33.1
kubelet --version
kubectl version --client
```

### 2. Preview the images a target upgrade would pull

```bash
kubeadm config images list --kubernetes-version=v1.34.0
```

This is safe and read-only — it tells you exactly which component images an upgrade to that version would need, so you can pre-pull them.

### 3. Walk through the control plane upgrade sequence (study)

On a real control plane node the full sequence is:

```bash
# a. Upgrade the kubeadm binary to the target version
apt-mark unhold kubeadm
apt-get update && apt-get install -y kubeadm=1.34.0-*
apt-mark hold kubeadm

# b. Check the plan — kubeadm verifies skew and shows the upgrade
kubeadm upgrade plan

# c. Apply — upgrades apiserver/controller-manager/scheduler/etcd static pods
kubeadm upgrade apply v1.34.0

# d. Drain this node before touching its kubelet
kubectl drain cka-practice-control-plane --ignore-daemonsets

# e. Upgrade kubelet + kubectl, then restart the kubelet
apt-mark unhold kubelet kubectl
apt-get install -y kubelet=1.34.0-* kubectl=1.34.0-*
apt-mark hold kubelet kubectl
systemctl daemon-reload && systemctl restart kubelet

# f. Bring the node back
kubectl uncordon cka-practice-control-plane
```

### 4. Walk through the worker upgrade sequence (study)

On **each** worker, one at a time:

```bash
# a. Upgrade kubeadm on the worker
apt-get install -y kubeadm=1.34.0-*

# b. Upgrade the local kubelet config (NOT `upgrade apply`)
kubeadm upgrade node

# c. Drain from an admin context
kubectl drain cka-practice-worker --ignore-daemonsets --delete-emptydir-data

# d. Upgrade kubelet + kubectl on the worker, restart kubelet
apt-get install -y kubelet=1.34.0-* kubectl=1.34.0-*
systemctl daemon-reload && systemctl restart kubelet

# e. Uncordon
kubectl uncordon cka-practice-worker
```

### 5. What `kubeadm upgrade plan` checks (read-only in kind)

```bash
# In kind this reaches the apiserver but can't find a newer version to
# offer (no apt repo); the value is seeing the skew/health preflight output.
kubeadm upgrade plan 2>&1 | head -30
exit
```

### 6. Verify after an upgrade (on a real cluster)

```bash
kubectl get nodes          # all nodes show the new version
kubectl version            # server version updated
kubectl get pods -n kube-system   # control plane pods healthy
```

---

## Verification Checklist

- [ ] Can state the five upgrade rules from memory (kubeadm first, CP before workers, one minor at a time, kubelet skew ≤3 behind, apply vs node)
- [ ] Previewed target-version images with `kubeadm config images list --kubernetes-version=`
- [ ] Can recite the control plane sequence: kubeadm → plan → apply → drain → kubelet/kubectl → uncordon
- [ ] Know workers use `kubeadm upgrade node`, not `upgrade apply`
- [ ] Know to `systemctl daemon-reload && systemctl restart kubelet` after upgrading the kubelet package

---

## Exam Tips

- The two most common upgrade mistakes: (1) running `kubeadm upgrade apply` on a worker (it's control-plane only — workers use `kubeadm upgrade node`), and (2) forgetting to `drain` before upgrading a node's kubelet.
- Always upgrade the **kubeadm binary** before running any `kubeadm upgrade` subcommand — the tool must match the target version.
- `kubeadm upgrade plan` is a safe pre-flight that shows the skew check and the target version — run it before `apply` every time.
- Don't forget `systemctl daemon-reload` after the kubelet package upgrade, before `restart kubelet`.
- Node drain/uncordon mechanics live in [01-cluster-architecture/practice/05](../../01-cluster-architecture/practice/05-node-management.md).
