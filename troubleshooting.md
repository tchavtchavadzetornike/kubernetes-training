# Troubleshooting

**The 3 commands that solve 90% of problems:**

```bash
kubectl get pods                  # 1. What is the STATUS?
kubectl describe pod <POD>        # 2. Read the "Events:" at the bottom
kubectl logs <POD> [--previous]   # 3. What did the app itself say?
```

## Pod status

| Status | Meaning | Typical cause → fix |
|---|---|---|
| `ErrImagePull` / `ImagePullBackOff` | The image can't be downloaded | Typo in image name or **tag doesn't exist** → check Docker Hub. Private registry → `imagePullSecrets` missing |
| `CrashLoopBackOff` | The container starts, crashes, and is restarted again and again | Read `kubectl logs <POD> --previous`. Often: missing env variable, wrong config, dependency not reachable, failing liveness probe |
| `CreateContainerConfigError` | Kubernetes can't build the container config | A referenced **Secret / ConfigMap or key doesn't exist** → `kubectl get secrets`, check names and keys |
| `Pending` | No node can run the Pod yet | PVC not bound, not enough CPU/memory → see Events |
| `ContainerCreating` (for a long time) | Waiting for volume or image | Volume can't be attached (e.g. RWO disk still used by another Pod) → see Events |
| `Running` but `0/1` READY | Container runs, but the **readinessProbe** fails | Wrong probe port/path, or app not ready yet (Java needs time) |
| `Completed` | The container finished successfully | Normal for **Jobs**. For a Deployment, the command exits instead of running forever |
| `OOMKilled` | Container used more memory than its limit | Raise `resources.limits.memory` |
| `Terminating` (stuck) | Pod doesn't stop | Wait ~30s. Last resort: `kubectl delete pod <POD> --grace-period=0 --force` |

## Networking

| Symptom | Check |
|---|---|
| `Connection refused` / curl exit code `7` right after a (re)start | The backend (Java) needs 20–60 s to start. Wait for `Started ...` in `kubectl logs -f` |
| `curl: Could not resolve host` | Is the Service name right? Same namespace? `kubectl get svc` |
| `Connection refused` / timeout via a Service | `kubectl describe svc <SVC>` → **Endpoints empty?** → `selector` doesn't match the Pod labels (`kubectl get pods --show-labels`). Or `targetPort` ≠ `containerPort` |
| Browser: `404 page not found` (plain text) | Traefik found no matching route → check `PathPrefix` and `kubectl get ingressroute` |
| Browser: blank page / app doesn't load | URL needs a **trailing `/`**: `http://<host>/<namespace>/` |
| Browser: `Bad Gateway` | IngressRoute points to a wrong Service name or port, or the Service has no endpoints |
| Todos randomly appear and disappear | Several backend replicas with **in-memory** storage, or several independent database replicas |

## Storage

| Symptom | Check |
|---|---|
| PVC `Pending` | Normal until a Pod uses it (`WaitForFirstConsumer`). Still Pending with a Pod? `kubectl describe pvc <PVC>` |
| `Multi-Attach error` | A `ReadWriteOnce` volume is still attached to another Pod/node → use `strategy: Recreate` or a StatefulSet |
| Postgres: `directory ... exists but is not empty` | Missing `subPath: postgres` in the volumeMount |

## YAML / kubectl errors

| Error | Meaning |
|---|---|
| `error converting YAML to JSON: yaml: line X` | Indentation error or a **tab** near line X |
| `unknown field "..."` | Typo in a field name, or the field is at the wrong indentation level |
| `field is immutable` (selector) | You changed `spec.selector` of an existing Deployment → `kubectl delete -f` first, then `apply` |
| `cannot unmarshal bool into ... string` or `...unrecognized type: string` | An env `value:` is not a string. Quote it: `"on"`, `"true"`, `"8080"` |
| `the server doesn't have a resource type "ingressroute"` | Traefik CRDs aren't installed on this cluster → ask the trainer |
| `Forbidden` / `Unauthorized` | Wrong namespace or wrong kubeconfig → see [Module 0](00-setup/README.md) |
