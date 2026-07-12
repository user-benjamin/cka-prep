# Practice: Certificate Management

**Objective**: Inspect Kubernetes PKI certificates, check expiration, and renew them with `kubeadm certs`.

**Time**: ~15 minutes

**Prerequisites**: A running kind cluster (see [labs/01-multi-node-cluster-kind.md](../labs/01-multi-node-cluster-kind.md)).

---

## Tasks

### 1. Exec into the control plane container

```bash
docker exec -it cka-practice-control-plane bash
```

Everything below runs inside the container.

### 2. List the cluster's PKI files

```bash
ls /etc/kubernetes/pki/
```

You should see the CA (`ca.crt`/`ca.key`), apiserver certs, front-proxy certs, and the `etcd/` subdirectory with etcd's own CA.

### 3. Check certificate expiration

```bash
kubeadm certs check-expiration
```

This lists every cert kubeadm manages, its expiration date, and whether it's CA-signed or self-signed. On a real exam cluster, this is usually the first command to run when apiserver TLS errors show up in logs.

### 4. Inspect a certificate manually with openssl

```bash
openssl x509 -in /etc/kubernetes/pki/apiserver.crt -noout -text | grep -A2 Validity

# See the Subject Alternative Names (SANs) — useful when diagnosing
# "x509: certificate is valid for X, not Y" errors
openssl x509 -in /etc/kubernetes/pki/apiserver.crt -noout -text | grep -A1 "Subject Alternative Name"
```

### 5. Renew a single certificate

```bash
kubeadm certs renew apiserver

# Renew everything at once
kubeadm certs renew all
```

> `kubeadm certs renew` only regenerates the cert/key files — it does **not** restart the static pods. The kubelet won't pick up the new cert until the pod restarts.

### 6. Restart the affected static pod

Static pods restart automatically if the kubelet detects a manifest change, but a cert renewal doesn't touch the manifest file. Force a restart by moving the manifest out and back:

```bash
mv /etc/kubernetes/manifests/kube-apiserver.yaml /tmp/
sleep 5
mv /tmp/kube-apiserver.yaml /etc/kubernetes/manifests/
```

### 7. Verify the new expiration

```bash
kubeadm certs check-expiration
```

Confirm the `apiserver` row now shows a date ~1 year out.

### 8. Exit and confirm the cluster is still healthy

```bash
exit
kubectl get nodes
kubectl get pods -n kube-system
```

---

## Verification Checklist

- [ ] `kubeadm certs check-expiration` runs and lists all managed certs
- [ ] Can read a cert's validity window and SANs with `openssl x509`
- [ ] `kubeadm certs renew` used to renew one cert and `all`
- [ ] Understand that renewal alone doesn't restart the pod — the manifest trick or a kubelet restart is needed
- [ ] Cluster remains healthy (`kubectl get nodes` shows `Ready`) after renewal

---

## Exam Tips

- `kubeadm certs check-expiration` is the fastest way to confirm whether an "apiserver unreachable" symptom is actually an expired cert.
- Know the difference between **CA certs** (10-year default validity, rotating them is a much bigger operation) and **leaf certs** (1-year default, what `kubeadm certs renew` targets).
- If you see `x509: certificate has expired or is not yet valid` in kubelet or apiserver logs, that's your cue to reach for this exercise's commands.
- `kubeadm certs renew` requires the old key to still be present — it reuses the existing key by default unless you pass `--use-api`.
