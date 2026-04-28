# Cluster Maintenance

## Learning Objectives

- Perform cluster upgrades
- Backup and restore etcd
- Manage cluster nodes
- Handle cluster disasters

## Cluster Upgrades

### Upgrade Planning
- Check current version
- Review release notes
- Plan for downtime
- Test in non-production

### Upgrade Process
```bash
# Check available versions
kubeadm upgrade plan

# Upgrade control plane
kubeadm upgrade apply <version>

# Upgrade kubelet
apt-get update && apt-get install -y kubelet=<version>

# Uncordon node
kubectl uncordon <node-name>
```

### Rolling Upgrades
- Upgrade control plane first
- Drain nodes one at a time
- Upgrade kubelet on each node
- Verify cluster health

## etcd Backup and Restore

### Backup
```bash
# Snapshot etcd
ETCDCTL_API=3 etcdctl snapshot save snapshot.db \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key
```

### Restore
```bash
# Restore from snapshot
ETCDCTL_API=3 etcdctl snapshot restore snapshot.db \
  --data-dir=/var/lib/etcd-backup \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key
```

## Node Management

### Draining Nodes
```bash
# Drain node for maintenance
kubectl drain <node-name> --ignore-daemonsets --delete-emptydir-data

# Resume node
kubectl uncordon <node-name>
```

### Node Maintenance
- Cordoning nodes
- Tainting nodes
- Removing nodes
- Adding new nodes

## Backup Strategies

### etcd Backups
- Regular snapshots
- Off-site storage
- Automated scripts

### Resource Backups
- Export manifests
- Backup configurations
- Version control

## Disaster Recovery

### Control Plane Recovery
- Restore etcd
- Rebuild control plane
- Rejoin worker nodes

### Single Node Failure
- Replace failed node
- Join new node
- Verify workloads

## Commands

```bash
# Drain node
kubectl drain <node-name> --ignore-daemonsets

# Cordon node
kubectl cordon <node-name>

# Uncordon node
kubectl uncordon <node-name>

# Delete node
kubectl delete node <node-name>

# Check cluster health
kubectl get nodes
kubectl get pods --all-namespaces
```

## Notes

*Add your notes here as you study this domain*
