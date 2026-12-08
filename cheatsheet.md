# kubectl Cheatsheet

> `<NAME>` = placeholder. Most commands accept a short resource name: `po` (pods), `deploy`, `svc`, `sts`, `pvc`, `cm` (configmap), `ns` (namespace).

## Setup & namespace

| Command | What it does |
|---|---|
| `kubectl config view --minify -o 'jsonpath={..namespace}'; echo` | Show the current namespace |
| `kubectl config set-context --current --namespace=<NS>` | Switch the current namespace |
| `kubectl get <resource> -n <NS>` | Run one command in another namespace |
| `kubectl api-resources` | List all resource types and their short names |
| `kubectl explain deployment.spec.replicas` | Built-in docs for any YAML field |

## Look around

| Command | What it does |
|---|---|
| `kubectl get pods` | List Pods |
| `kubectl get pods -o wide` | …plus Pod IP and node |
| `kubectl get pods --show-labels` | …plus labels |
| `kubectl get pods -l app.kubernetes.io/component=backend` | Filter by label |
| `kubectl get pods -w` | Watch live (`Ctrl+C` to stop) |
| `kubectl get deploy,sts,po,svc,pvc,secret,cronjob,job` | Everything in this training at once |
| `kubectl get events --sort-by=.lastTimestamp` | Recent events in the namespace |
| `kubectl get <resource> <NAME> -o yaml` | Full definition as stored in the cluster |

## Debug

| Command | What it does |
|---|---|
| `kubectl describe pod <POD>` | Details + **Events** (look here first!) |
| `kubectl logs <POD>` | Container logs |
| `kubectl logs <POD> -c <CONTAINER>` | Logs of one container in a multi-container Pod |
| `kubectl logs -f deploy/<DEPLOYMENT>` | Follow logs of a Pod of a Deployment |
| `kubectl logs <POD> --previous` | Logs of the **crashed** previous container |
| `kubectl exec -it <POD> -- sh` | Shell inside a container |
| `kubectl exec deploy/<DEPLOYMENT> -- curl -s <URL>` | Run one command inside a container |
| `kubectl port-forward svc/<SERVICE> 8080:80` | Open `http://localhost:8080` → Service port 80 |
| `kubectl describe svc <SERVICE>` | Check **Endpoints** (empty = selector doesn't match) |

## Create, change, delete

| Command | What it does |
|---|---|
| `kubectl apply -f <FILE>` | Create **or** update from a file (use this by default) |
| `kubectl apply -f <FOLDER>/` | …for every YAML file in a folder |
| `kubectl delete -f <FILE>` | Delete everything defined in a file |
| `kubectl delete pod <POD>` | Delete a Pod (a Deployment recreates it) |
| `kubectl diff -f <FILE>` | Preview what `apply` would change |
| `kubectl edit deploy <NAME>` | Edit live in the cluster (⚠️ not saved in your file) |

## Deployments & scaling

| Command | What it does |
|---|---|
| `kubectl scale deploy <NAME> --replicas=3` | Scale (⚠️ overwritten by the next `apply`) |
| `kubectl rollout restart deploy <NAME>` | Replace all Pods with fresh ones |
| `kubectl rollout status deploy <NAME>` | Wait until a rollout finished |
| `kubectl rollout history deploy <NAME>` | List previous versions |
| `kubectl rollout undo deploy <NAME>` | Go back to the previous version |
| `kubectl set image deploy/<NAME> <CONTAINER>=<IMAGE>:<TAG>` | Change the image (⚠️ not saved in your file) |

## Secrets & base64

| Command | What it does |
|---|---|
| `echo -n 'text' \| base64` | Encode (`-n` = no trailing newline!) |
| `echo 'dGV4dA==' \| base64 -d` | Decode |
| `kubectl get secret <NAME> -o jsonpath='{.data.password}' \| base64 -d` | Read one value of a Secret |
| `kubectl create secret generic <NAME> --from-literal=key=value --dry-run=client -o yaml` | Generate Secret YAML |

## Jobs

| Command | What it does |
|---|---|
| `kubectl create job <NAME> --from=cronjob/<CRONJOB>` | Run a CronJob now |
| `kubectl logs job/<JOB>` | Logs of a Job's Pod |

## YAML reminders

```yaml
key: value            # spaces only, never tabs; indentation = structure
list:
  - item1             # "-" starts a list item
  - item2
quoted: "on"          # quote values like on/off/yes/no/true/123 if they must be strings
---                   # separates multiple resources in one file
```
