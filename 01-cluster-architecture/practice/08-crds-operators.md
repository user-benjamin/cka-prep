# Practice: CRDs & Operators

**Objective**: Extend the Kubernetes API with your own CustomResourceDefinition, understand why a CRD without a controller is inert, then install a real operator (cert-manager) and watch its reconcile loop turn a custom resource into real cluster state. "Understand CRDs, install and configure operators" is an explicit item in the current CKA curriculum.

**Time**: ~30 minutes

**Prerequisites**: A running kind cluster.

---

## Part 1: What the API already serves

```bash
kubectl api-resources | head -20        # built-in resource types
kubectl get crd                         # custom ones — likely empty on a fresh kind cluster
```

Every row in `api-resources` is a type the apiserver can store and serve. A CRD adds a new row — no recompiling, no plugins; it's just an API object itself.

## Part 2: Create your own CRD

```bash
cat > /tmp/backup-crd.yaml <<'EOF'
apiVersion: apiextensions.k8s.io/v1
kind: CustomResourceDefinition
metadata:
  # must be <plural>.<group>
  name: backups.ops.example.com
spec:
  group: ops.example.com
  scope: Namespaced
  names:
    kind: Backup
    plural: backups
    singular: backup
    shortNames: ["bkp"]
  versions:
  - name: v1
    served: true      # this version is available via the API
    storage: true     # this version is what etcd stores
    schema:
      openAPIV3Schema:
        type: object
        properties:
          spec:
            type: object
            properties:
              source:
                type: string
              schedule:
                type: string
EOF
kubectl apply -f /tmp/backup-crd.yaml
```

The apiserver now serves a brand-new type:

```bash
kubectl get crd backups.ops.example.com
kubectl api-resources | grep -i backup       # there it is, with shortname bkp
kubectl explain backup.spec                  # your schema, in kubectl explain!
```

## Part 3: Create custom resources

```bash
cat > /tmp/db-backup.yaml <<'EOF'
apiVersion: ops.example.com/v1
kind: Backup
metadata:
  name: db-nightly
spec:
  source: postgres://db.internal:5432
  schedule: "0 2 * * *"
EOF
kubectl apply -f /tmp/db-backup.yaml

kubectl get backups          # or: kubectl get bkp
kubectl describe backup db-nightly
```

**Now the key insight: nothing happens.** No backup runs at 2am. No pods appear. The apiserver validated and stored your object — that's *all* a CRD gives you. The thing that watches custom resources and acts on them is a **controller**, and a controller packaged with its CRDs is an **operator**.

## Part 4: Install a real operator — cert-manager

cert-manager watches `Certificate` resources and does real work: generates keys, obtains/renews certs, and stores them in Secrets.

```bash
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.16.2/cert-manager.yaml

# What did that install?
kubectl get crd | grep cert-manager                    # 6 CRDs
kubectl get pods -n cert-manager                       # 3 controllers (wait for Running)
kubectl explain certificate.spec | head -20            # explain works on operator CRDs too
```

## Part 5: Watch the reconcile loop work

Create an `Issuer` (self-signed, no external CA needed) and a `Certificate`, then watch the operator act:

```bash
cat > /tmp/selfsigned.yaml <<'EOF'
apiVersion: cert-manager.io/v1
kind: Issuer
metadata:
  name: selfsigned
  namespace: default
spec:
  selfSigned: {}
---
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: demo-cert
  namespace: default
spec:
  secretName: demo-cert-tls      # the Secret the operator will CREATE
  dnsNames: ["demo.example.com"]
  issuerRef:
    name: selfsigned
EOF
kubectl apply -f /tmp/selfsigned.yaml

kubectl get certificate demo-cert          # READY: True within seconds
kubectl get secret demo-cert-tls           # kubernetes.io/tls — created by the operator
kubectl describe certificate demo-cert     # Events show the issuance steps
```

Contrast with Part 3: your `Backup` sat inert because nothing watched it; `Certificate` produced a real Secret because cert-manager's controller reconciles it. That difference **is** the operator pattern.

## Part 6: Cleanup

```bash
kubectl delete -f /tmp/selfsigned.yaml
kubectl delete -f https://github.com/cert-manager/cert-manager/releases/download/v1.16.2/cert-manager.yaml
kubectl delete backup db-nightly
kubectl delete crd backups.ops.example.com    # deleting a CRD deletes ALL its CRs
```

---

## Exam notes

- Know the CRD anatomy cold: `group`, `names` (kind/plural/singular/shortNames), `scope` (Namespaced|Cluster), `versions[]` with `served`/`storage` and an `openAPIV3Schema`.
- The metadata name **must** be `<plural>.<group>` — a mismatch is a rejected apply, and a plausible exam trap.
- Tasks seen in the wild: "install the operator from this manifest," "create a resource of custom kind X," "list all CRDs of group Y and save to a file":
  ```bash
  kubectl get crd -o name | grep cert-manager.io > /opt/ans/crds.txt
  ```
- `kubectl explain <custom-kind> --recursive` works for any installed CRD — your in-exam docs for unfamiliar operator resources.
- Deleting a CRD cascades: every custom resource of that type is deleted with it.
