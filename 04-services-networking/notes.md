# Services & Networking

## Learning Objectives

- Understand Kubernetes networking model
- Use Services to expose applications
- Configure Ingress for HTTP routing
- Implement network policies
- Understand DNS and CoreDNS

## Networking Model

- Every pod gets its own IP
- Pods can communicate without NAT
- Nodes can communicate with all pods
- Services provide stable endpoints

## Services

### Service Types
- **ClusterIP**: Internal cluster access (default)
- **NodePort**: Expose on each node's IP
- **LoadBalancer**: External load balancer
- **ExternalName**: DNS alias

### Service Discovery
- Environment variables
- DNS (CoreDNS)

## Ingress

- HTTP/HTTPS routing
- Host and path-based routing
- TLS termination
- Ingress Controllers (NGINX, Traefik, etc.)

## Network Policies

- Control traffic flow between pods
- Whitelist/deny rules
- Namespace isolation
- Egress/ingress rules

## CoreDNS

- Cluster DNS service
- Service discovery
- Custom DNS entries

## Commands

```bash
# Expose deployment
kubectl expose deployment <name> --port=80 --type=ClusterIP

# Create NodePort service
kubectl expose deployment <name> --port=80 --type=NodePort

# Create LoadBalancer service
kubectl expose deployment <name> --port=80 --type=LoadBalancer

# List services
kubectl get svc

# Describe service
kubectl describe svc <service-name>

# Test DNS
kubectl run -it --rm debug --image=busybox --restart=Never -- nslookup <service-name>
```

## Notes

*Add your notes here as you study this domain*
