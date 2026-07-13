# Installation

## Learning Objectives

- Understand different installation methods and when each applies
- Install and configure the container runtime (containerd) correctly
- Bootstrap a cluster with `kubeadm init` and join nodes with `kubeadm join`
- Install a CNI plugin and understand why the cluster isn't `Ready` without one
- Perform a version-skew-safe cluster upgrade
- Use Helm and Kustomize to install cluster components

> **kind caveat**: kind runs `kubeadm init`/`join` *internally* — you never invoke them yourself. So the init/join *ceremony* below is study-only in this repo (see the walkthrough section). Everything else — containerd config, the cgroup driver gotcha, `kubeadm config` inspection, image pulling, CNI, and upgrades — you can practice hands-on inside the kind nodes. The exercises in [practice/](./practice/) do exactly that.

## Installation Methods

### kubeadm
- Official bootstrap tool; creates a minimum viable cluster
- Works across platforms; **this is what the CKA exam uses**
- You manage the control plane yourself (unlike managed services)

### Managed Services
- GKE / EKS / AKS — the cloud provider runs the control plane for you
- You never run `kubeadm init`, touch etcd, or manage control plane certs
- **This is the CKA blind spot for anyone who only uses managed k8s at work** — the exam expects you to operate the control plane directly

### Other Tools
- kops, kubespray, RKE — higher-level provisioners, not tested on CKA

## Prerequisites (before `kubeadm init`)

The exam usually hands you nodes with most of this done, but know what has to be true:

| Requirement | Why | Command |
|-------------|-----|---------|
| Swap disabled | kubelet refuses to start with swap on (default) | `swapoff -a` + remove from `/etc/fstab` |
| Container runtime installed & running | kubelet needs a CRI endpoint | `systemctl status containerd` |
| **Matching cgroup drivers** | kubelet and runtime must agree — `systemd` on modern distros | see [practice/01](./practice/01-containerd-cgroup-driver.md) |
| Kernel modules `overlay`, `br_netfilter` | required for container networking | `modprobe overlay br_netfilter` |
| `net.bridge.bridge-nf-call-iptables=1`, `net.ipv4.ip_forward=1` | so iptables sees bridged traffic and nodes route pod traffic | `sysctl` / `/etc/sysctl.d/` |
| `kubeadm`, `kubelet`, `kubectl` installed | the tools themselves | held at pinned versions via apt |

### The cgroup driver gotcha

The single most common install failure. Both the kubelet **and** containerd must use the same cgroup driver. On modern systemd distros that's `systemd` (not the legacy `cgroupfs`).

- Kubelet side: `cgroupDriver: systemd` in its config (kubeadm sets this by default now).
- containerd side: `SystemdCgroup = true` in `/etc/containerd/config.toml`.

On our kind cluster both are already correct (`cgroupDriver: systemd`, `SystemdCgroup = true`). A mismatch shows up as pods/kubelet flapping and `failed to get cgroup stats` errors. Drilled in [practice/01](./practice/01-containerd-cgroup-driver.md).

## The `kubeadm init` / `join` Ceremony (study walkthrough)

> Study-only in kind — but this is the headline installation task on the exam, so know the flow cold.

### 1. Pre-pull images (optional but fast-fails on registry issues)

```bash
kubeadm config images list      # what versions will be pulled
kubeadm config images pull      # pull them ahead of time
```

On our cluster `kubeadm config images list` returns the `registry.k8s.io/*` set: `kube-apiserver`, `kube-controller-manager`, `kube-scheduler`, `kube-proxy`, `coredns`, `pause:3.10`, `etcd`.

### 2. Initialize the control plane

```bash
kubeadm init \
  --pod-network-cidr=10.244.0.0/16 \
  --apiserver-advertise-address=<control-plane-ip> \
  --kubernetes-version=v1.33.1
```

`--pod-network-cidr` must match what your CNI expects (10.244.0.0/16 is the Flannel/kindnet default). What `init` does, in phases:
1. Runs preflight checks (swap, runtime, ports, cgroup driver).
2. Generates the CA and all certs in `/etc/kubernetes/pki/` (see [01-cluster-architecture notes](../01-cluster-architecture/notes.md)).
3. Writes the static pod manifests to `/etc/kubernetes/manifests/` — the kubelet starts etcd + control plane from these.
4. Writes the `.conf` kubeconfigs (`admin.conf`, `kubelet.conf`, etc.).
5. Bootstraps the `kubeadm-config` and `kubelet-config` ConfigMaps into `kube-system`.
6. Prints the `kubeadm join` command with a token + discovery hash.

> You can run individual phases with `kubeadm init phase <name>` — useful for repair/regeneration (e.g. `kubeadm init phase upload-certs`).

### 3. Set up kubectl access

