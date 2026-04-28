# Lab 02: RBAC Namespace Isolation

**Objective**: Set up two teams (dev and ops) in separate namespaces with strict RBAC policies. Verify isolation using `auth can-i` and impersonation.

**Time**: ~25 minutes

**Prerequisites**: A running cluster (use `kind-config.yaml` from Lab 01, or any running cluster).

---

## Scenario

You have two teams:
- **dev-team**: Can manage deployments and pods in the `dev` namespace only.
- **ops-team**: Can read (not write) pods and nodes across the entire cluster.

You'll create the namespaces, service accounts, roles, and bindings — then verify isolation is enforced.

---

## Part 1: Set Up Namespaces and ServiceAccounts

```bash
kubectl create namespace dev
kubectl create namespace ops

kubectl create serviceaccount dev-sa -n dev
kubectl create serviceaccount ops-sa -n ops
```

---

## Part 2: Dev Team — Namespace-Scoped Role

The dev team needs full CRUD on deployments and pods in `dev`, but nothing else.

### 1. Create the Role

```bash
kubectl create role dev-role \
  --verb=get,list,watch,create,update,patch,delete \
  --resource=pods,deployments,replicasets \
  -n dev
```

### 2. Bind it to dev-sa

```bash
kubectl create rolebinding dev-rb \
  --role=dev-role \
  --serviceaccount=dev:dev-sa \
  -n dev
```

### 3. Verify dev-sa permissions

```bash
# Allowed in dev namespace
kubectl auth can-i create deployments -n dev \
  --as=system:serviceaccount:dev:dev-sa    # yes

kubectl auth can-i delete pods -n dev \
  --as=system:serviceaccount:dev:dev-sa    # yes

# Denied in ops namespace
kubectl auth can-i create deployments -n ops \
  --as=system:serviceaccount:dev:dev-sa    # no

# Denied on cluster-scoped resources
kubectl auth can-i list nodes \
  --as=system:serviceaccount:dev:dev-sa    # no

# Denied on resources not in the role
kubectl auth can-i create secrets -n dev \
  --as=system:serviceaccount:dev:dev-sa    # no
```

---

## Part 3: Ops Team — Cluster-Scoped Read-Only Role

The ops team needs read-only access to pods and nodes across all namespaces.

### 1. Create the ClusterRole

```bash
kubectl create clusterrole ops-reader \
  --verb=get,list,watch \
  --resource=pods,nodes
```

### 2. Bind it cluster-wide to ops-sa

```bash
kubectl create clusterrolebinding ops-crb \
  --clusterrole=ops-reader \
  --serviceaccount=ops:ops-sa
```

### 3. Verify ops-sa permissions

```bash
# Allowed anywhere
kubectl auth can-i list pods -n dev \
  --as=system:serviceaccount:ops:ops-sa    # yes

kubectl auth can-i list pods -n ops \
  --as=system:serviceaccount:ops:ops-sa    # yes

kubectl auth can-i list nodes \
  --as=system:serviceaccount:ops:ops-sa    # yes

# Denied — write operations
kubectl auth can-i delete pods -n dev \
  --as=system:serviceaccount:ops:ops-sa    # no

kubectl auth can-i create deployments -n ops \
  --as=system:serviceaccount:ops:ops-sa    # no
```

---

## Part 4: Cross-Check Isolation

Confirm the two service accounts can't touch each other's resources:

```bash
# dev-sa cannot read ops namespace pods
kubectl auth can-i list pods -n ops \
  --as=system:serviceaccount:dev:dev-sa    # no

# ops-sa cannot create anything in dev namespace
kubectl auth can-i create pods -n dev \
  --as=system:serviceaccount:ops:ops-sa    # no
```

---

## Part 5: Impersonation Test (optional deeper check)

Actually run a pod using the service account's identity:

```bash
# Deploy a pod in dev namespace using dev-sa
kubectl run test-pod --image=bitnami/kubectl \
  -n dev \
  --overrides='{"spec":{"serviceAccountName":"dev-sa"}}' \
  -- sleep 3600

# Exec into it and try operations as the service account
kubectl exec -it test-pod -n dev -- \
  kubectl get pods -n dev    # should work (uses mounted token)

kubectl exec -it test-pod -n dev -- \
  kubectl get pods -n ops    # should fail
```

---

## Verification Checklist

- [ ] dev-sa: can create/delete pods and deployments in `dev` namespace
- [ ] dev-sa: cannot access `ops` namespace or cluster-scoped resources
- [ ] ops-sa: can list pods in any namespace and list nodes
- [ ] ops-sa: cannot create or delete anything
- [ ] Cross-namespace isolation confirmed with `auth can-i`

---

## Cleanup

```bash
kubectl delete namespace dev ops
kubectl delete clusterrole ops-reader
kubectl delete clusterrolebinding ops-crb
```

---

## Key Takeaways

| Binding Type | Role Type | Result |
|---|---|---|
| RoleBinding | Role | Access scoped to one namespace |
| RoleBinding | ClusterRole | ClusterRole permissions scoped to one namespace |
| ClusterRoleBinding | ClusterRole | Access cluster-wide (all namespaces + cluster-scoped resources) |
| ClusterRoleBinding | Role | Not valid — ClusterRoleBinding requires a ClusterRole |
