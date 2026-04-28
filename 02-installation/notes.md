# Installation

## Learning Objectives

- Understand different installation methods
- Install Kubernetes using kubeadm
- Configure cluster networking
- Perform cluster upgrades

## Installation Methods

### kubeadm
- Official bootstrap tool
- Creates minimum viable cluster
- Works across platforms

### Managed Services
- GKE (Google Kubernetes Engine)
- EKS (Amazon Elastic Kubernetes Service)
- AKS (Azure Kubernetes Service)

### Other Tools
- kops
- kubespray
- RKE (Rancher Kubernetes Engine)

## Prerequisites

- System requirements
- Container runtime installation
- Network configuration
- Swap disabled

## Commands

```bash
# Install container runtime (containerd)
apt-get install -y containerd

# Initialize cluster
kubeadm init

# Install CNI plugin
kubectl apply -f <cni-manifest>

# Upgrade cluster
kubeadm upgrade plan
kubeadm upgrade apply <version>
```

## Notes

*Add your notes here as you study this domain*
