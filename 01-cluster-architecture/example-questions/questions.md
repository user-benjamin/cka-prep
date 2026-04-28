# Example Exam Questions: Cluster Architecture

These questions are written in CKA exam style — imperative, task-based, with a specific context and expected deliverable.

---

## Question 1 — etcd Backup

**Context**: You are working on cluster `k8s-prod`. The control plane node is `controlplane`.

**Task**: Take a snapshot of the etcd database and save it to `/opt/backup/etcd-snapshot.db`.

<details>
<summary>Hints</summary>

- etcd TLS certs are at `/etc/kubernetes/pki/etcd/`
- The etcd endpoint is `https://127.0.0.1:2379`
- You need `ETCDCTL_API=3`
</details>

<details>
<summary>Solution</summary>

```bash
ETCDCTL_API=3 etcdctl snapshot save /opt/backup/etcd-snapshot.db \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key

# Verify
ETCDCTL_API=3 etcdctl snapshot status /opt/backup/etcd-snapshot.db --write-out=table
```
</details>

---

## Question 2 — RBAC: Create a Role and Binding

**Context**: Cluster `k8s-dev`, namespace `ci-tools`.

**Task**: A CI pipeline uses the service account `pipeline-sa` in the `ci-tools` namespace. Create a Role named `deployer` that allows `get`, `list`, `create`, `update`, and `delete` on `deployments`. Bind it to `pipeline-sa`.

<details>
<summary>Hints</summary>

- Use `kubectl create role` and `kubectl create rolebinding`
- The resource is `deployments` (not `deployment`)
- ServiceAccount subject format: `--serviceaccount=<namespace>:<name>`
</details>

<details>
<summary>Solution</summary>

```bash
kubectl create role deployer \
  --verb=get,list,create,update,delete \
  --resource=deployments \
  -n ci-tools

kubectl create rolebinding deployer-binding \
  --role=deployer \
  --serviceaccount=ci-tools:pipeline-sa \
  -n ci-tools

# Verify
kubectl auth can-i create deployments -n ci-tools \
  --as=system:serviceaccount:ci-tools:pipeline-sa
```
</details>

---

## Question 3 — kubeconfig Context

**Context**: You have been given a kubeconfig file at `/root/dev-kubeconfig` that has a context named `dev-ctx`.

**Task**: Configure your kubectl to use the `dev-ctx` context from the provided file without modifying `~/.kube/config`. Then list all pods in the `dev-app` namespace using this context.

<details>
<summary>Hints</summary>

- `--kubeconfig` flag or `$KUBECONFIG` env var
- `--context` flag on kubectl commands
</details>

<details>
<summary>Solution</summary>

```bash
# Option A: per-command flag
kubectl --kubeconfig=/root/dev-kubeconfig --context=dev-ctx \
  get pods -n dev-app

# Option B: env var for the session
export KUBECONFIG=/root/dev-kubeconfig
kubectl config use-context dev-ctx
kubectl get pods -n dev-app
```
</details>

---

## Question 4 — Node Maintenance

**Context**: Cluster `k8s-prod`. Node `worker-2` needs emergency maintenance.

**Task**: Safely evict all workloads from `worker-2` and ensure no new pods are scheduled on it. After the "maintenance", bring it back online.

<details>
<summary>Hints</summary>

- `drain` implicitly cordons the node
- Use `--ignore-daemonsets` and `--delete-emptydir-data` flags
- `uncordon` restores schedulability
</details>

<details>
<summary>Solution</summary>

```bash
# Drain (implicitly cordons)
kubectl drain worker-2 --ignore-daemonsets --delete-emptydir-data

# Verify no non-DaemonSet pods remain
kubectl get pods -o wide --all-namespaces | grep worker-2

# ... perform maintenance ...

# Bring back online
kubectl uncordon worker-2
kubectl get nodes  # worker-2 should show Ready
```
</details>

---

## Question 5 — ClusterRole for Non-Namespaced Resources

**Context**: Cluster `k8s-prod`.

**Task**: Create a `ClusterRole` named `node-viewer` that allows `get`, `list`, and `watch` on `nodes`. Bind it to the service account `monitoring-sa` in namespace `monitoring`, cluster-wide.

<details>
<summary>Hints</summary>

- Nodes are cluster-scoped — use `ClusterRole`, not `Role`
- A `ClusterRoleBinding` makes the access cluster-wide
</details>

<details>
<summary>Solution</summary>

```bash
kubectl create clusterrole node-viewer \
  --verb=get,list,watch \
  --resource=nodes

kubectl create clusterrolebinding node-viewer-binding \
  --clusterrole=node-viewer \
  --serviceaccount=monitoring:monitoring-sa

# Verify
kubectl auth can-i list nodes \
  --as=system:serviceaccount:monitoring:monitoring-sa
```
</details>

---

## Question 6 — Identify a Broken Control Plane Component

**Context**: Cluster `k8s-broken`. New pods are stuck in `Pending` indefinitely even though nodes have available capacity.

**Task**: Identify which control plane component is responsible and describe how you would diagnose it.

<details>
<summary>Hints</summary>

- What component is responsible for assigning pods to nodes?
- Check its pod status and logs
</details>

<details>
<summary>Solution</summary>

The **kube-scheduler** assigns pods to nodes. If it is down, pods remain `Pending`.

```bash
# Check scheduler pod
kubectl get pod -n kube-system -l component=kube-scheduler
kubectl describe pod -n kube-system <scheduler-pod>

# Check logs
kubectl logs -n kube-system <scheduler-pod>

# If the pod itself won't start, check the static pod manifest
cat /etc/kubernetes/manifests/kube-scheduler.yaml

# Common issues:
# - Misconfigured flags in the manifest
# - Missing or wrong cert paths
# - Port conflicts (default: 10259)
```

Fix the manifest and the kubelet will restart the scheduler automatically.
</details>

---

## Question 7 — Inspect a ServiceAccount Token

**Context**: Cluster `k8s-dev`.

**Task**: A pod in namespace `app` named `api-server` is using service account `api-sa`. Confirm which service account the pod is using, and identify whether the token is auto-mounted.

<details>
<summary>Solution</summary>

```bash
kubectl describe pod api-server -n app | grep -E "Service Account|automount"

# Or via JSON path:
kubectl get pod api-server -n app \
  -o jsonpath='{.spec.serviceAccountName}'

kubectl get pod api-server -n app \
  -o jsonpath='{.spec.automountServiceAccountToken}'
```

If `automountServiceAccountToken` is absent or `true`, a token is mounted at `/var/run/secrets/kubernetes.io/serviceaccount/token`.
</details>

---

## Scoring Reference

| Question | Topic | Approximate Difficulty |
|----------|-------|------------------------|
| 1 | etcd backup | Medium |
| 2 | RBAC Role + Binding | Easy |
| 3 | kubeconfig | Easy |
| 4 | Node drain/uncordon | Easy |
| 5 | ClusterRole + ClusterRoleBinding | Medium |
| 6 | Control plane troubleshooting | Medium |
| 7 | ServiceAccount inspection | Easy |
