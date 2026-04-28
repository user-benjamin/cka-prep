# Workloads & Scheduling

## Learning Objectives

- Understand Kubernetes workload resources
- Deploy applications using Deployments, DaemonSets, and StatefulSets
- Understand pod scheduling
- Use labels, selectors, and annotations

## Workload Resources

### Pods
- Smallest deployable unit
- One or more containers
- Shared network and storage

### Deployments
- Manages replicated pods
- Rolling updates and rollbacks
- Declarative state management

### StatefulSets
- For stateful applications
- Stable network identities
- Ordered deployment and scaling

### DaemonSets
- Runs on all (or selected) nodes
- System agents and monitoring

### Jobs & CronJobs
- Batch processing
- Scheduled tasks

## Scheduling

### Manual Scheduling
- nodeName field
- Node selectors

### Taints and Tolerations
- Control pod placement
- Dedicated nodes
- Special hardware

### Affinity and Anti-Affinity
- Node affinity
- Pod affinity/anti-affinity
- Inter-pod topology spread constraints

## Commands

```bash
# Create deployment
kubectl create deployment <name> --image=<image>

# Scale deployment
kubectl scale deployment <name> --replicas=<count>

# Update image
kubectl set image deployment/<name> <container>=<image>

# Rollback
kubectl rollout undo deployment/<name>

# View scheduling
kubectl describe pod <pod-name> | grep -A 10 Events
```

## Notes

*Add your notes here as you study this domain*
