# Practice: Workload Autoscaling (HPA)

**Objective**: Install metrics-server, create a HorizontalPodAutoscaler, drive real load into it, and watch it scale a deployment up and back down. "Configure workload autoscaling" is an explicit item in the current CKA curriculum.

**Time**: ~30 minutes (includes ~5 min of waiting for scale-down)

**Prerequisites**: A running kind cluster.

---

## Part 1: metrics-server (the HPA's data source)

The HPA reads pod CPU/memory usage from the metrics API, served by **metrics-server** — which kind does not ship. Without it, `kubectl top` fails and every HPA shows `<unknown>` targets.

> Already did [02-installation/practice/05](../../02-installation/practice/05-helm-kustomize.md)? Then metrics-server is installed via Helm — verify with `kubectl top nodes` and skip to Part 2.

Manifest-based install (the non-Helm route):

```bash
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml

# kind caveat: kubelets serve self-signed certs, so add --kubelet-insecure-tls
# (not needed on a real/exam cluster)
kubectl -n kube-system patch deployment metrics-server --type=json \
  -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'

kubectl -n kube-system rollout status deployment metrics-server
kubectl top nodes        # works after ~30s of metrics collection
kubectl top pods -A --sort-by=cpu
```

## Part 2: A deployment worth scaling

The official HPA walkthrough image — an Apache/PHP server that burns CPU on every request:

```bash
kubectl create deployment php-apache --image=registry.k8s.io/hpa-example
kubectl set resources deployment php-apache --requests=cpu=200m --limits=cpu=500m
kubectl expose deployment php-apache --port=80
kubectl get pods -l app=php-apache
```

> **CPU requests are mandatory for a CPU-utilization HPA.** Utilization is computed as `actual usage / requested`, so with no request there's no denominator — the HPA reports `<unknown>` and never scales. This is the #1 HPA gotcha.

## Part 3: Create the HPA

The fast imperative way (know this for the exam clock):

```bash
kubectl autoscale deployment php-apache --cpu-percent=50 --min=1 --max=5
kubectl get hpa php-apache
# TARGETS shows cpu: 0%/50% once metrics flow (first ~30s may show <unknown>)
```

The declarative equivalent — recognize this shape, `autoscaling/v2` is current:

```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: php-apache
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: php-apache
  minReplicas: 1
  maxReplicas: 5
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 50
```

`kubectl explain hpa.spec --recursive | head -40` if you forget the paths mid-exam.

## Part 4: Generate load and watch it scale up

Terminal 1 — watch:

```bash
kubectl get hpa php-apache -w
```

Terminal 2 — hammer the service:

```bash
kubectl run load-gen --image=busybox:1.28 --restart=Never \
  -- /bin/sh -c "while true; do wget -q -O- http://php-apache; done"
```

Within a minute or two the watch shows utilization spiking past 50% (often 200%+) and REPLICAS stepping up toward 5. Confirm:

```bash
kubectl get deployment php-apache    # replicas grew
kubectl describe hpa php-apache      # Events: "New size: 4; reason: cpu resource utilization above target"
```

## Part 5: Stop the load and watch scale-down (slowly)

```bash
kubectl delete pod load-gen
kubectl get hpa php-apache -w
```

Utilization drops to 0% almost immediately — **but replicas hold for ~5 minutes** before shrinking. That's the default scale-down *stabilization window* (300s), which prevents flapping when load is spiky. Scale-up has no such delay. Don't mistake the wait for a broken HPA.

## Part 6: Cleanup

```bash
kubectl delete hpa php-apache
kubectl delete svc php-apache
kubectl delete deployment php-apache
```

---

## Exam notes

- `kubectl autoscale deployment <name> --cpu-percent=<n> --min=<n> --max=<n>` is the one-liner; reach for YAML only if the task needs memory metrics or `behavior:` tuning.
- HPA prerequisites checklist when TARGETS shows `<unknown>`: metrics-server running? → `kubectl top pods` works? → target pods have CPU **requests**?
- The HPA changes `spec.replicas` on the Deployment — don't fight it by scaling manually, and note a `kubectl scale` while an HPA is active gets reverted.
- Related but distinct: **VPA** (adjusts requests/limits, not replica count — not installed by default, know it conceptually) and **Cluster Autoscaler** (adds nodes — cloud-only, out of scope for kind).