```bash
mkdir -p $HOME/.kube
cp -i /etc/kubernetes/admin.conf $HOME/.kube/config
chown $(id -u):$(id -g) $HOME/.kube/config
```

### 4. Install a CNI (cluster stays `NotReady` until you do)

```bash
kubectl apply -f <cni-manifest>     # Flannel, Calico, etc.
```

Until the CNI is up, nodes report `NotReady` and CoreDNS pods stay `Pending`. See [practice/03](./practice/03-cni-install.md).

### 5. Join worker nodes

On each worker, run the command `init` printed:

```bash
kubeadm join <control-plane>:6443 \
  --token <token> \
  --discovery-token-ca-cert-hash sha256:<hash>
```

Lost the command? Regenerate it from the control plane:

```bash
kubeadm token create --print-join-command
```

(Full token/hash mechanics: [01-cluster-architecture/practice/07](../01-cluster-architecture/practice/07-kubeadm-tokens-join.md).)

## Cluster Upgrades

Order matters and version skew rules are strict. **Control plane first, one minor version at a time**, then workers.

### Version skew rules (know these)
- kubelet may be **up to 3 minor versions older** than the apiserver, never newer.
- You cannot skip minor versions: 1.32 → 1.33 → 1.34, not 1.32 → 1.34.
- Upgrade `kubeadm` itself first (it's the tool driving the upgrade).

### Control plane node
```bash
# 1. Upgrade the kubeadm binary (apt example)
apt-mark unhold kubeadm && apt-get update && \
  apt-get install -y kubeadm=1.33.x-* && apt-mark hold kubeadm

# 2. Plan — shows the target version and component versions
kubeadm upgrade plan

# 3. Apply — upgrades the static-pod control plane components
kubeadm upgrade apply v1.33.x

# 4. Drain the node, then upgrade kubelet + kubectl
kubectl drain <cp-node> --ignore-daemonsets
apt-mark unhold kubelet kubectl && \
  apt-get install -y kubelet=1.33.x-* kubectl=1.33.x-* && apt-mark hold kubelet kubectl
systemctl daemon-reload && systemctl restart kubelet
kubectl uncordon <cp-node>
```

### Worker nodes (one at a time)
```bash
# On the worker:
apt-get install -y kubeadm=1.33.x-*
kubeadm upgrade node            # NOT `upgrade apply` — that's control-plane only

# From a control plane / admin context:
kubectl drain <worker> --ignore-daemonsets --delete-emptydir-data

# Back on the worker:
apt-get install -y kubelet=1.33.x-* kubectl=1.33.x-*
systemctl daemon-reload && systemctl restart kubelet

# Then:
kubectl uncordon <worker>
```

> `kubeadm upgrade apply` = control plane. `kubeadm upgrade node` = every other node (and secondary control planes). Mixing these up is a classic mistake.

Hands-on inspection of the upgrade tooling (without a full apt upgrade, which kind images don't ship) is in [practice/04](./practice/04-cluster-upgrade.md).

## Helm & Kustomize (install cluster components)

Explicitly in the current curriculum, and fully practicable on kind: [practice/05](./practice/05-helm-kustomize.md).

**Helm** — package manager. A *chart* (templated manifests) from a *repo*, installed as a *release*, parameterized by *values*:

```bash
helm repo add <name> <url> && helm repo update
helm search repo <term>
helm show values <repo>/<chart>          # discover the tunable keys
helm install <release> <repo>/<chart> -n <ns> --set key=val [-f values.yaml]
helm list -A                             # find releases in any namespace
helm upgrade <release> <chart> --reuse-values --set key=val
helm history <release> && helm rollback <release> <revision>
helm uninstall <release>
helm template <release> <chart>          # render manifests without installing
```

> `--set` values do **not** persist across upgrades unless repeated or `--reuse-values` is passed.

**Kustomize** — built into kubectl, no install. A common `base` plus per-environment `overlays` that patch it (`namePrefix`, `namespace`, `replicas`, `images`, `patches`):

```bash
kubectl kustomize <dir>      # render (the dir must contain kustomization.yaml)
kubectl apply -k <dir>       # render + apply
kubectl delete -k <dir>
```

## Commands

```bash
# Runtime / prereqs
systemctl status containerd
swapoff -a

# Images
kubeadm config images list
kubeadm config images pull

# Bootstrap
kubeadm init --pod-network-cidr=10.244.0.0/16
kubeadm join <cp>:6443 --token <token> --discovery-token-ca-cert-hash sha256:<hash>
kubeadm token create --print-join-command

# Inspect the config used to build the cluster
kubectl get cm -n kube-system kubeadm-config -o yaml
kubeadm config print init-defaults

# Upgrade
kubeadm upgrade plan
kubeadm upgrade apply <version>     # control plane
kubeadm upgrade node                # workers / secondary CP
```

## Notes

*Add your notes here as you study this domain*
