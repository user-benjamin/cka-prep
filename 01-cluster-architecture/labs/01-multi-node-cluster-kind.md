# Lab 01: Multi-Node Cluster with kind

**Objective**: Spin up a local multi-node Kubernetes cluster using kind (Kubernetes IN Docker), explore the control plane components, and practice cluster-level operations.

**Time**: ~30 minutes

**Prerequisites**:
- Docker Desktop running on macOS
- `kind` installed: `brew install kind`
- `kubectl` installed: `brew install kubectl`

> **kind vs real kubeadm**: kind uses Docker containers as nodes and runs kubeadm internally. You don't run kubeadm yourself, but all the components (apiserver, etcd, scheduler, etc.) are real and you interact with them exactly as you would on an exam cluster. This is the right tool for practicing everything except the kubeadm init/join ceremony itself.

---

## Phase 1: Create a Multi-Node Cluster

### 1. Write a kind cluster config

```yaml
# kind-config.yaml
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: cka-practice
nodes:
- role: control-plane
- role: worker
- role: worker
```

Save this to `01-cluster-architecture/labs/kind-config.yaml`.

### 2. Create the cluster

```bash
kind create cluster --config 01-cluster-architecture/labs/kind-config.yaml

# Verify
kubectl get nodes
# NAME                        STATUS   ROLES           AGE
# cka-practice-control-plane  Ready    control-plane   ...
# cka-practice-worker         Ready    <none>          ...
# cka-practice-worker2        Ready    <none>          ...
```

kind automatically sets the current kubeconfig context to the new cluster.

### 3. Confirm the context

```bash
kubectl config current-context    # should be kind-cka-practice
kubectl config get-contexts
```

---

## Phase 2: Explore Control Plane Components

### 1. Find the control plane node and its Docker container

```bash
# kind nodes are Docker containers
docker ps --format "table {{.Names}}\t{{.Status}}"

# The control plane node is one of those containers
kubectl get nodes -o wide
```

### 2. Inspect control plane static pods

```bash
kubectl get pods -n kube-system
kubectl get pods -n kube-system -l tier=control-plane
```

Describe the API server to see its configuration flags:
```bash
kubectl describe pod -n kube-system \
  $(kubectl get pod -n kube-system -l component=kube-apiserver -o name)
```

### 3. Exec into the control plane container and view manifests

```bash
docker exec -it cka-practice-control-plane bash

# Inside the container:
ls /etc/kubernetes/manifests/
cat /etc/kubernetes/manifests/etcd.yaml | grep -E "data-dir|listen-client"
exit
```

### 4. Check the CNI plugin

```bash
# kind uses kindnet as its CNI
kubectl get daemonset -n kube-system kindnet
kubectl get pods -n kube-system -l app=kindnet -o wide
```

### 5. Verify kube-proxy DaemonSet

```bash
kubectl get daemonset kube-proxy -n kube-system
kubectl get pods -n kube-system -l k8s-app=kube-proxy -o wide
# Should show one pod per node
```

---

## Phase 3: Practice etcd Backup Inside kind

### 1. Get etcd connection details

```bash
kubectl describe pod -n kube-system \
  $(kubectl get pod -n kube-system -l component=etcd -o name) | \
  grep -E "listen-client|trusted-ca|cert-file|key-file|data-dir"
```

### 2. Exec into the control plane and take a snapshot

```bash
docker exec -it cka-practice-control-plane bash

# Inside the container:
ETCDCTL_API=3 etcdctl snapshot save /tmp/etcd-backup.db \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key

ETCDCTL_API=3 etcdctl snapshot status /tmp/etcd-backup.db --write-out=table
exit
```

### 3. Copy the backup out of the container

```bash
docker cp cka-practice-control-plane:/tmp/etcd-backup.db /tmp/etcd-backup.db
ls -lh /tmp/etcd-backup.db
```

---

## Phase 4: Test Node Operations

### 1. Cordon and drain a worker node

```bash
kubectl cordon cka-practice-worker

# Deploy something first so there's something to drain
kubectl create deployment nginx --image=nginx --replicas=3
kubectl get pods -o wide

kubectl drain cka-practice-worker --ignore-daemonsets --delete-emptydir-data

# Pods should have moved to the other worker
kubectl get pods -o wide
```

### 2. Uncordon the node

```bash
kubectl uncordon cka-practice-worker
kubectl get nodes   # back to Ready
```

---

## Phase 5: Tear Down

```bash
kind delete cluster --name cka-practice
```

---

## Verification Checklist

- [ ] Three-node cluster created (1 control plane, 2 workers)
- [ ] All control plane pods found in `kube-system`
- [ ] Static pod manifests located at `/etc/kubernetes/manifests/`
- [ ] etcd snapshot taken and verified
- [ ] Drain moved pods off the cordoned node
- [ ] Cluster deleted cleanly

---

## kind Cheat Sheet

```bash
kind create cluster --name <name>                         # single node
kind create cluster --config <file> --name <name>         # multi-node
kind get clusters                                          # list clusters
kind delete cluster --name <name>                         # destroy cluster
kind export kubeconfig --name <name>                      # merge to ~/.kube/config
kubectl cluster-info --context kind-<name>                # target specific cluster
```
