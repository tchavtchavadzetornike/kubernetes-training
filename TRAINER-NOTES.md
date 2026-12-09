# Trainer Notes

> This file and the `solutions/` folder exist **only on the `trainer` branch**.
> Participants work on `main`. To hand out a solution during the training:
> `git checkout trainer -- solutions/03-networking` (or share the file directly).

---

## ✅ Before the training (day before)

> **Cluster:** EKS in the company AWS account, see [`cluster/README.md`](cluster/README.md).
> `terraform apply` in `cluster/terraform/` handles namespaces, kubeconfigs, Traefik, the default StorageClass and quotas.
> The table below is what to double-check afterwards.

| Check | How |
|---|---|
| One namespace + kubeconfig per participant | kubeconfig with `namespace:` already set in its context |
| Participants can create the resources used here | `deployments, statefulsets, services, secrets, configmaps, pvc, jobs, cronjobs, ingressroutes, middlewares` (Traefik CRDs!) in their namespace |
| Traefik CRDs use `traefik.io/v1alpha1` | `kubectl get crd ingressroutes.traefik.io`. On very old Traefik (< 2.10) only `traefik.containo.us/v1alpha1` exists → change `apiVersion` in `03-networking/todo-app-ingress.yaml` |
| A default StorageClass exists | `kubectl get storageclass`: one must be marked `(default)`, otherwise PVCs stay `Pending` forever |
| Nodes are **amd64** | The `ikirakosyan/demo_*` images are amd64-only. On arm64 nodes the backend (Java 11) hangs under emulation |
| Docker Hub pulls work | `postgres:16`, `busybox:1.36`, `ikirakosyan/demo_*` come from Docker Hub (anonymous rate limit: 100 pulls / 6h per IP) |
| Know the ingress host | Replace `<TRAINING_HOST>` when you announce it, e.g. write it on the whiteboard |
| Dry run | Do the whole training once yourself in a test namespace (≈ 2h) |

---

## 🗓️ Suggested agenda (single-day variant, ≈ 4.5 h). The 2-day schedule (Thu/Fri 12:00–19:00) is in the slides

| Time | Block |
|---|---|
| 0:00 | Intro: what is Kubernetes, architecture slide, the Todo app (show the diagram in the main README) |
| 0:15 | Module 0 Setup + Module 1 Pods |
| 0:50 | Module 2 Deployments |
| 1:15 | ☕ Break |
| 1:25 | Module 3 Networking (the hardest one: take your time) |
| 2:05 | Module 4 Configuration |
| 2:30 | ☕ Break |
| 2:40 | Module 5 Persistence |
| 3:20 | Module 6 StatefulSets |
| 3:45 | Module 7 Probes |
| 4:15 | Module 8 Jobs (can be skipped / homework if time is short) |
| 4:35 | Wrap-up, questions, cleanup |

---

## Module notes & answers

### Module 1: Pods
- **Intentional bug:** `demo_backend:1.0.0` doesn't exist → `ImagePullBackOff`. Fix: `0.3.0`.
  (In the old student repo the bug had accidentally been fixed already, so the exercise didn't work.)
- `kubectl apply` on the existing Pod with only the image changed would actually work (image is one of the few mutable Pod fields), but we teach delete + apply because it always works.
- **Answers:** 1) `kubectl describe pod` → Events. 2) Containers in a Pod share one network namespace. 3) A bare Pod does **not** come back. That's the bridge to module 2.

### Module 2: Deployments
- Common mistake: labels changed in `selector` but not in `template.metadata.labels` → `selector does not match template labels`.
- Why the frontend needs `hostAliases`: nginx config contains `upstream todo-backend { server todo-app-backend ... }`. nginx resolves upstream names **at startup** → without the name, `host not found in upstream` → CrashLoopBackOff.
- **Answers:** 4) Each backend replica has its own in-memory list. Requests are load-balanced, so todos seem to "jump around". Great hook for module 5.

### Module 3: Networking
- Frontend nginx proxies `/api/*` to **`http://todo-app-backend` (port 80)**. That's why the backend Service **must** be called `todo-app-backend` with `port: 80`.
- The frontend image (0.8.0) ships with a relative `<base href="">`, so it works under the sub-path. The old `BASE_HREF` env variable has no effect with this image and was removed. The URL **must end with `/`**, otherwise assets are loaded from the host root.
- Path = namespace name → guaranteed unique in the cluster, no more "pick a unique name" confusion.
- If the ingress fails for someone: `kubectl port-forward svc/todo-app-frontend 8080:80` (Plan B in the README).
- **Answers:** 2) Selector ↔ labels, then `targetPort` ↔ `containerPort`. 4) Same as module 2 Q4.

