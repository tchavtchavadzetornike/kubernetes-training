# Module 7: Health Probes

## 🎯 Goal

- Tell Kubernetes how to check if a container is **ready** and **alive**
- Use all three probe types: **TCP** (frontend), **HTTP** (backend), **command** (database)
- Break probes on purpose and watch how Kubernetes reacts

## 📖 Concept

"Running" only means *the process has started*. It doesn't mean the app actually works.
**Probes** let Kubernetes check that for real:

| Probe | Question it answers | When it fails, Kubernetes… |
|---|---|---|
| **startupProbe** | "Has the app finished starting?" | …waits. Other probes only begin once this one succeeds |
| **readinessProbe** | "Can this Pod handle traffic **right now**?" | …removes the Pod from the Service. **No restart** |
| **livenessProbe** | "Is the process still healthy, or stuck?" | …**restarts** the container |

```mermaid
flowchart LR
    S[Service] -->|only Ready Pods| P1[Pod ✅ ready]
    S -.x|removed from endpoints| P2[Pod ❌ not ready]
    K[kubelet] -->|liveness fails 3x| R[🔄 restart container]
```

How a probe checks:

| Type | Succeeds when… | We use it for |
|---|---|---|
| `tcpSocket` | the port accepts a connection | frontend (`9080`) |
| `httpGet` | the response status is 200–399 | backend (`/api/...` on `8080`) |
| `exec` | the command exits with code `0` | database (`pg_isready`) |

Timing fields: `initialDelaySeconds` (wait before the first check), `periodSeconds` (how often), `failureThreshold` (how many failures in a row count as "failed", default `3`).

## 🛠️ Steps

> `cd 07-probes`

### Step 0: Start from a known state

These files contain the full app (result of modules 5 + 6) **without probes**:

```bash
kubectl apply -f todo-app-database.yaml
kubectl apply -f todo-app-deployment.yaml
kubectl get pods
```

> Coming from module 6? This only updates what you already have. Coming from module 5 with a database **Deployment**? Delete it first:
> `kubectl delete deployment todo-app-database`

### Step 1: Frontend with TCP probes

1. In [`todo-app-deployment.yaml`](todo-app-deployment.yaml), add to the **frontend** container (same indentation as `ports:`):

    ```yaml
              readinessProbe:
                tcpSocket:
                  port: 9080
                periodSeconds: 5
              livenessProbe:
                tcpSocket:
                  port: 9080
                initialDelaySeconds: 10
                periodSeconds: 10
    ```

2. Apply and check that the frontend is `1/1 Running`:

    ```bash
    kubectl apply -f todo-app-deployment.yaml
    kubectl get pods -w
    ```

3. 🧪 **Break the readinessProbe:** change its port to `9999`, apply, and watch:

    ```bash
    kubectl apply -f todo-app-deployment.yaml
    kubectl get pods -w
    ```

    ✅ **Expected result:** the new frontend Pod stays `0/1 Running`, never Ready.
    The old Pod keeps running. **The rolling update waits, so your app stays online!** That's readiness protecting you.

    ```bash
    kubectl describe pod -l app.kubernetes.io/component=frontend | grep -A3 Readiness
    ```

4. Fix the readiness port back to `9080` and apply.

5. 🧪 **Break the livenessProbe:** change its port to `9999`, set `initialDelaySeconds: 5` and `periodSeconds: 5`, apply, and watch for 1–2 minutes:

    ```bash
    kubectl get pods -w
    ```

    ✅ **Expected result:** the `RESTARTS` counter goes up: 1, 2, 3, … and eventually `CrashLoopBackOff`.
    `kubectl describe pod ...` shows `Liveness probe failed ... Container frontend failed liveness probe, will be restarted`.

6. Restore the correct liveness values (`9080`, `10`, `10`), apply, and verify the frontend is `1/1 Running` again.

### Step 2: Backend with HTTP probes

The backend API:

| Endpoint | Returns | Needs the database? |
|---|---|---|
| `GET /api/info` | `We <3 Kubernetes` | ❌ no |
| `GET /api/task` | list of todos | ✅ yes |
| `POST /api/task` | creates a todo | ✅ yes |
| `DELETE /api/task/{id}` | deletes a todo | ✅ yes |

