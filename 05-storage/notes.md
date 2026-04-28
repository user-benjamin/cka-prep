# Storage

## Learning Objectives

- Understand Kubernetes storage architecture
- Configure persistent storage
- Use StorageClasses for dynamic provisioning
- Manage persistent volumes and claims

## Storage Architecture

### Volumes
- Ephemeral storage tied to pod lifecycle
- Multiple volume types (emptyDir, hostPath, configMap, secret, etc.)

### Persistent Volumes (PV)
- Cluster-level storage resource
- Lifecycle independent of pods
- Static or dynamic provisioning

### Persistent Volume Claims (PVC)
- User request for storage
- Binds to PV
- Namespaced resource

### StorageClasses
- Defines storage classes
- Dynamic provisioning
- Parameters for storage backend

## Volume Types

### Common Types
- **hostPath**: Node's filesystem
- **emptyDir**: Ephemeral, pod-scoped
- **configMap**: Configuration data
- **secret**: Sensitive data
- **persistentVolumeClaim**: Persistent storage

### Cloud Provider Types
- **awsElasticBlockStore**
- **gcePersistentDisk**
- **azureDisk**

## Access Modes

- **ReadWriteOnce (RWO)**: Single node read-write
- **ReadOnlyMany (ROX)**: Multiple nodes read-only
- **ReadWriteMany (RWX)**: Multiple nodes read-write

## Commands

```bash
# Create PVC
kubectl apply -f pvc.yaml

# List PVs and PVCs
kubectl get pv,pvc

# Describe PVC
kubectl describe pvc <pvc-name>

# Check storage classes
kubectl get storageclass

# Set default storage class
kubectl patch storageclass <name> -p '{"metadata": {"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'
```

## Notes

*Add your notes here as you study this domain*
