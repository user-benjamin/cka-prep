# Solutions for JSONPath Practice Lab

Below are the suggested JSONPath expressions for each task.

1.  **Pod Names**: `{.items[*].metadata.name}`
2.  **Container Images**: `{.spec.containers[*].image}`
3.  **Port Extraction**: `{.spec.containers[?(@.name=="nginx")].ports[0].containerPort}`
4.  **Env Variable**: `{.spec.containers[0].env[?(@.name=="POSTGRES_PASSWORD")].value}`
5.  **Labels**: `{.metadata.labels}`
6.  **Service Type**: `{.spec.type}`
7.  **NodePort**: `{.spec.ports[0].nodePort}`
8.  **Deployment Containers**: `{.spec.template.spec.containers[*].name}`
9.  **Resource Limits**: `{.spec.template.spec.containers[?(@.name=="auth-app")].resources.limits.cpu}`
10. **ConfigMap Key Lookup**: `{.data.ui\.properties}`
11. **Namespace Labels**: `{.metadata.labels.purpose}`
12. **Node Names**: `{.items[*].metadata.name}`
13. **Node IP**: `{.items[0].status.addresses[?(@.type=="InternalIP")].address}`
14. **Node OS**: `{.items[*].status.nodeInfo.osImage}`
15. **Filtering by Label**: `{.items[?(@.metadata.labels.tier=="frontend")].metadata.name}`
16. **Replica Count**: `{.spec.replicas}`
17. **Pod UID**: `{.metadata.uid}`
18. **Secret Creation**: `{.metadata.creationTimestamp}`
19. **Nested Loops**: `{range .items[*]}{range .spec.containers[*]}{.name}{"\n"}{end}{end}`
20. **Pod Status**: `{.status.phase}`
