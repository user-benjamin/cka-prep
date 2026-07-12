# Practice: Services and Endpoints

**Objective**: Expose a Deployment with ClusterIP and NodePort, understand `port`/`targetPort`/`nodePort`, and use **Endpoints** to debug the most common Service failure — a selector that matches nothing.

**Time**: ~20 minutes

**Prerequisites**: A running kind cluster.

---

## Setup

```bash
kubectl create namespace svc-lab
kubectl config set-context --current --namespace=svc-lab
```

---

## Tasks

### 1. Deploy a backend that serves on a non-default port

```bash
kubectl create deployment web --image=nginx --replicas=3
# make nginx's containerPort explicit for clarity
kubectl get pods -l app=web -o wide
```

### 2. Expose as ClusterIP

```bash
kubectl expose deployment web --port=80 --target-port=80 --name=web-svc
kubectl get svc web-svc
kubectl get endpoints web-svc        # 3 pod IPs, one per replica
```

`port=80` is the Service's port; `target-port=80` is the container port it forwards to.

### 3. Test it from inside the cluster

```bash
kubectl run -it --rm client --image=busybox:1.28 --restart=Never -- \
  wget -qO- web-svc.svc-lab.svc.cluster.local
# nginx welcome HTML
```

### 4. Break the selector and watch endpoints empty out

```bash
# Point the service at a label no pod has
kubectl patch svc web-svc -p '{"spec":{"selector":{"app":"nope"}}}'
kubectl get endpoints web-svc        # <none> — no pods match
```

```bash
kubectl run -it --rm client --image=busybox:1.28 --restart=Never -- \
  wget -qO- --timeout=3 web-svc.svc-lab || echo "FAILED (no endpoints)"
```

**This is the #1 Service bug: empty endpoints = selector matches no ready pod.** Fix it:

```bash
kubectl patch svc web-svc -p '{"spec":{"selector":{"app":"web"}}}'
kubectl get endpoints web-svc        # back to 3 IPs
```

### 5. Readiness affects endpoints too

A pod only appears in Endpoints when **Ready**. Add a failing readiness probe and watch it drop out:

```bash
kubectl set probe deploy/web --readiness --open-tcp=9999 2>/dev/null || \
kubectl patch deploy web --type=json -p='[{"op":"add","path":"/spec/template/spec/containers/0/readinessProbe","value":{"tcpSocket":{"port":9999},"periodSeconds":3}}]'

kubectl get pods -l app=web          # READY 0/1 as probes fail
kubectl get endpoints web-svc        # shrinks to <none> as pods go NotReady
```

Revert:

```bash
kubectl patch deploy web --type=json -p='[{"op":"remove","path":"/spec/template/spec/containers/0/readinessProbe"}]'
```

### 6. NodePort

```bash
kubectl expose deployment web --port=80 --type=NodePort --name=web-np
kubectl get svc web-np               # note the 3xxxx nodePort
NODEPORT=$(kubectl get svc web-np -o jsonpath='{.spec.ports[0].nodePort}')
echo "nodePort=$NODEPORT"
```

kind nodes are Docker containers, so reach the NodePort via the node's container IP:

```bash
NODEIP=$(kubectl get node cka-practice-worker -o jsonpath='{.status.addresses[?(@.type=="InternalIP")].address}')
docker exec cka-practice-control-plane curl -s $NODEIP:$NODEPORT | head -5
```

### 7. LoadBalancer — expect Pending in kind

```bash
kubectl expose deployment web --port=80 --type=LoadBalancer --name=web-lb
kubectl get svc web-lb
# EXTERNAL-IP stays <pending> — kind has no cloud LB provider
```

> On a real cloud this gets a provisioned external IP. To make it work locally you'd install `cloud-provider-kind` or MetalLB — out of scope here; just know *why* it's pending.

### 8. Clean up

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace svc-lab
```

---

## Verification Checklist

- [ ] Exposed a Deployment as ClusterIP and listed its Endpoints (one IP per ready pod)
- [ ] Reached the Service by DNS name from a busybox pod
- [ ] Broke the selector, saw Endpoints go empty, and connected the failure to it
- [ ] Saw a failing readiness probe drop pods out of Endpoints
- [ ] Created a NodePort and reached it via a node IP
- [ ] Understand why `type: LoadBalancer` stays `<pending>` in kind

---

## Exam Tips

- **`kubectl get endpoints <svc>` is your first move when a Service "doesn't work."** Empty = selector/readiness problem; populated = look at `targetPort`, DNS, or NetworkPolicy instead.
- `port` = Service port, `targetPort` = container port, `nodePort` = per-node port (NodePort only). Mismatched `targetPort` is a silent failure — endpoints exist but connections hang.
- `kubectl expose` reuses the Deployment's selector automatically — faster and less error-prone than hand-writing the selector.
- Only **Ready** pods are endpoints — a Service with all-NotReady backends looks "broken" but is really a readiness/probe issue (ties to [03-workloads/practice/07](../../03-workloads-scheduling/practice/07-multi-container-init-probes.md)).
