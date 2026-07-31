# JSONPath Practice Lab

This lab contains 20 requirements to practice extracting information from Kubernetes resources using JSONPath.

## Prerequisites

- A running Kubernetes cluster (e.g., `kind`, `minikube`)
- `kubectl` installed

## Setup

Apply the lab resources:

```bash
kubectl apply -f setup.yaml
```

## Tasks

Write a `kubectl` command using `-o jsonpath='...'` to achieve each requirement.

1.  **Pod Names**: List all pod names in the `jsonpath-lab` namespace.
2.  **Container Images**: List all images used by the `web-server` pod.
3.  **Port Extraction**: Get the `containerPort` of the `nginx` container in the `web-server` pod.
4.  **Env Variable**: Get the value of the `POSTGRES_PASSWORD` environment variable in the `db-server` pod.
5.  **Labels**: List the labels of the `db-server` pod.
6.  **Service Type**: Get the `type` of the `db-service` service.
7.  **NodePort**: Get the `nodePort` assigned to the `db-service` service.
8.  **Deployment Containers**: List the names of all containers in the `auth-deployment` template.
9.  **Resource Limits**: Get the CPU limit of the `auth-app` container in the `auth-deployment`.
10. **ConfigMap Key Lookup**: Get the value of the `ui.properties` key in the `app-config` ConfigMap.
11. **Namespace Labels**: Get the value of the `purpose` label of the `jsonpath-lab` namespace.
12. **Node Names**: List the names of all nodes in the cluster.
13. **Node IP**: Get the internal IP address of the first node.
14. **Node OS**: Get the OS image version of all nodes.
15. **Filtering by Label**: List all pods in `jsonpath-lab` that have the label `tier=frontend`.
16. **Replica Count**: Get the number of replicas specified in the `auth-deployment`.
17. **Pod UID**: Get the `uid` of the `web-server` pod.
18. **Secret Creation**: Get the `creationTimestamp` of the `app-secret`.
19. **Nested Loops**: Use nested `range` expressions to list all container names across all pods in the `jsonpath-lab` namespace.
20. **Pod Status**: Get the current `phase` of the `web-server` pod status.

## Verification

You can check your answers using the `check.sh` script.

1. Create a file named `answers.txt`.
2. Put each JSONPath expression (just the part inside the single quotes) on a new line, corresponding to the task number. Keep any quotes and backslashes inside the expression.
3. Run the checker:

```bash
./check.sh
```

---
*Generated as part of CKA preparation.*
