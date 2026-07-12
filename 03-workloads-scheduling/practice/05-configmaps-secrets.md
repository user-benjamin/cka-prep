# Practice: ConfigMaps and Secrets

**Objective**: Create ConfigMaps and Secrets, then consume them as environment variables and as mounted files — an explicit CKA blueprint item ("use ConfigMaps and Secrets to configure applications").

**Time**: ~20 minutes

**Prerequisites**: A running kind cluster.

---

## Setup

```bash
kubectl create namespace cfg-lab
kubectl config set-context --current --namespace=cfg-lab
```

---

## Tasks

### 1. Create a ConfigMap (three ways)

```bash
# From literals
kubectl create configmap app-cfg \
  --from-literal=LOG_LEVEL=debug \
  --from-literal=MAX_CONN=100

# From a file (key = filename, value = contents)
printf "color=blue\nsize=large\n" > app.properties
kubectl create configmap file-cfg --from-file=app.properties

kubectl get cm
kubectl describe cm app-cfg
```

### 2. Create a Secret

```bash
kubectl create secret generic db-cred \
  --from-literal=DB_USER=admin \
  --from-literal=DB_PASSWORD=s3cret

# Values are base64, NOT encrypted:
kubectl get secret db-cred -o jsonpath='{.data.DB_PASSWORD}' | base64 -d; echo
```

### 3. Consume as environment variables

```yaml
# env-pod.yaml
apiVersion: v1
kind: Pod
metadata:
  name: env-pod
spec:
  restartPolicy: Never
  containers:
  - name: app
    image: busybox
    command: ["sh", "-c", "env | sort; sleep 3600"]
    env:
    - name: DB_PASSWORD              # single key from a Secret
      valueFrom:
        secretKeyRef:
          name: db-cred
          key: DB_PASSWORD
    envFrom:
    - configMapRef:                  # ALL keys from a ConfigMap
        name: app-cfg
```

```bash
kubectl apply -f env-pod.yaml
kubectl exec env-pod -- sh -c 'echo "$LOG_LEVEL / $MAX_CONN / $DB_PASSWORD"'
# debug / 100 / s3cret
```

### 4. Consume as mounted files

```yaml
# vol-pod.yaml
apiVersion: v1
kind: Pod
metadata:
  name: vol-pod
spec:
  containers:
  - name: app
    image: busybox
    command: ["sh", "-c", "sleep 3600"]
    volumeMounts:
    - name: cfg
      mountPath: /etc/config          # each ConfigMap key -> a file here
      readOnly: true
    - name: sec
      mountPath: /etc/secret
      readOnly: true
  volumes:
  - name: cfg
    configMap:
      name: file-cfg
  - name: sec
    secret:
      secretName: db-cred
```

```bash
kubectl apply -f vol-pod.yaml
kubectl exec vol-pod -- ls /etc/config /etc/secret
kubectl exec vol-pod -- cat /etc/config/app.properties
kubectl exec vol-pod -- cat /etc/secret/DB_USER; echo
```

### 5. Mount a single key to a specific path

```yaml
  volumes:
  - name: cfg
    configMap:
      name: app-cfg
      items:
      - key: LOG_LEVEL
        path: log-level.conf        # only this key, at /etc/config/log-level.conf
```

### 6. Observe the immutability caveat

- **Env vars** from ConfigMaps/Secrets are read **once at container start** — editing the ConfigMap does *not* update a running pod's env; it needs a restart.
- **Mounted volumes** are updated automatically (eventually) by the kubelet — good for config files an app re-reads.

```bash
kubectl edit cm file-cfg     # change a value
# wait ~60s, then:
kubectl exec vol-pod -- cat /etc/config/app.properties   # reflects the change
```

### 7. Clean up

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace cfg-lab
```

---

## Verification Checklist

- [ ] Created ConfigMaps from literals and from a file
- [ ] Created a Secret and decoded a value (understand it's base64, not encrypted)
- [ ] Injected a single Secret key with `secretKeyRef` and a whole ConfigMap with `envFrom`
- [ ] Mounted a ConfigMap and a Secret as files
- [ ] Mounted a single key to a custom path with `items`
- [ ] Know env vars need a restart to pick up changes; mounted volumes update live

---

## Exam Tips

- `envFrom` + `configMapRef` injects **all** keys as env vars in one block — much faster than listing each `valueFrom`.
- Generate the manifest fast: `kubectl create cm x --from-literal=k=v $do` and `kubectl create secret generic x --from-literal=k=v $do`.
- Secrets are only base64-encoded at rest by default — never treat `kubectl get secret -o yaml` output as safe to share.
- Remember the update behavior split: **env = restart required**, **volume mount = auto-updates**. A question about "config change not taking effect" is usually the env-var case.
- For a pod that must not mount the default ServiceAccount token, set `automountServiceAccountToken: false` (ties back to [01-cluster-architecture example Q7](../../01-cluster-architecture/example-questions/questions.md)).
