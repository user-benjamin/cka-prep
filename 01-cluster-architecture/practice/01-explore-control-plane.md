# Practice: Explore Control Plane Components

**Objective**: Locate, inspect, and verify each control plane component in a running cluster.

**Time**: ~15 minutes

---

## Tasks

### 1. Check overall cluster health

```bash
kubectl get componentstatuses
kubectl cluster-info
```

> Note: `componentstatuses` is deprecated in newer versions — use the pod/process checks below.

### 2. Inspect control plane pods

Control plane components run as static pods in `kube-system` when installed with kubeadm.

```bash
kubectl get pods -n kube-system
kubectl get pods -n kube-system -l tier=control-plane
```

Identify which pods are running:
- `kube-apiserver-<node>`
- `etcd-<node>`
- `kube-scheduler-<node>`
- `kube-controller-manager-<node>`

### 3. Describe the API server pod

```bash
kubectl describe pod kube-apiserver-<control-plane-node> -n kube-system
```

Look for:
- The `--advertise-address` flag (control plane IP)
- The `--etcd-servers` flag (where etcd is running)
- The `--service-cluster-ip-range` flag

### 4. Find static pod manifests

Static pod manifests live on the control plane node. If you have SSH access:

```bash
ls /etc/kubernetes/manifests/
# kube-apiserver.yaml  kube-controller-manager.yaml  kube-scheduler.yaml  etcd.yaml
```

View the API server manifest to see all configuration flags:
```bash
cat /etc/kubernetes/manifests/kube-apiserver.yaml
```

### 5. Check kubelet and kube-proxy on worker nodes

```bash
# On a worker node (SSH required)
systemctl status kubelet

# kube-proxy runs as a DaemonSet — one pod per node
kubectl get daemonset kube-proxy -n kube-system
kubectl get pods -n kube-system -l k8s-app=kube-proxy -o wide
```

### 6. Verify etcd is healthy

```bash
kubectl exec -it etcd-<control-plane-node> -n kube-system -- sh -c \
  "ETCDCTL_API=3 etcdctl \
   --endpoints=https://127.0.0.1:2379 \
   --cacert=/etc/kubernetes/pki/etcd/ca.crt \
   --cert=/etc/kubernetes/pki/etcd/server.crt \
   --key=/etc/kubernetes/pki/etcd/server.key \
   endpoint health"
```

---

## Verification Checklist

- [ ] All control plane pods show `Running` status
- [ ] `kube-apiserver` flags show correct etcd endpoint
- [ ] Static pod manifests exist at `/etc/kubernetes/manifests/`
- [ ] etcd reports `healthy`
- [ ] kube-proxy DaemonSet has one pod per node

---

## Key Concepts

| Component | Role | Failure Impact |
|-----------|------|----------------|
| kube-apiserver | All cluster communication flows through it | Cluster becomes unreachable |
| etcd | Source of truth for all cluster state | Data loss / cluster outage |
| kube-scheduler | Assigns pods to nodes | New pods stay `Pending` |
| kube-controller-manager | Maintains desired state (deployments, endpoints, etc.) | Replicas won't self-heal |
| kubelet | Runs pods on each node | Pods won't start on that node |
| kube-proxy | Programs iptables/ipvs for Service routing | Service networking breaks |
