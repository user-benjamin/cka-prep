# CKA (Certified Kubernetes Administrator) Study Guide

This repository contains my study materials, practice exercises, and notes for the Certified Kubernetes Administrator (CKA) exam.

## Purpose

- **Study Resource**: Organized notes, practice exercises, and labs structured by CKA exam domains
- **Portfolio Piece**: Demonstrates practical Kubernetes knowledge through working examples and documentation

## Exam Domains

This repository is organized by the official CKA exam domains:

1. [Cluster Architecture, Installation & Configuration](./01-cluster-architecture/) (25%)
2. [Workloads & Scheduling](./03-workloads-scheduling/) (15%)
3. [Services & Networking](./04-services-networking/) (20%)
4. [Storage](./05-storage/) (10%)
5. [Troubleshooting](./06-troubleshooting/) (30%)
6. [Cluster Maintenance](./07-cluster-maintenance/) (Optional/Additional)

## Study Progress

| Domain | Status | Last Updated |
|--------|--------|--------------|
| Cluster Architecture | 🟡 In Progress | - |
| Installation | ⚪ Not Started | - |
| Workloads & Scheduling | ⚪ Not Started | - |
| Services & Networking | ⚪ Not Started | - |
| Storage | ⚪ Not Started | - |
| Troubleshooting | ⚪ Not Started | - |
| Cluster Maintenance | ⚪ Not Started | - |

## Directory Structure

Each domain directory contains:
- `notes.md` - Comprehensive notes on concepts and commands
- `practice/` - Individual practice exercises and manifests
- `labs/` - End-to-end lab scenarios
- `resources/` - Curated links and reference materials
- `example-questions/` - Practice exam questions and solutions

## Study Approach

1. **Read notes** in each domain to understand core concepts
2. **Complete practice exercises** to build muscle memory with kubectl commands
3. **Work through labs** to apply knowledge in realistic scenarios
4. **Test yourself** with example questions
5. **Review resources** for official documentation and additional learning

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
