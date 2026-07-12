# Practice: CNI Plugin Installation

**Objective**: Understand why a freshly-initialized cluster is `NotReady` until a CNI is installed, inspect the CNI that's running, and (optionally) watch the `NotReady → Ready` transition on a purpose-built cluster.

**Time**: ~20 minutes

**Prerequisites**: A running kind cluster.

---

## Background

`kubeadm init` does **not** install pod networking. Until a CNI plugin is running, nodes report `NotReady` and CoreDNS stays `Pending` — because there's no pod network for them to attach to. Installing the CNI is a required, separate step in every kubeadm install. kind installs `kindnet` for you by default, which is why your cluster is already `Ready`.

---

## Part 1: Inspect the running CNI (on your existing cluster)

### 1. Confirm the CNI is a DaemonSet — one pod per node

```bash
kubectl get daemonset -n kube-system kindnet
kubectl get pods -n kube-system -l app=kindnet -o wide
```

You'll see one `kindnet-*` pod on each of the three nodes. A CNI runs as a DaemonSet precisely because every node needs the networking agent locally.

### 2. See the CNI config it drops on each node

```bash
docker exec -it cka-practice-control-plane bash
ls /etc/cni/net.d/
cat /etc/cni/net.d/*kindnet* 2>/dev/null || cat /etc/cni/net.d/*
exit
```

`/etc/cni/net.d/` is the standard location the kubelet reads CNI config from. On a real Calico/Flannel install, the CNI's DaemonSet writes its config here on each node.

### 3. Confirm CoreDNS depends on the CNI being up

```bash
kubectl get pods -n kube-system -l k8s-app=kube-dns
```

Both CoreDNS pods are `Running` because the CNI is healthy. On a fresh cluster with no CNI, these sit `Pending` — a reliable "the CNI isn't installed yet" signal.

---

## Part 2 (Optional): Watch the NotReady → Ready transition

To actually see what a pre-CNI cluster looks like, spin up a throwaway cluster with kind's default CNI disabled.

### 1. Create a cluster with no CNI

```bash
cat > /tmp/no-cni.yaml <<'EOF'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: no-cni
networking:
  disableDefaultCNI: true
  podSubnet: "10.244.0.0/16"
nodes:
- role: control-plane
EOF

kind create cluster --config /tmp/no-cni.yaml
```

### 2. Observe the NotReady state

```bash
kubectl --context kind-no-cni get nodes
# STATUS: NotReady

kubectl --context kind-no-cni get pods -n kube-system
# coredns pods: Pending
```

### 3. Install a CNI

Flannel expects the `10.244.0.0/16` pod CIDR we set above:

```bash
kubectl --context kind-no-cni apply -f \
  https://github.com/flannel-io/flannel/releases/latest/download/kube-flannel.yml
```

### 4. Watch it go Ready

```bash
watch kubectl --context kind-no-cni get nodes
# NotReady -> Ready within a minute

kubectl --context kind-no-cni get pods -n kube-system
# flannel DaemonSet Running, coredns now Running
```

### 5. Tear down the throwaway cluster

```bash
kind delete cluster --name no-cni
```

---

## Verification Checklist

- [ ] Confirmed the CNI runs as a DaemonSet, one pod per node
- [ ] Located the CNI config in `/etc/cni/net.d/`
- [ ] Understand that `NotReady` nodes + `Pending` CoreDNS = no CNI installed
- [ ] (Optional) Created a `disableDefaultCNI` cluster, saw `NotReady`, installed a CNI, watched it go `Ready`
- [ ] (Optional) Matched the CNI's pod CIDR to the cluster's `podSubnet`

---

## Exam Tips

- A brand-new kubeadm cluster is **always `NotReady` until you install a CNI** — if a question says "the node won't become Ready after init," installing/repairing the CNI is the first thing to check.
- The CNI's pod CIDR must match the cluster's `--pod-network-cidr` / `podSubnet` (e.g. Flannel ↔ 10.244.0.0/16). Mismatch = pods get no working network.
- CNI plugins install as a DaemonSet applied with `kubectl apply -f <url>` — memorize that it's a normal manifest apply, not a kubeadm step.
- `Pending` CoreDNS pods are the canonical symptom of a missing/broken CNI.
