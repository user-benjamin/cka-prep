# Practice: Helm & Kustomize

**Objective**: Install, upgrade, and roll back a real cluster component with Helm, and render environment-specific manifests with Kustomize. "Use Helm and Kustomize to install cluster components" is an explicit item in the current CKA curriculum, and Helm tasks have shown up on the exam since the 2025 refresh.

**Time**: ~35 minutes

**Prerequisites**: A running kind cluster; `helm` installed (`brew install helm`). Kustomize needs no install — it's built into kubectl (`kubectl apply -k`).

---

## Part 1: Helm — repos, charts, values

Vocabulary first: a **chart** is a package of templated manifests, a **repo** hosts charts, a **release** is one installed instance of a chart, and **values** are the parameters that fill the templates.

```bash
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/
helm repo update
helm repo list

helm search repo metrics-server              # what's installable + versions
helm show values metrics-server/metrics-server | head -40   # tunable parameters
```

`helm show values` is how you discover what `--set` keys exist — on the exam, the question usually tells you which values to set.

## Part 2: Install metrics-server (a real cluster component)

metrics-server powers `kubectl top` and the HPA, and kind doesn't ship it — so this install is genuinely useful for [03-workloads-scheduling/practice/08](../../03-workloads-scheduling/practice/08-hpa-autoscaling.md).

> **kind caveat**: kind's kubelets serve self-signed certs, so metrics-server needs the `--kubelet-insecure-tls` flag or it never becomes Ready. On the exam cluster you would *not* need this.

```bash
helm install metrics-server metrics-server/metrics-server \
  --namespace kube-system \
  --set 'args={--kubelet-insecure-tls}'

helm list -n kube-system                     # release, revision 1, status deployed
kubectl -n kube-system rollout status deployment metrics-server
kubectl top nodes                            # works after ~30s of metrics collection
```

## Part 3: Upgrade, history, rollback

```bash
# Upgrade the release with an extra value (note: --set values do NOT carry over
# between upgrades unless you repeat them or use --reuse-values)
helm upgrade metrics-server metrics-server/metrics-server \
  --namespace kube-system \
  --reuse-values \
  --set replicas=2

kubectl -n kube-system get deploy metrics-server    # 2/2
helm history metrics-server -n kube-system          # revision 2

# Roll back to revision 1
helm rollback metrics-server 1 -n kube-system
kubectl -n kube-system get deploy metrics-server    # back to 1/1
helm get values metrics-server -n kube-system       # current user-supplied values
```

**Keep the release installed** — the HPA practice uses it. (If you ever need to remove it: `helm uninstall metrics-server -n kube-system`.)

## Part 4: `helm template` — render without installing

```bash
helm template metrics-server metrics-server/metrics-server \
  --set 'args={--kubelet-insecure-tls}' | head -30
```

This renders the manifests to stdout with no cluster interaction — useful when a task says "generate the manifests a chart would install" or when you want to inspect before installing.

## Part 5: Kustomize — base + overlays

Kustomize layers *patches* over a common **base**, instead of templating. Build the classic dev/prod structure:

```bash
mkdir -p /tmp/kustomize-lab/{base,overlays/dev,overlays/prod}
cd /tmp/kustomize-lab

cat > base/deployment.yaml <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
spec:
  replicas: 1
  selector:
    matchLabels: { app: web }
  template:
    metadata:
      labels: { app: web }
    spec:
      containers:
      - name: nginx
        image: nginx:1.25
EOF

cat > base/kustomization.yaml <<'EOF'
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
- deployment.yaml
EOF

cat > overlays/dev/kustomization.yaml <<'EOF'
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
- ../../base
namePrefix: dev-
namespace: dev
EOF

cat > overlays/prod/kustomization.yaml <<'EOF'
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
- ../../base
namePrefix: prod-
namespace: prod
replicas:
- name: web
  count: 3
images:
- name: nginx
  newTag: "1.26"
EOF
```

### Render and compare

```bash
kubectl kustomize overlays/dev     # dev-web, namespace dev, 1 replica, nginx:1.25
kubectl kustomize overlays/prod    # prod-web, namespace prod, 3 replicas, nginx:1.26
```

Same base, two different results — no template syntax anywhere, just declarative patches.

### Apply and clean up

```bash
kubectl create namespace dev
kubectl create namespace prod
kubectl apply -k overlays/dev
kubectl apply -k overlays/prod
kubectl get deploy -n dev
kubectl get deploy -n prod

# Cleanup
kubectl delete -k overlays/dev
kubectl delete -k overlays/prod
kubectl delete ns dev prod
```

---

## Exam notes

- Helm command set to have cold: `repo add/update`, `search repo`, `show values`, `install`, `upgrade [--reuse-values]`, `list -A`, `history`, `rollback <release> <revision>`, `uninstall`, `template`.
- `helm list -A` finds releases in *any* namespace — a task may say "upgrade the release in namespace X" without naming it exactly.
- Kustomize is invoked through kubectl: `kubectl apply -k <dir>` / `kubectl kustomize <dir>` (render only). The directory must contain a `kustomization.yaml`.
- Kustomization fields worth recognizing on sight: `resources`, `namePrefix`/`nameSuffix`, `namespace`, `replicas`, `images` (retag without touching YAML), `patches`.
