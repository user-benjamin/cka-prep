# Practice: kubeadm Config and Images

**Objective**: Read the configuration `kubeadm` used to build the cluster, generate a default config for a fresh install, and work with the control plane image set.

**Time**: ~15 minutes

**Prerequisites**: A running kind cluster.

---

## Background

`kubeadm init` records exactly how it built the cluster in the `kubeadm-config` ConfigMap. Being able to read it (and generate a fresh default config) is how you answer "what pod CIDR / service CIDR / k8s version is this cluster on?" and how you'd reproduce or repair an install.

---

## Tasks

### 1. Read the config kubeadm used to build this cluster

```bash
kubectl get cm -n kube-system kubeadm-config -o yaml
```

Focus on the `ClusterConfiguration` block. On our cluster it shows:

```yaml
kubernetesVersion: v1.33.1
clusterName: cka-practice
controlPlaneEndpoint: cka-practice-control-plane:6443
networking:
  dnsDomain: cluster.local
  podSubnet: 10.244.0.0/16
  serviceSubnet: 10.96.0.0/16
imageRepository: registry.k8s.io
etcd:
  local:
    dataDir: /var/lib/etcd
```

Note the three networking values — you'll need `podSubnet` to match your CNI, and `serviceSubnet` is what the apiserver's `--service-cluster-ip-range` is set from.

### 2. Generate a default init config for a fresh install

Exec into the control plane and print the defaults kubeadm would use:

```bash
docker exec -it cka-practice-control-plane bash

kubeadm config print init-defaults
```

This is the template you'd customize (into a `kubeadm-config.yaml`) and pass to `kubeadm init --config kubeadm-config.yaml` for a repeatable install. Compare its fields to the live `kubeadm-config` ConfigMap from step 1.

### 3. List the images this cluster version needs

```bash
kubeadm config images list
```

Output (our cluster):

```
registry.k8s.io/kube-apiserver:v1.33.x
registry.k8s.io/kube-controller-manager:v1.33.x
registry.k8s.io/kube-scheduler:v1.33.x
registry.k8s.io/kube-proxy:v1.33.x
registry.k8s.io/coredns/coredns:v1.12.0
registry.k8s.io/pause:3.10
registry.k8s.io/etcd:3.5.21-0
```

These are the seven images every kubeadm control plane pulls. On a real install you'd pre-pull them with `kubeadm config images pull` to fail fast on registry/network problems before `init` runs.

### 4. Cross-check against what's actually present

```bash
crictl images | grep registry.k8s.io
```

Compare the tags here to the `images list` output — they should line up for the components that run as static pods (apiserver, controller-manager, scheduler, etcd, coredns, pause).

### 5. See the images list for a *different* version

`kubeadm config images list` takes a version override — useful when planning an upgrade to know what will be pulled:

```bash
kubeadm config images list --kubernetes-version=v1.34.0
```

```bash
exit
```

---

## Verification Checklist

- [ ] Read `podSubnet`, `serviceSubnet`, `dnsDomain`, and `kubernetesVersion` from the `kubeadm-config` ConfigMap
- [ ] Generated a default config with `kubeadm config print init-defaults`
- [ ] Listed the seven control plane images with `kubeadm config images list`
- [ ] Cross-checked against `crictl images`
- [ ] Know how to preview images for a target upgrade version

---

## Exam Tips

- `kubectl get cm -n kube-system kubeadm-config -o yaml` is the fastest way to answer any "what CIDR / version / endpoint is this cluster?" question — it's the source of truth kubeadm recorded.
- `kubeadm config print init-defaults` → edit → `kubeadm init --config <file>` is the repeatable-install pattern (vs. long `--flag` lists).
- `podSubnet` in the config **must** match your CNI's expected range (10.244.0.0/16 for Flannel/kindnet). A mismatch is a silent networking failure.
- `kubeadm config images pull` before `init` turns a mid-init registry failure into an obvious up-front one.
