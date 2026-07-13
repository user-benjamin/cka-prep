# Example Exam Questions: Troubleshooting

These questions are written in CKA exam style — imperative, task-based, with a specific context and expected deliverable. Troubleshooting is 30% of the exam, and these scenarios mirror the classic patterns: a broken node, a broken control plane component, a broken workload, and a broken Service.

---

## Question 1 — NotReady Node

**Context**: Cluster `wk8s`. Node `wk8s-node-1` is in state `NotReady`.

**Task**: Investigate why the node is `NotReady` and bring it back to `Ready`. Make the fix permanent (it must survive a reboot).

<details>
<summary>Hints</summary>

- `ssh wk8s-node-1` (on kind: `docker exec -it <node> bash`)
- `systemctl status kubelet` — is it running? is it enabled?
- `journalctl -u kubelet` if it's running but failing
</details>

<details>
<summary>Solution</summary>

```bash
kubectl describe node wk8s-node-1     # Conditions: Kubelet stopped posting node status
ssh wk8s-node-1

systemctl status kubelet              # inactive (dead), disabled
systemctl enable --now kubelet        # start it AND enable on boot ("permanent")
systemctl status kubelet              # active (running)
exit

kubectl get nodes                     # wk8s-node-1 Ready within ~30s
```

If the kubelet is running but the node is still `NotReady`, read `journalctl -u kubelet -n 100` — look for a bad config path, a wrong apiserver address in `/etc/kubernetes/kubelet.conf`, or containerd being down.
</details>

---

## Question 2 — API Server Down

**Context**: Cluster `k8s-prod`, control plane node `controlplane`. After a colleague "tuned some flags," every `kubectl` command fails with `The connection to the server ... was refused`.

**Task**: Diagnose and fix the API server so `kubectl` works again.

<details>
<summary>Hints</summary>

- `kubectl` is useless — work on the node with `crictl` and `journalctl`
- The apiserver is a static pod: `/etc/kubernetes/manifests/kube-apiserver.yaml`
- `crictl ps -a` shows exited containers; `crictl logs` shows why they died
</details>

<details>
<summary>Solution</summary>

```bash
ssh controlplane
crictl ps -a | grep kube-apiserver         # exited / crash-looping, or absent entirely
crictl logs <container-id>                  # e.g. "unknown flag" or a bad value
# If no container exists at all, the manifest may not parse — ask the kubelet:
journalctl -u kubelet | grep -i apiserver | tail -20

vi /etc/kubernetes/manifests/kube-apiserver.yaml   # fix the bad flag/typo
# kubelet notices the file change and recreates the pod automatically

crictl ps | grep kube-apiserver            # wait for Running (can take ~30-60s)
kubectl get nodes                          # works again
```

No `kubectl delete pod` / `systemctl restart` needed — saving the manifest file is the restart.
</details>

---

## Question 3 — CrashLoopBackOff

**Context**: Cluster `wk8s`, namespace `apps`. The deployment `orders-api` shows all pods in `CrashLoopBackOff`.

**Task**: Find the cause from the container's own output and fix the deployment so all replicas are `Running`.

<details>
<summary>Hints</summary>

- The *current* container may have no logs — check the previous instance
- `kubectl logs <pod> --previous`
- Fix the Deployment (the pod template), not the individual pod
</details>

<details>
<summary>Solution</summary>

```bash
kubectl -n apps get pods
kubectl -n apps logs <orders-api-pod> --previous
# e.g. "exec: 'strat-server': executable file not found" — a typo'd command

kubectl -n apps edit deployment orders-api
# fix spec.template.spec.containers[0].command (e.g. strat-server -> start-server)

kubectl -n apps rollout status deployment orders-api
kubectl -n apps get pods                  # all Running
```

Also check `kubectl -n apps describe pod <pod>` — if `Last State` says `OOMKilled`, the fix is raising the memory limit; if events show liveness probe failures, fix the probe.
</details>

---

## Question 4 — Service With No Endpoints

**Context**: Cluster `wk8s`, namespace `web`. The service `frontend-svc` should route to the pods of deployment `frontend`, but requests time out.

**Task**: Fix the service so it serves traffic from the `frontend` pods. Do not modify the deployment.

<details>
<summary>Hints</summary>

- `kubectl get endpoints frontend-svc -n web` — empty?
- Compare the Service's `selector` to the pods' actual labels
- Also compare `targetPort` to the container's port
</details>

<details>
<summary>Solution</summary>

```bash
kubectl -n web get endpoints frontend-svc      # <none> — selector matches nothing
kubectl -n web get pods --show-labels          # pods have app=frontend
kubectl -n web get svc frontend-svc -o yaml | grep -A3 selector
# selector says app=front-end (mismatch)

kubectl -n web edit svc frontend-svc           # fix selector to app=frontend
kubectl -n web get endpoints frontend-svc      # pod IPs appear

# Verify end to end:
kubectl -n web run test --rm -it --image=busybox:1.28 --restart=Never \
  -- wget -qO- --timeout=3 frontend-svc
```

