# Module 7: Health Probes

## 🎯 Goal

- Tell Kubernetes how to check if a container is **ready** and **alive**
- Use all three probe types: **TCP** (frontend), **HTTP** (backend), **command** (database)
- Break probes on purpose and watch how Kubernetes reacts
- Give each container **requests** and **limits** for CPU and memory, and see what happens when they are wrong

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

These files contain the full app (result of modules 5 + 6). The probes are already in the files, but turned off with `#`. You turn them on step by step:

```bash
kubectl apply -f todo-app-database.yaml
kubectl apply -f todo-app-deployment.yaml
kubectl get pods
```

> Coming from module 6? This only updates what you already have. Coming from module 5 with a database **Deployment**? Delete it first:
> `kubectl delete deployment todo-app-database`

### Step 1: Frontend with TCP probes

1. Open [`todo-app-deployment.yaml`](todo-app-deployment.yaml). In the **frontend** container, under `resources:`, you find a block that starts with `# Step 1`.
   **Remove `# ` at the start of the 9 lines under it.** The frontend container must look like this:

    ```yaml
            - name: frontend
              image: ikirakosyan/demo_frontend:0.8.0
              ports:
                - containerPort: 9080
              resources:
                ...                             # (unchanged, see step 5)
              readinessProbe:                 # "can this Pod get traffic now?"
                tcpSocket:
                  port: 9080                  # OK when port 9080 is open
                periodSeconds: 5              # check every 5 seconds
              livenessProbe:                  # "is the app still OK?" No -> restart the container
                tcpSocket:
                  port: 9080
                initialDelaySeconds: 10       # wait 10 seconds after start before the first check
                periodSeconds: 10
    ```

    `readinessProbe:` and `livenessProbe:` have the same indentation as `ports:` and `resources:`.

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

1. Open [`todo-app-deployment.yaml`](todo-app-deployment.yaml). In the **backend** container, under `resources:`, you find a block that starts with `# Step 2`.
   **Remove `# ` at the start of the 17 lines under it.** The probes of the backend must look like this:

    ```yaml
              startupProbe:                   # "has Java finished starting?" The other probes wait for it
                httpGet:
                  path: /api/info
                  port: 8080
                periodSeconds: 5
                failureThreshold: 30          # up to 30 x 5s = 150s to start
              readinessProbe:                 # "can this Pod serve todos?" Needs the database
                httpGet:
                  path: /api/task
                  port: 8080
                periodSeconds: 10
              livenessProbe:                  # "is the Java program still alive?" Does NOT need the database
                httpGet:
                  path: /api/info
                  port: 8080
                periodSeconds: 20
    ```

2. Look at the two paths 🤔: why `/api/task` for **readiness**, and `/api/info` for **liveness**?

    <details>
    <summary>💡 Answer</summary>

    - **readiness → `/api/task`**: it reads the todos from the database. If the database is down, this Pod can't serve todos, so Kubernetes sends it no traffic.
    - **liveness → `/api/info`**: it doesn't need the database. If you used `/api/task` for liveness, a database outage would make Kubernetes **restart all backends again and again**, and that doesn't fix anything.
    - **startupProbe**: Java starts slowly. Without it, liveness could kill the backend before it has even started.

    > **Rule of thumb:** liveness checks only the container itself, never what it depends on.

    </details>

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