### Module 4: Configuration
- `TODO_APP_SECURITY_ENABLED` only prints a log line. The real switch is `TODO_APP_AUTH`. We keep both for compatibility with the original exercise.
- Browsers cache basic-auth → tell people to use a private window.
- Step 3 (Secret change needs restart) is new and usually an "aha" moment.

### Module 5: Persistence
- Database Secret now uses `stringData` (readable), and `strategy: Recreate` on the DB Deployment (avoids two Postgres on one RWO volume).
- Service is called `todo-app-database`, matching the JDBC URL `jdbc:postgresql://todo-app-database:5432/kubernetestraining`.
- Step 3 (DB restart **without** volume): the app returns `500` (`SQLGrammarException`). Not dead connections: the new DB is empty and the **tables** are gone. Liquibase only creates them at backend start → `rollout restart deployment todo-app-backend`. With the PVC (step 6) the backend reconnects by itself (tested).
- Without probes, `rollout status` returns before Java is up (~20–60 s). Fast participants get `curl: (7)` in modules 1–3: tell them to wait for `Started` in the logs.
- Upgraded `postgres:11.2` → `postgres:16`. ⚠️ Don't use `postgres:18+`: its data directory moved to `/var/lib/postgresql/18/docker`, so the mount path would need to change.
- **Answers:** 2) Avoid two Postgres processes on the same data directory / RWO multi-attach.

### Module 6: StatefulSets
- `serviceName` was missing in the old file (required on older Kubernetes versions, so it's added for compatibility).
- Volume claim template named `data` → PVC `data-todo-app-database-0`.
- **Answers:** 3) No. Replicas are independent Postgres servers without replication. Use an operator (CloudNativePG, Zalando, …) or a managed DB.

### Module 7: Probes
- Rewritten to use the participants' **own** app (same names and labels as before), so Services + IngressRoute keep working. The old version used different labels (`company-app`), which broke the Service selectors.
- Backend: `startupProbe` instead of `initialDelaySeconds: 60`.
- Readiness `/api/task` (needs DB) vs. liveness `/api/info` (doesn't): the key learning.
- Step 4 (scale DB to 0) shows readiness across the whole chain: backend 0/1, no restarts, Service without endpoints.

### Module 8: Jobs & CronJobs
- Added a plain `Job` (parallelism/completions) and `kubectl create job --from=cronjob/...`.
- Defaults: `successfulJobsHistoryLimit: 3`, `failedJobsHistoryLimit: 1`.
- **Answers:** 2) Jobs need the Pod to *end*. `Always` would restart it forever. 3) `Forbid` (never two backups in parallel).

---

## What changed compared to the original repo

| Area | Before | Now |
|---|---|---|
| Structure | 8 folders, README only partly consistent | 0–8 + cheatsheet + troubleshooting, same layout in every module |
| Commands | mix of `create` / `apply` | always `apply` |
| Labels | `app.kubernetes.io/*` and `company-app/typ` mixed | `app.kubernetes.io/name` + `component` everywhere |
| Module 1 bug | already fixed in student repo → nothing to debug | `1.0.0` bug restored |
| Module 3 "deploy solution of task 2" | pointed to the incomplete template | each module ships its own starting files |
| Ingress | `%PLACEHOLDER%` syntax, "unique name" guesswork | namespace as path, `<PLACEHOLDER>` everywhere, port-forward fallback |
| Secrets | raw base64 for DB | `stringData` for DB, base64 practice in module 4 |
| StatefulSet | missing `serviceName`, wrong indentation in README example | fixed |
| Probes | separate demo app with other labels, DB probe never explained | own app, all 3 probe types, startupProbe |
| Jobs | CronJob only | Job + CronJob + concurrency |
| Docs links | Kubernetes v1.27 API reference, outdated `extensions/v1beta1` | current docs |
| Language | German cheatsheet | English everywhere |
| Help | none | expected output after every step, collapsible hints, questions, troubleshooting table |

---

## ⚠️ Security note

`tasks-tutor/Full-Demo/docker_exx_secret.yml` (old tutor archive) contains a registry `.dockercfg` Secret that appears to include **real GitLab registry credentials**. It was intentionally **not** copied into this repository. If that archive was ever shared, consider asking the owner to rotate the token.