If endpoints exist but traffic still fails, the `targetPort` doesn't match the container port — fix that in the Service too.
</details>

---

## Question 5 — Extract Container Logs

**Context**: Cluster `wk8s`, namespace `apps`. The pod `payment-processor` has restarted several times.

**Task**: Write all log lines containing `ERROR` from the **previous** instance of the `payment-processor` container to `/opt/ans/errors.txt`.

<details>
<summary>Hints</summary>

- `--previous` reads the crashed instance's logs
- Plain shell redirection works for the output file
</details>

<details>
<summary>Solution</summary>

```bash
mkdir -p /opt/ans
kubectl -n apps logs payment-processor --previous | grep ERROR > /opt/ans/errors.txt
cat /opt/ans/errors.txt    # verify it's non-empty and looks right
```
</details>

---

## Question 6 — Pod Stuck Pending

**Context**: Cluster `wk8s`, namespace `apps`. The deployment `analytics` was scaled to 3 replicas, but one pod is stuck `Pending`.

**Task**: Determine why the pod cannot be scheduled and fix it so all 3 replicas run. The cluster's nodes must not be modified.

<details>
<summary>Hints</summary>

- `kubectl describe pod` → Events → `FailedScheduling` tells you the exact reason
- `Insufficient cpu` refers to **requests** vs node *allocatable*, not limits
- `kubectl describe nodes | grep -A6 "Allocated resources"` shows what's left per node
</details>

<details>
<summary>Solution</summary>

```bash
kubectl -n apps describe pod <pending-pod> | grep -A5 Events
# e.g. "0/4 nodes are available: 1 node(s) had untolerated taint
#  {node-role.kubernetes.io/control-plane: }, 3 Insufficient cpu."

kubectl describe nodes | grep -A6 "Allocated resources"   # confirm CPU pressure

# The pod's CPU request is larger than any node's remaining allocatable.
# Since nodes can't be changed, lower the request:
kubectl -n apps edit deployment analytics
# reduce spec.template.spec.containers[0].resources.requests.cpu

kubectl -n apps get pods    # all 3 Running
```

Other `FailedScheduling` causes to recognize instantly: untolerated taints (add a toleration), unmatched `nodeSelector`/affinity (fix labels), and — if the pod is Pending with **no events at all** — the scheduler itself is down.
</details>

---

## Question 7 — Find the Top Resource Consumer

**Context**: Cluster `wk8s`. `metrics-server` is installed. Several pods across the cluster carry the label `app=ingestion`.

**Task**: Find the pod with the label `app=ingestion` consuming the most **CPU** across all namespaces, and write its name to `/opt/ans/top-pod.txt`.

<details>
<summary>Hints</summary>

- `kubectl top pods` accepts `-A`, `-l`, and `--sort-by`
- `--no-headers` makes the output scriptable
</details>

<details>
<summary>Solution</summary>

```bash
kubectl top pods -A -l app=ingestion --sort-by=cpu
# highest is on the first line

kubectl top pods -A -l app=ingestion --sort-by=cpu --no-headers \
  | head -1 | awk '{print $2}' > /opt/ans/top-pod.txt
cat /opt/ans/top-pod.txt
```

(Column 1 is the namespace with `-A`; column 2 is the pod name.)
</details>

---

## Question 8 — Cluster DNS Broken

**Context**: Cluster `wk8s`. Applications report they cannot resolve any service names (e.g. `frontend-svc.web`), though connecting to ClusterIPs directly works.

**Task**: Restore cluster DNS and verify that service names resolve again.

<details>
<summary>Hints</summary>

- DNS = CoreDNS in `kube-system`, behind the `kube-dns` Service
- Check the deployment's replica count and pod health first
- Verify with `busybox:1.28` + `nslookup` (newer busybox has broken nslookup)
</details>

<details>
<summary>Solution</summary>

```bash
kubectl -n kube-system get deploy coredns      # READY 0/0 — scaled to zero
kubectl -n kube-system scale deploy coredns --replicas=2
kubectl -n kube-system get pods -l k8s-app=kube-dns   # Running

# Verify resolution:
kubectl run dns-test --rm -it --image=busybox:1.28 --restart=Never \
  -- nslookup kubernetes.default
```

If CoreDNS is running but crash-looping instead, read its logs (`kubectl -n kube-system logs -l k8s-app=kube-dns`) — a corrupted Corefile (`kubectl -n kube-system get cm coredns -o yaml`) is the classic cause; fix the ConfigMap and `kubectl -n kube-system rollout restart deploy coredns`.
</details>
