# Cluster Architecture, Installation & Configuration

## Learning Objectives

- Understand Kubernetes architecture components
- Know how to install and configure a multi-node cluster
- Understand cluster upgrade and maintenance procedures
- Understand CRDs and the operator pattern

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
| `manifests/` | Static pod YAMLs — see below. |
| `pki/` | Cluster CA and leaf certs/keys — see below. |

Note: `kube-apiserver` has **no** `.conf` file of its own — it doesn't need one, since it *is* the thing every other component authenticates to. It only reads from `pki/` and its static pod manifest.

### `manifests/` — Static Pod Definitions

```
root@control-plane:/etc/kubernetes/manifests# ls
etcd.yaml  kube-apiserver.yaml  kube-controller-manager.yaml  kube-scheduler.yaml
```

Four files, one per control plane component. Each is a plain Pod spec (no Deployment/ReplicaSet involved) that the **kubelet itself** watches and runs directly — this is the `--pod-manifest-path` flag on kubelet, defaulting to this directory. Static pods are how the control plane bootstraps: the kubelet can start the apiserver before the apiserver exists to schedule anything.

Key properties that make these different from normal pods:
- **The kubelet owns them, not the scheduler or apiserver.** Editing a file here and saving it is enough to trigger a restart — no `kubectl apply`, no `kubectl delete pod`. Confirmed hands-on in [06-troubleshooting/practice/01-static-pod-manifest-recovery.md](../06-troubleshooting/practice/01-static-pod-manifest-recovery.md).
- **They still show up in `kubectl get pods -n kube-system`** as read-only "mirror pods" (named `<component>-<node-name>`) so you can `describe`/`logs` them normally — but you can't edit or delete them through the API, only through the file.
- Each manifest's `command:` args are the actual source of truth for that component's flags — e.g. `--advertise-address`, `--etcd-servers`, `--service-cluster-ip-range` on `kube-apiserver.yaml`.
- `kube-proxy` and CNI pods (kindnet, Calico, etc.) are **not** here — those are DaemonSets managed normally through the apiserver, not static pods.

### `pki/` — Certificate Authority and Certs

```
root@control-plane:/etc/kubernetes/pki# ls
apiserver-etcd-client.crt   apiserver.crt   front-proxy-ca.crt      sa.key
apiserver-etcd-client.key   apiserver.key   front-proxy-ca.key      sa.pub
apiserver-kubelet-client.crt ca.crt         front-proxy-client.crt
apiserver-kubelet-client.key ca.key         front-proxy-client.key
etcd/
```

Two logical groups:

**Cluster-level CA and its leaf certs:**
| File | Purpose |
|------|---------|
| `ca.crt` / `ca.key` | The root CA for the whole cluster. Signs every other cert here except etcd's own CA. This is what `--discovery-token-ca-cert-hash` (see [07-kubeadm-tokens-join.md](practice/07-kubeadm-tokens-join.md)) is a hash of. |
| `apiserver.crt` / `.key` | The apiserver's server cert — what clients (kubectl, kubelet, etc.) validate when connecting to it. SANs cover the service IP, node IP, `kubernetes.default.svc`, etc. |
| `apiserver-kubelet-client.crt` / `.key` | Client cert the apiserver uses when it calls back **into** kubelets (e.g. for `kubectl exec`/`logs`). |
| `apiserver-etcd-client.crt` / `.key` | Client cert the apiserver uses to authenticate to etcd. |
| `front-proxy-ca.crt` / `.key`, `front-proxy-client.crt` / `.key` | Separate CA/cert pair for the aggregation layer (extension API servers, e.g. `metrics-server`) — kept isolated from the main CA so a compromised aggregated API can't impersonate cluster identities. |
| `sa.key` / `sa.pub` | Not an x509 cert pair — an RSA keypair used to **sign and verify ServiceAccount tokens**. `sa.key` signs tokens (controller-manager), `sa.pub` verifies them (apiserver). |

**`etcd/` subdirectory — etcd has its own, separate CA:**
```
root@control-plane:/etc/kubernetes/pki/etcd# ls
ca.crt  ca.key  healthcheck-client.crt  healthcheck-client.key  peer.crt  peer.key  server.crt  server.key
```
| File | Purpose |
|------|---------|
| `ca.crt` / `.key` | etcd's own CA — intentionally separate from the cluster `ca.crt` above, since etcd is a distinct trust domain. |
| `server.crt` / `.key` | etcd's server cert — used in the `--cert-file`/`--key-file` flags you pass to `etcdctl` for backup/restore (see [06-certificate-management.md](practice/06-certificate-management.md)). |
| `peer.crt` / `.key` | Used for etcd-to-etcd traffic in a multi-member cluster (replication, leader election). Present even on a single-node cluster because etcd doesn't know in advance it won't gain peers. |
| `healthcheck-client.crt` / `.key` | Client cert the kubelet's liveness probe on the etcd static pod uses to hit etcd's health endpoint. |

## CRDs & Operators

A **CustomResourceDefinition** teaches the apiserver a new resource type — after applying one, `kubectl get/explain/api-resources` all work on the custom kind, and instances are stored in etcd like any built-in. But a CRD alone is inert data: the thing that *acts* on custom resources is a **controller** (a reconcile loop driving actual state toward the object's spec), and a controller shipped together with its CRDs is an **operator**.

Key facts for the exam:

- CRD metadata name must be `<plural>.<group>` (e.g. `backups.ops.example.com`) or the apply is rejected.
- `versions[]` entries carry `served` (available via API) and `storage` (exactly one version is what etcd stores).
- `scope` is `Namespaced` or `Cluster`.
- Deleting a CRD **cascades** — all custom resources of that type go with it.
- `kubectl explain <kind> --recursive` works on any installed CRD — in-exam docs for unfamiliar operator resources.

Hands-on (write a CRD, then install cert-manager and watch its reconcile loop): [practice/08](./practice/08-crds-operators.md).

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
