# Example Exam Questions: Installation

These questions are written in CKA exam style — imperative, task-based, with a specific context and expected deliverable.

---

## Question 1 — Generate a Join Command

**Context**: You are on the control plane node `controlplane` of cluster `k8s-prod`. A new worker has been provisioned and needs to join, but the original join token from `kubeadm init` has expired.

**Task**: Produce a valid `kubeadm join` command the new worker can run.

<details>
<summary>Hints</summary>

- Tokens expire after 24h by default
- One command both creates a fresh token and prints the full join command
</details>

<details>
<summary>Solution</summary>

```bash
kubeadm token create --print-join-command
```

This outputs a ready-to-run command including a new token and the current `--discovery-token-ca-cert-hash`:

```
kubeadm join <cp>:6443 --token <new-token> --discovery-token-ca-cert-hash sha256:<hash>
```
</details>

---

## Question 2 — Fix a cgroup Driver Mismatch

**Context**: Node `worker-3` was just added. Its kubelet keeps restarting and pods won't stay running. `journalctl -u kubelet` shows `failed to get cgroup stats`. The kubelet is configured with `cgroupDriver: systemd`.

**Task**: Identify and fix the misconfiguration in the container runtime.

<details>
<summary>Hints</summary>

- The kubelet and containerd must use the *same* cgroup driver
- containerd's setting lives in `/etc/containerd/config.toml`
- containerd needs a restart after config changes
</details>

<details>
<summary>Solution</summary>

The kubelet uses `systemd` but containerd is on `cgroupfs`. Make them match:

```bash
# In /etc/containerd/config.toml, under the CRI runc runtime options:
#   SystemdCgroup = true
sudo sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml

sudo systemctl restart containerd
sudo systemctl restart kubelet

# Verify the node recovers
kubectl get nodes
```
</details>

---

## Question 3 — Determine the Cluster's Pod and Service CIDRs

**Context**: Cluster `k8s-prod`. You need to install a network policy tool and must know the pod and service network ranges the cluster was built with.

**Task**: Report the `podSubnet` and `serviceSubnet` without guessing.

<details>
<summary>Hints</summary>

- kubeadm records how it built the cluster in a ConfigMap
- It's in the `kube-system` namespace
</details>

<details>
<summary>Solution</summary>

```bash
kubectl get cm -n kube-system kubeadm-config -o yaml | grep -E "podSubnet|serviceSubnet"
```

```
podSubnet: 10.244.0.0/16
serviceSubnet: 10.96.0.0/16
```

(Alternatively, `serviceSubnet` matches `--service-cluster-ip-range` in `/etc/kubernetes/manifests/kube-apiserver.yaml`.)
</details>

---

## Question 4 — Node Stuck NotReady After Init

**Context**: A colleague ran `kubeadm init` on `controlplane`, copied `admin.conf` to `~/.kube/config`, and stopped. `kubectl get nodes` shows `controlplane` as `NotReady`. CoreDNS pods are `Pending`.

**Task**: Explain the cause and bring the cluster to `Ready`.

<details>
<summary>Hints</summary>

- What networking step does `kubeadm init` deliberately skip?
- CoreDNS can't schedule without it
</details>

<details>
<summary>Solution</summary>

No CNI plugin is installed. `kubeadm init` does not install pod networking, so nodes stay `NotReady` and CoreDNS stays `Pending` until a CNI is applied.

```bash
# Install a CNI whose pod CIDR matches the cluster (e.g. Flannel ↔ 10.244.0.0/16)
kubectl apply -f https://github.com/flannel-io/flannel/releases/latest/download/kube-flannel.yml

# Watch recovery
kubectl get nodes            # -> Ready
kubectl get pods -n kube-system   # coredns -> Running
```
</details>

---

## Question 5 — Order a Cluster Upgrade

**Context**: Cluster `k8s-prod` runs v1.32.4 across one control plane (`controlplane`) and two workers (`worker-1`, `worker-2`). You must upgrade to v1.33.1.

**Task**: List the correct high-level order of operations and name which `kubeadm` subcommand runs on the control plane vs. the workers.

<details>
<summary>Hints</summary>

- Something must be upgraded before you can run any `kubeadm upgrade` command
- Control plane and workers use *different* subcommands
</details>

<details>
<summary>Solution</summary>

1. On `controlplane`: upgrade the **kubeadm binary** to v1.33.1 first.
2. `kubeadm upgrade plan`, then `kubeadm upgrade apply v1.33.1` (control plane only).
3. `drain controlplane`, upgrade its **kubelet + kubectl**, `systemctl daemon-reload && restart kubelet`, `uncordon`.
4. For **each worker, one at a time**: upgrade kubeadm → `kubeadm upgrade node` (not `apply`) → `drain` → upgrade kubelet/kubectl → restart kubelet → `uncordon`.

Key distinctions: **control plane = `kubeadm upgrade apply`**, **workers = `kubeadm upgrade node`**; and you can't skip minors (1.32 → 1.33 is fine; 1.32 → 1.34 is not).
</details>

---

## Question 6 — Pre-Pull Control Plane Images

**Context**: Node `controlplane` sits on a restricted network and `kubeadm init` failed midway last time on an image pull timeout.

**Task**: Before re-running `init`, pull all required images ahead of time and confirm what will be pulled.

<details>
<summary>Hints</summary>

- `kubeadm config images` has both a `list` and a `pull` subcommand
</details>

<details>
<summary>Solution</summary>

```bash
# See exactly what's needed
kubeadm config images list

# Pull them all up front so init fails fast if the registry is unreachable
kubeadm config images pull

# Confirm they're present
crictl images | grep registry.k8s.io
```
</details>

---

## Question 7 — Reproducible Install Config

**Context**: You need a repeatable `kubeadm init` for `k8s-staging` that sets the pod CIDR to `10.244.0.0/16` and a specific Kubernetes version, checked into version control.

**Task**: Produce a config file and show the `init` command that consumes it.

<details>
<summary>Hints</summary>

- kubeadm can print a default config to start from
- `kubeadm init` accepts `--config`
</details>

<details>
<summary>Solution</summary>

```bash
# Start from the defaults and save to a file
kubeadm config print init-defaults > kubeadm-config.yaml

# Edit kubeadm-config.yaml to set (under ClusterConfiguration):
#   kubernetesVersion: v1.33.1
#   networking:
#     podSubnet: 10.244.0.0/16

# Run the reproducible init
kubeadm init --config kubeadm-config.yaml
```
</details>

---

## Scoring Reference

| Question | Topic | Approximate Difficulty |
|----------|-------|------------------------|
| 1 | Regenerate join command | Easy |
| 2 | cgroup driver mismatch | Medium |
| 3 | Find pod/service CIDRs | Easy |
| 4 | CNI missing after init | Medium |
| 5 | Upgrade ordering & subcommands | Medium |
| 6 | Pre-pull images | Easy |
| 7 | Reproducible `--config` install | Medium |
