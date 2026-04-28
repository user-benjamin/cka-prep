# Practice: RBAC Basics

**Objective**: Create ServiceAccounts, Roles, ClusterRoles, and Bindings — then verify permissions with `auth can-i`.

**Time**: ~20 minutes

---

## Background

RBAC in Kubernetes has four object types:

| Object | Scope | Purpose |
|--------|-------|---------|
| `Role` | Namespace | Grants permissions within one namespace |
| `ClusterRole` | Cluster-wide | Grants permissions across all namespaces (or non-namespaced resources) |
| `RoleBinding` | Namespace | Binds a Role (or ClusterRole) to subjects within a namespace |
| `ClusterRoleBinding` | Cluster-wide | Binds a ClusterRole to subjects across the entire cluster |

---

## Tasks

### 1. Create a ServiceAccount

```bash
kubectl create namespace rbac-test
kubectl create serviceaccount app-sa -n rbac-test
kubectl get serviceaccount app-sa -n rbac-test
```

### 2. Create a Role

Grant read-only access to pods and logs in the `rbac-test` namespace.

```bash
kubectl create role pod-reader \
  --verb=get,list,watch \
  --resource=pods,pods/log \
  -n rbac-test
```

Inspect it:
```bash
kubectl describe role pod-reader -n rbac-test
```

### 3. Bind the Role to the ServiceAccount

```bash
kubectl create rolebinding app-sa-pod-reader \
  --role=pod-reader \
  --serviceaccount=rbac-test:app-sa \
  -n rbac-test
```

### 4. Verify permissions with `auth can-i`

```bash
# Should be allowed
kubectl auth can-i get pods -n rbac-test --as=system:serviceaccount:rbac-test:app-sa
kubectl auth can-i list pods -n rbac-test --as=system:serviceaccount:rbac-test:app-sa

# Should be denied
kubectl auth can-i delete pods -n rbac-test --as=system:serviceaccount:rbac-test:app-sa
kubectl auth can-i get pods -n default --as=system:serviceaccount:rbac-test:app-sa
```

### 5. Create a ClusterRole

Grant read-only access to nodes (a non-namespaced resource):

```bash
kubectl create clusterrole node-reader \
  --verb=get,list,watch \
  --resource=nodes
```

### 6. Bind the ClusterRole cluster-wide

```bash
kubectl create clusterrolebinding app-sa-node-reader \
  --clusterrole=node-reader \
  --serviceaccount=rbac-test:app-sa
```

Verify:
```bash
kubectl auth can-i list nodes --as=system:serviceaccount:rbac-test:app-sa
```

### 7. Use a ClusterRole with a RoleBinding (namespace-scoped)

A ClusterRole can be bound with a RoleBinding to restrict it to one namespace:

```bash
# Re-use the built-in view ClusterRole, but only for the rbac-test namespace
kubectl create rolebinding view-binding \
  --clusterrole=view \
  --serviceaccount=rbac-test:app-sa \
  -n rbac-test
```

---

## Verification Checklist

- [ ] ServiceAccount created and visible
- [ ] Role grants correct verbs on correct resources
- [ ] `auth can-i` confirms allowed and denied actions
- [ ] ClusterRole covers non-namespaced resources (nodes)
- [ ] Understand the difference: ClusterRoleBinding vs RoleBinding with a ClusterRole

---

## Exam Tips

- **Imperative first**: `kubectl create role`, `create rolebinding`, `create clusterrole`, `create clusterrolebinding` are all fast. Only drop to YAML if the imperative form can't express what you need.
- `--as=` flag on `auth can-i` is critical for verifying your work without actually switching identity.
- ServiceAccount subjects use the format `namespace:name` — e.g., `--serviceaccount=rbac-test:app-sa`.
- Common built-in ClusterRoles: `view` (read-only), `edit` (read-write), `admin` (full namespace admin), `cluster-admin` (superuser).

## Cleanup

```bash
kubectl delete namespace rbac-test
kubectl delete clusterrole node-reader
kubectl delete clusterrolebinding app-sa-node-reader
```
