# CKA (Certified Kubernetes Administrator) Study Guide

This repository contains my study materials, practice exercises, and notes for the Certified Kubernetes Administrator (CKA) exam.

## Purpose

- **Study Resource**: Organized notes, practice exercises, and labs structured by CKA exam domains

## Exam Domains

This repository is organized by the official CKA exam domains:

1. [Cluster Architecture, Installation & Configuration](./01-cluster-architecture/) (25%)
2. [Workloads & Scheduling](./03-workloads-scheduling/) (15%)
3. [Services & Networking](./04-services-networking/) (20%)
4. [Storage](./05-storage/) (10%)
5. [Troubleshooting](./06-troubleshooting/) (30%)
6. [Cluster Maintenance](./07-cluster-maintenance/) (Optional/Additional)
7. [JSONPath Practice Lab](./08-jsonpath-lab/) (Cross-domain Skill)

## Study Progress

| Domain | Status | Last Updated |
|--------|--------|--------------|
| Cluster Architecture | 🟡 In Progress | 2026-07-11 |
| Installation | 🟡 In Progress | 2026-07-11 |
| Workloads & Scheduling | 🟡 In Progress | 2026-07-11 |
| Services & Networking | 🟡 In Progress | 2026-07-11 |
| Storage | 🟡 In Progress | 2026-07-11 |
| Troubleshooting | 🟡 In Progress | 2026-07-11 |
| Cluster Maintenance | ⚪ Not Started | - |
| JSONPath Lab | 🟢 Completed | 2026-07-31 |

## Directory Structure

Each domain directory contains:
- `notes.md` - Comprehensive notes on concepts and commands
- `practice/` - Individual practice exercises and manifests
- `example-questions/` - Practice exam questions and solutions
- `labs/` - End-to-end lab scenarios (where applicable)

## Tools

Labs and exercises in this repo are designed to run locally on macOS using Docker — no VMs or cloud account required.

| Tool | Purpose | Install |
|------|---------|---------|
| [kind](https://kind.sigs.k8s.io/) | Local multi-node Kubernetes clusters via Docker | `brew install kind` |
| [kubectl](https://kubernetes.io/docs/tasks/tools/) | Kubernetes CLI | `brew install kubectl` |
| [helm](https://helm.sh/) | Kubernetes package manager | `brew install helm` |
| [Docker Desktop](https://www.docker.com/products/docker-desktop/) | Container runtime (required by kind) | Download from docker.com |

> The CKA exam uses real clusters. kind replicates the same components (kube-apiserver, etcd, etc.) locally, so everything you practice here translates directly — except the kubeadm init/join ceremony itself.

## Study Approach

1. **Read notes** in each domain to understand core concepts
2. **Complete practice exercises** to build muscle memory with kubectl commands
3. **Work through labs** to apply knowledge in realistic scenarios
4. **Test yourself** with example questions
5. **Review the resources** linked below for official documentation and additional learning

## Key Commands Reference

```bash
# Cluster info
kubectl cluster-info
kubectl get nodes

# Troubleshooting
kubectl describe <resource> <name>
kubectl logs <pod-name>
kubectl exec -it <pod-name> -- /bin/bash

# YAML generation
kubectl run <name> --image=<image> --dry-run=client -o yaml
kubectl expose <resource> <name> --port=<port> --dry-run=client -o yaml
```

## Resources

- [Official CKA Exam Curriculum](https://kubernetes.io/docs/tasks/administer-cluster/certification/)
- [Kubernetes Documentation](https://kubernetes.io/docs/)
- [CKA Practice Simulator](https://killer.sh/cka)

## License

This repository is for personal study purposes. Feel free to use it as a reference for your own CKA preparation.