1. Think first 🤔: which endpoint fits **readiness** ("can I serve todos?"), and which fits **liveness** ("is the Java process alive?")?

    <details>
    <summary>💡 Answer</summary>

    - **readiness → `/api/task`**: if the database is down, this Pod can't serve todos, so take it out of the Service.
    - **liveness → `/api/info`**: doesn't depend on the database. If you used `/api/task` for liveness, a database outage would make Kubernetes **restart all backends in a loop**, which doesn't fix anything.

    > **Rule of thumb:** liveness checks only the container itself, never its dependencies.

    </details>

2. Java apps start slowly. A `startupProbe` gives the backend time to boot before liveness can kill it. Add to the **backend** container:

    ```yaml
              startupProbe:
                httpGet:
                  path: /api/info
                  port: 8080
                periodSeconds: 5
                failureThreshold: 30     # up to 30 x 5s = 150s to start
              readinessProbe:
                httpGet:
                  path: <READINESS_PATH>
                  port: 8080
                periodSeconds: 10
              livenessProbe:
                httpGet:
                  path: <LIVENESS_PATH>
                  port: 8080
                periodSeconds: 20
    ```

3. Apply and watch the backend become `1/1`:

    ```bash
    kubectl apply -f todo-app-deployment.yaml
    kubectl get pods -w
    ```

4. Check the endpoint yourself from inside the backend:

    ```bash
    kubectl exec deploy/todo-app-backend -- curl -s -i localhost:8080/api/info
    ```

    ✅ **Expected result:** `HTTP/1.1 200` and `We <3 Kubernetes`

### Step 3: Database with a command probe

PostgreSQL has a tool, `pg_isready`, that exits with `0` when the database accepts connections.

1. In [`todo-app-database.yaml`](todo-app-database.yaml), add to the **postgres** container:

    ```yaml
              readinessProbe:
                exec:
                  command: ["sh", "-c", "pg_isready -U \"$POSTGRES_USER\" -d \"$POSTGRES_DB\" -h 127.0.0.1"]
                initialDelaySeconds: 5
                periodSeconds: 10
              livenessProbe:
                exec:
                  command: ["sh", "-c", "pg_isready -U \"$POSTGRES_USER\" -d \"$POSTGRES_DB\" -h 127.0.0.1"]
                initialDelaySeconds: 30
                periodSeconds: 20
    ```

    > We run it through `sh -c` so that `$POSTGRES_USER` and `$POSTGRES_DB` are replaced with the container's environment variables.

2. Apply and verify:

    ```bash
    kubectl apply -f todo-app-database.yaml
    kubectl rollout status statefulset todo-app-database
    kubectl exec todo-app-database-0 -- pg_isready -h 127.0.0.1
    ```

    ✅ **Expected result:** `127.0.0.1:5432 - accepting connections`

### Step 4: See readiness in action across the whole app

1. Stop the database (the data stays on the PVC):

    ```bash
    kubectl scale statefulset todo-app-database --replicas=0
    ```

2. Wait ~30 seconds, then:

    ```bash
    kubectl get pods
    kubectl describe service todo-app-backend | grep Endpoints
    ```

    ✅ **Expected result:** the backend becomes `0/1` (not ready, because `/api/task` fails) but is **not restarted** (`/api/info` still works). The backend Service has **no endpoints** (`Endpoints:` is empty).

3. Start the database again and watch everything recover by itself:

    ```bash
    kubectl scale statefulset todo-app-database --replicas=1
    kubectl get pods -w
    ```

    > If the backend stays `0/1` for more than a minute, it didn't reconnect to the database by itself.
    > Restart it with `kubectl rollout restart deployment todo-app-backend`.

## 🏁 Checkpoint

```bash
kubectl get pods
```

- [ ] All Pods `1/1 Running`, with no restarts that keep counting up
- [ ] Frontend: TCP probes · Backend: HTTP probes · Database: exec probes

## 🤔 Questions

1. Readiness fails. What does Kubernetes do? And when liveness fails?
2. Why is it dangerous to check the database in the backend's **liveness** probe?
3. What's the purpose of a `startupProbe`?

## 📚 Links

- [Liveness, Readiness and Startup Probes](https://kubernetes.io/docs/concepts/configuration/liveness-readiness-startup-probes/)
- [Configure probes (tutorial)](https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/)

➡️ Next: [Module 8: Jobs & CronJobs](../08-jobs/README.md)
