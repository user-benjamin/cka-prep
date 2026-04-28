# Troubleshooting

## Learning Objectives

- Diagnose and resolve application failures
- Troubleshoot cluster component failures
- Debug networking issues
- Analyze logs and events

## Troubleshooting Methodology

1. **Identify the problem**
2. **Gather information**
3. **Analyze logs and events**
4. **Isolate the issue**
5. **Apply fix**
6. **Verify resolution**

## Common Issues

### Application Failures
- CrashLoopBackOff
- ImagePullBackOff
- Pending pods
- Resource limits

### Cluster Component Failures
- API server down
- Scheduler not scheduling
- Controller manager issues
- etcd problems

### Networking Issues
- DNS resolution failures
- Service not reachable
- Network policy blocking
- CNI plugin issues

## Diagnostic Commands

### Pod Issues
```bash
# Check pod status
kubectl get pods

# Describe pod for events
kubectl describe pod <pod-name>

# View pod logs
kubectl logs <pod-name>

# View logs for specific container
kubectl logs <pod-name> -c <container-name>

# View previous container logs
kubectl logs <pod-name> --previous
```

### Node Issues
```bash
# Check node status
kubectl get nodes

# Describe node
kubectl describe node <node-name>

# Check node conditions
kubectl get nodes -o wide
```

### Service/Networking
```bash
# Check service endpoints
kubectl get endpoints <service-name>

# Test DNS resolution
kubectl run -it --rm debug --image=busybox --restart=Never -- nslookup <service-name>

# Check network policies
kubectl get networkpolicies
```

### Cluster Components
```bash
# Check component status
kubectl get componentstatuses

# Check system pods
kubectl get pods -n kube-system

# Check API server logs
kubectl logs -n kube-system <apiserver-pod>
```

## Logs and Events

### Viewing Logs
```bash
# Pod logs
kubectl logs <pod-name> -f

# Container logs
kubectl logs <pod-name> -c <container-name>

# Since time
kubectl logs --since=1h <pod-name>

# Tail lines
kubectl logs --tail=50 <pod-name>
```

### Events
```bash
# List events
kubectl get events

# Events for specific resource
kubectl get events --field-selector involvedObject.name=<pod-name>

# Watch events
kubectl get events -w
```

## Common Fixes

- **ImagePullBackOff**: Check image name, registry access, secrets
- **CrashLoopBackOff**: Check application logs, resource limits, probes
- **Pending**: Check scheduler, taints/tolerations, resource requests
- **DNS**: Check CoreDNS pods, network policies, service DNS names

## Notes

*Add your notes here as you study this domain*
