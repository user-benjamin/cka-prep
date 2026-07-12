# Practice: NetworkPolicies

**Objective**: Write default-deny and selective-allow NetworkPolicies and **actually see them enforced** — which requires a policy-capable CNI.

**Time**: ~30 minutes

**Prerequisites**: kind + the ability to create a second cluster.

> **kind caveat (critical)**: kindnet, kind's default CNI, **does not enforce NetworkPolicies**. On your existing `cka-practice` cluster you can create policies and they'll appear in `kubectl get netpol`, but *no traffic is ever blocked* — which makes them useless for learning. Part 1 spins up a throwaway cluster with Calico so you can watch enforcement for real. Part 2 is the policy authoring you can also do (unenforced) on the main cluster.

---

## Part 1: A cluster that enforces policy (Calico)

```bash
# Create a cluster with the default CNI disabled
cat > /tmp/calico-cluster.yaml <<'EOF'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: netpol
networking:
  disableDefaultCNI: true
  podSubnet: "192.168.0.0/16"     # Calico's default
nodes:
- role: control-plane
- role: worker
EOF
kind create cluster --config /tmp/calico-cluster.yaml

# Install Calico
kubectl --context kind-netpol apply -f https://raw.githubusercontent.com/projectcalico/calico/v3.28.0/manifests/calico.yaml

# Wait for nodes to go Ready (Calico provides pod networking now)
kubectl --context kind-netpol wait --for=condition=ready node --all --timeout=180s
```

Point kubectl at this cluster for the rest of Part 1/2:

```bash
kubectl config use-context kind-netpol
```

## Part 2: Set up test workloads

```bash
kubectl create namespace netpol-lab
kubectl config set-context --current --namespace=netpol-lab

# A backend, and two clients: one "frontend", one "other"
kubectl create deployment backend --image=nginx
kubectl expose deployment backend --port=80
kubectl run frontend --image=busybox:1.28 --labels=role=frontend -- sleep 3600
kubectl run other    --image=busybox:1.28 --labels=role=other    -- sleep 3600
kubectl label deployment backend role=backend
kubectl get pods --show-labels
```

### Baseline: everything can reach backend

```bash
kubectl exec frontend -- wget -qO- --timeout=3 backend && echo "frontend OK"
kubectl exec other    -- wget -qO- --timeout=3 backend && echo "other OK"
# both succeed — no policy yet
```

## Part 3: Default-deny ingress

```yaml
# deny-all.yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-ingress
  namespace: netpol-lab
spec:
  podSelector: {}          # every pod in the namespace
  policyTypes: ["Ingress"]
  # no ingress rules => deny all inbound
```

```bash
kubectl apply -f deny-all.yaml
kubectl exec frontend -- wget -qO- --timeout=3 backend || echo "frontend BLOCKED"
kubectl exec other    -- wget -qO- --timeout=3 backend || echo "other BLOCKED"
# both now BLOCKED — this is real enforcement (Calico)
```

## Part 4: Allow only role=frontend

```yaml
# allow-frontend.yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-frontend
  namespace: netpol-lab
spec:
  podSelector:
    matchLabels:
      role: backend
  policyTypes: ["Ingress"]
  ingress:
  - from:
    - podSelector:
        matchLabels:
          role: frontend
    ports:
    - protocol: TCP
      port: 80
```

```bash
kubectl apply -f allow-frontend.yaml
kubectl exec frontend -- wget -qO- --timeout=3 backend && echo "frontend OK"
kubectl exec other    -- wget -qO- --timeout=3 backend || echo "other STILL BLOCKED"
# frontend allowed, other denied — selective allow works
```

## Part 5: Namespace selectors and the AND/OR gotcha

```yaml
  ingress:
  - from:
    - namespaceSelector:          # SEPARATE list items = OR
        matchLabels: { team: web }
    - podSelector:
        matchLabels: { role: frontend }
```

vs.

```yaml
  ingress:
  - from:
    - namespaceSelector:          # SAME list item = AND
        matchLabels: { team: web }
      podSelector:
        matchLabels: { role: frontend }
```

The first allows (pods in `team=web` namespaces) OR (local `role=frontend` pods). The second allows only `role=frontend` pods **that live in** `team=web` namespaces. This distinction is a favorite exam trap.

## Part 6: Egress default-deny (bonus)

```yaml
spec:
  podSelector: {}
  policyTypes: ["Egress"]
  egress:
  - to: []
    ports:
    - { protocol: UDP, port: 53 }   # allow DNS only
    - { protocol: TCP, port: 53 }
```

Without the DNS allow, pods can't even resolve names — a classic "why is everything broken after I added egress deny" gotcha.

## Part 7: Clean up

```bash
kubectl config use-context kind-cka-practice
kind delete cluster --name netpol
```

---

## Verification Checklist

- [ ] Understand kindnet does NOT enforce policy; created a Calico cluster that does
- [ ] Confirmed baseline open connectivity before any policy
- [ ] Applied a default-deny-ingress and saw all inbound blocked
- [ ] Allowed only `role=frontend` and confirmed `other` stays blocked
- [ ] Can explain the namespaceSelector+podSelector AND vs OR distinction
- [ ] Know egress deny will break DNS unless port 53 is explicitly allowed

---

## Exam Tips

- Policies are **additive allow-lists**: once any policy selects a pod for a direction, that direction defaults to deny and only listed traffic passes. There's no explicit "deny" rule — you deny by *not allowing*.
- `podSelector: {}` = all pods in the namespace. Combined with empty ingress rules = namespace default-deny.
- **AND vs OR**: multiple selectors in **one** `from`/`to` element = AND; multiple **elements** in the list = OR. Read the YAML indentation carefully.
- Egress deny-all silently breaks DNS — always allow UDP/TCP 53 when writing egress policies.
- If policies seem to have no effect, the CNI probably doesn't enforce them (kindnet). On the exam the cluster's CNI *does* enforce — but knowing this saves you from "my policy isn't working" panic in local practice.