1. Open [`todo-app-database.yaml`](todo-app-database.yaml). In the **postgres** container, under `resources:`, you find a block that starts with `# Step 3`.
   **Remove `# ` at the start of the 10 lines under it.** It must look like this:

    ```yaml
              readinessProbe:                 # "does PostgreSQL accept connections?"
                exec:                         # run this command in the container. Exit code 0 = OK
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

### Step 5: Resources: requests and limits

Your files already have a `resources:` block for each container. Here is what it means.

**Two numbers per container:**

| | `requests` | `limits` |
|---|---|---|
| **Means** | What the container gets **for sure**. Kubernetes **reserves** it | The **maximum**. The container can never use more |
| **Used by** | the **scheduler**: it puts the Pod only on a node that still has this much free | the **node**: it stops the container from using more |
| **Too small** | the node may be too full, the app gets slow | CPU: the app gets **slower** (throttled). Memory: the container is **killed** (`OOMKilled`) and restarted |
| **Too big** | the Pod finds **no node** with that much free: stays `Pending` | wasted: nobody else can plan with it |

> Think of a restaurant. **requests** = the table you reserve: it's yours, even if you don't use all chairs. **limits** = the maximum the kitchen gives you.

**The units:**

| Write | Means |
|---|---|
| `cpu: "1"` | one full CPU (one core) |
| `cpu: 100m` | 100 **milli**-CPU = 0.1 CPU = 10% of one CPU |
| `memory: 512Mi` | 512 mebibytes (about 537 MB) |
| `memory: 1Gi` | 1 gibibyte = 1024Mi |

**How we chose the values:** we measured what each part really uses on our cluster, and added room:

| Container | Really uses | requests | limits |
|---|---|---|---|
| frontend (nginx) | about 5Mi | `50m` CPU, `32Mi` | `200m` CPU, `128Mi` |
| backend (Java) | about 460Mi | `100m` CPU, `512Mi` | `1` CPU, `1Gi` |
| database (PostgreSQL) | about 45Mi | `100m` CPU, `128Mi` | `500m` CPU, `512Mi` |

> **No `resources:` at all?** Then our cluster adds defaults (a `LimitRange`): requests `50m` / `256Mi`, limit `1Gi`. That's what your Pods had until now.
> **The rule:** `requests` must be **less than or equal to** `limits`. Otherwise `kubectl apply` refuses: `must be less than or equal to memory limit`.

1. Check that your containers have their values:

    ```bash
    kubectl describe pod -l app.kubernetes.io/component=backend | grep -A5 "Limits:"
    kubectl describe resourcequota training
    ```

    ✅ **Expected result:**

    ```text
        Limits:
          cpu:     1
          memory:  1Gi
        Requests:
          cpu:      100m
          memory:   512Mi
    ```

    And in the quota, `requests.memory` is about `672Mi` = 512 + 128 + 32 for the 3 containers.

2. 🧪 **Too little memory:** in `todo-app-deployment.yaml`, set the **backend** to `requests: memory: 128Mi` and `limits: memory: 200Mi`. Apply and wait about a minute:

    ```bash
    kubectl apply -f todo-app-deployment.yaml
    kubectl get pods -l app.kubernetes.io/component=backend
    kubectl describe pod -l app.kubernetes.io/component=backend | grep -A3 "Last State:"
    ```

    ✅ **Expected result** (real output from our cluster):

    ```text
    todo-app-backend-57c684bbd4-r856j   0/1   CrashLoopBackOff   3 (15s ago)
        Last State:     Terminated
          Reason:       OOMKilled
          Exit Code:    137
    ```

    Java needs about 460Mi. At 200Mi the node **kills** it (`OOMKilled` = Out Of Memory Killed), Kubernetes starts it again, it gets killed again...
    The old backend Pod keeps running, so the app still works.

3. 🧪 **Too big a request:** set the **frontend** to `cpu: "2"` in **both** `requests` and `limits`. Apply and look:

    ```bash
    kubectl apply -f todo-app-deployment.yaml
    kubectl get pods -l app.kubernetes.io/component=frontend
    kubectl describe pod -l app.kubernetes.io/component=frontend | grep FailedScheduling
    ```

    ✅ **Expected result** (real output):

    ```text
    todo-app-frontend-69d6bcf86b-pdwrz   0/1   Pending
    Warning  FailedScheduling  0/2 nodes are available: 2 Insufficient cpu.
    ```

    Our nodes have 2 CPUs each, and other Pods already reserve some. No node has 2 CPUs **free**, so the Pod waits forever.

4. Put the original values back (frontend: `cpu: 50m` / `200m`, backend: `memory: 512Mi` / `1Gi`) and apply:

    ```bash
    kubectl apply -f todo-app-deployment.yaml
    kubectl get pods
    ```

    ✅ **Expected result:** all Pods `1/1 Running` again.

## 🏁 Checkpoint

```bash
kubectl get pods
```

- [ ] All Pods `1/1 Running`, with no restarts that keep counting up
- [ ] Frontend: TCP probes · Backend: HTTP probes · Database: exec probes
- [ ] Every container has `requests` and `limits`. You saw `OOMKilled` and `Pending`

## 🤔 Questions

1. Readiness fails. What does Kubernetes do? And when liveness fails?
2. Why is it dangerous to check the database in the backend's **liveness** probe?
3. What's the purpose of a `startupProbe`?
4. What is the difference between `requests` and `limits`?
5. A container uses more memory than its limit. What happens? And more CPU than its limit?

## 📚 Links

- [Liveness, Readiness and Startup Probes](https://kubernetes.io/docs/concepts/configuration/liveness-readiness-startup-probes/)
- [Configure probes (tutorial)](https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/)
- [Resource requests and limits](https://kubernetes.io/docs/concepts/configuration/manage-resources-containers/)

➡️ Next: [Module 8: Jobs & CronJobs](../08-jobs/README.md)
