# Cluster Architecture, Installation & Configuration

## Learning Objectives

- Understand Kubernetes architecture components
- Know how to install and configure a multi-node cluster
- Understand cluster upgrade and maintenance procedures

## Architecture Components

### Control Plane
- **API Server**: Frontend for Kubernetes control plane
- **etcd**: Key-value store for cluster data
- **Scheduler**: Assigns pods to nodes
- **Controller Manager**: Runs controller processes
- **Cloud Controller Manager**: (if using cloud provider)

### Worker Nodes
- **Kubelet**: Agent on each node
- **Kube-proxy**: Network proxy
- **Container Runtime**: Docker, containerd, etc.

## Key Concepts

### Cluster Installation
- kubeadm installation process
- Cluster bootstrap
- Joining worker nodes
- Network plugin installation (CNI)

### Configuration
- kubeconfig files
- API server configuration
- Controller manager configuration
- Scheduler configuration

## Control Plane Node Filesystem (`/etc/kubernetes/`)

```
root@control-plane:/etc/kubernetes# ls
admin.conf  controller-manager.conf  kubelet.conf  manifests  pki  scheduler.conf  super-admin.conf
```

Everything ending in `.conf` is a **kubeconfig** — cluster + credentials for one specific identity to talk to the apiserver. `manifests/` and `pki/` are directories.

| File | Purpose |
|------|---------|
| `admin.conf` | Cluster-admin kubeconfig for the `kubernetes-admin` user. Copied to `~/.kube/config` after `kubeadm init` — this is how you and `kubectl` normally reach the cluster. |
| `super-admin.conf` | New in kubeadm 1.29+. Also cluster-admin, but bound to `kubernetes-super-admin`, which uses `system:masters` directly and bypasses RBAC-related lockouts. Break-glass credential if `admin.conf`'s RBAC gets misconfigured. |
| `kubelet.conf` | Kubeconfig the kubelet **on this node** uses to auth to the apiserver. Identity is `system:node:<node-name>` in the `system:nodes` group (Node authorization mode). |
| `controller-manager.conf` | Kubeconfig for `kube-controller-manager`, identity `system:kube-controller-manager`. |
| `scheduler.conf` | Kubeconfig for `kube-scheduler`, identity `system:kube-scheduler`. |
| `manifests/` | Static pod YAMLs (`kube-apiserver.yaml`, `etcd.yaml`, `kube-scheduler.yaml`, `kube-controller-manager.yaml`). The kubelet watches this path directly (`--pod-manifest-path`) and runs whatever's in here without going through the scheduler or apiserver — how the control plane bootstraps itself before an apiserver exists. |
| `pki/` | The cluster CA plus all leaf certs/keys (apiserver, etcd, front-proxy, etc). |

Note: `kube-apiserver` has **no** `.conf` file of its own — it doesn't need one, since it *is* the thing every other component authenticates to. It only reads from `pki/` and its static pod manifest.

## Commands

```bash
# Initialize control plane
kubeadm init --pod-network-cidr=10.244.0.0/16

# Join worker node
kubeadm join <control-plane-ip>:6443 --token <token> --discovery-token-ca-cert-hash <hash>

# Check cluster status
kubectl get componentstatuses
kubectl get nodes
```

## Notes

*Add your notes here as you study this domain*
