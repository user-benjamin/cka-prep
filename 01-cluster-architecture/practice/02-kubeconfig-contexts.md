# Practice: kubeconfig and Contexts

**Objective**: Navigate and manipulate kubeconfig files — switching contexts, setting namespaces, and merging configs.

**Time**: ~15 minutes

---

## Tasks

### 1. Inspect the current kubeconfig

```bash
kubectl config view
kubectl config view --minify          # only the current context
kubectl config view --raw             # includes base64-decoded certs
```

Identify the three sections:
- `clusters` — API server endpoints and CA certs
- `users` — credentials (client cert, token, etc.)
- `contexts` — named combinations of cluster + user + namespace

### 2. Show and switch contexts

```bash
# List all contexts
kubectl config get-contexts

# Show current context
kubectl config current-context

# Switch to a different context
kubectl config use-context <context-name>
```

### 3. Set a default namespace for a context

The exam often has you working in a specific namespace. Setting it on the context avoids typing `-n <ns>` on every command.

```bash
kubectl config set-context --current --namespace=kube-system

# Verify
kubectl config view --minify | grep namespace
```

Reset when done:
```bash
kubectl config set-context --current --namespace=default
```

### 4. Create a new context manually

```bash
# Add a new cluster entry
kubectl config set-cluster dev-cluster \
  --server=https://192.168.1.100:6443 \
  --certificate-authority=/path/to/ca.crt

# Add a new user entry (using a token)
kubectl config set-credentials dev-user \
  --token=<bearer-token>

# Create a context combining them
kubectl config set-context dev-context \
  --cluster=dev-cluster \
  --user=dev-user \
  --namespace=development

# Switch to it
kubectl config use-context dev-context
```

### 5. Use a non-default kubeconfig file

```bash
# Via flag (one-off)
kubectl --kubeconfig=/path/to/other-config get nodes

# Via environment variable (session-wide)
export KUBECONFIG=/path/to/other-config

# Merge two kubeconfig files
export KUBECONFIG=~/.kube/config:/path/to/other-config
kubectl config view --merge --flatten > ~/.kube/merged-config
```

### 6. Delete a context

```bash
kubectl config delete-context <context-name>
kubectl config delete-cluster <cluster-name>
kubectl config delete-user <user-name>
```

---

## Verification Checklist

- [ ] Can list all contexts with `get-contexts`
- [ ] Can switch context and verify with `current-context`
- [ ] Can set a default namespace on the current context
- [ ] Know how to point kubectl at an alternate kubeconfig file

---

## Exam Tips

- **Speed trick**: `kubectl config set-context --current --namespace=<ns>` saves you from typing `-n` repeatedly — do this first when a question tells you to work in a specific namespace.
- The kubeconfig file is at `~/.kube/config` by default. On the exam nodes, the path may differ — check `$KUBECONFIG` or `--kubeconfig` flag.
- `kubectl config view --minify` shows only what's active — useful for quickly confirming your current context settings.
