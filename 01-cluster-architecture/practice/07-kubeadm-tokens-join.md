# Practice: kubeadm Tokens and the Join Mechanics

**Objective**: Understand how nodes authenticate to join a cluster — bootstrap tokens, discovery hashes, and the `kubeadm join` command — without needing a spare machine.

**Time**: ~10 minutes

**Prerequisites**: A running kind cluster.

> kind clusters are provisioned by kind itself, not by you running `kubeadm join` — so this exercise focuses on the token/hash mechanics you're tested on, not on actually joining a new node. Read the note in the [main README](../../README.md) about this kind limitation.

---

## Tasks

### 1. Exec into the control plane container

```bash
docker exec -it cka-practice-control-plane bash
```

### 2. List existing bootstrap tokens

```bash
kubeadm token list
```

Tokens created during `kubeadm init` expire after 24h by default — on a long-lived kind cluster this list is often empty, which is expected.

### 3. Create a new token and print the full join command

```bash
kubeadm token create --print-join-command
```

This outputs something like:

```
kubeadm join 172.18.0.2:6443 --token abcdef.0123456789abcdef \
  --discovery-token-ca-cert-hash sha256:<64-char-hash>
```

Break down what each piece is doing:
- `172.18.0.2:6443` — the apiserver's advertised address, from the control plane's static pod manifest
- `--token` — a shared secret the new node presents to authenticate its join request (format `<6-char-id>.<16-char-secret>`)
- `--discovery-token-ca-cert-hash` — a hash of the cluster CA's public key, so the joining node can verify it's talking to the real apiserver (protects against MITM during bootstrap)

### 4. Create a token manually with a custom TTL

```bash
kubeadm token create --ttl 2h --description "practice token"
kubeadm token list
```

### 5. Compute the discovery hash yourself

This is the same hash `--print-join-command` computes — worth knowing how to derive it manually in case a question gives you a CA cert but not the full join command:

```bash
openssl x509 -pubkey -in /etc/kubernetes/pki/ca.crt | \
  openssl rsa -pubin -outform der 2>/dev/null | \
  openssl dgst -sha256 -hex | sed 's/^.* //'
```

Compare this output to the hash from step 3 — they should match.

### 6. Delete a token

```bash
kubeadm token delete <token-id>

# Verify
kubeadm token list
```

### 7. (Optional) Generate a join command for a control-plane node specifically

Worker joins only need the apiserver; a new control-plane node also needs the certificate key to decrypt shared PKI material:

```bash
kubeadm init phase upload-certs --upload-certs
# prints a --certificate-key value to pair with kubeadm join --control-plane
```

### 8. Exit

```bash
exit
```

---

## Verification Checklist

- [ ] Can list, create, and delete bootstrap tokens
- [ ] Can explain what the token and discovery hash each protect against
- [ ] Manually derived the discovery-token-ca-cert-hash and matched it against `--print-join-command`
- [ ] Know the extra step (`upload-certs` / `--certificate-key`) required to join a new control-plane node vs. a worker

---

## Exam Tips

- If a question gives you an already-running cluster and asks you to "prepare a join command" or "generate a token," `kubeadm token create --print-join-command` is a one-liner — don't reconstruct it by hand unless asked.
- Tokens expire in 24h by default; if a stale join command fails with an auth error, regenerate the token rather than debugging the hash.
- The discovery hash is tied to the **cluster CA**, not to any individual node — it doesn't change when you rotate leaf certs (see [06-certificate-management.md](./06-certificate-management.md)).
