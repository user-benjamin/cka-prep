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
