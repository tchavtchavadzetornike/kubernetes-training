# Module 5: Persistence

## 🎯 Goal

- Prove that containers **lose their data** when they are replaced
- Add a **PostgreSQL** database and connect the backend to it
- Make the database survive restarts with a **PersistentVolumeClaim (PVC)**

## 📖 Concept

A container's filesystem is **temporary**. When the Pod is replaced, everything written inside it is gone.
To keep data, it must live **outside** the container:

```mermaid
flowchart LR
    B[backend] -->|SQL| DB[(postgres Pod)]
    DB -->|volumeMount<br/>/var/lib/postgresql/data| PVC[PVC<br/>1Gi]
    PVC --> PV[(PersistentVolume<br/>real disk)]
```

| Object | Think of it as |
|---|---|
| **PersistentVolume (PV)** | A real disk somewhere (cloud disk, NFS, …). Usually created automatically |
| **PersistentVolumeClaim (PVC)** | Your **request** for a disk: "1 GiB, read-write". Kubernetes binds it to a PV |
| `volumes:` (in the Pod) | "This Pod uses the PVC named X" |
| `volumeMounts:` (in the container) | "…and mounts it at this path" |

We'll move step by step:

| Step | Backend stores data in | Survives backend restart? | Survives DB restart? |
|---|---|---|---|
| 1 | Backend memory | ❌ | n/a |
| 2–3 | PostgreSQL, no volume | ✅ | ❌ |
| 4–5 | PostgreSQL + PVC | ✅ | ✅ |

## 🛠️ Steps

> `cd 05-persistence`

### Step 1: Prove that data is lost

> Lost your setup from day 1? Re-create the Services and your IngressRoute first:
> `kubectl apply -f ../03-networking/todo-app-backend-service.yaml -f ../03-networking/todo-app-frontend-service.yaml -f ../03-networking/todo-app-ingress.yaml` (with the placeholders filled in, or ask the trainer).

1. Make sure the app runs (this switches the module 4 login **off** again, to make testing easier):

    ```bash
    kubectl apply -f todo-app-deployment.yaml
    ```

2. Open the app in the browser and **add 2–3 todos**.
3. Restart the backend. This replaces its Pod(s) with new ones:

    ```bash
    kubectl rollout restart deployment todo-app-backend
    kubectl rollout status deployment todo-app-backend
    ```

4. Refresh the browser.

    ✅ **Expected result:** your todos are **gone**. The backend kept them in memory only.

### Step 2: Add a PostgreSQL database

1. Read and create the three prepared database files:

    ```bash
    kubectl apply -f todo-app-database-secret.yaml
    kubectl apply -f todo-app-database-service.yaml
    kubectl apply -f todo-app-database-deployment.yaml
    ```

2. Wait until the database is running:

    ```bash
    kubectl get pods -l app.kubernetes.io/component=database -w
    ```

3. Now tell the backend **where** the database is. In `todo-app-deployment.yaml`, follow the `TODO` in the backend container and add three environment variables from the Secret `todo-app-database-secret`:

    | Env variable (backend) | Secret key |
    |---|---|
    | `DB_URI` | `POSTGRES_DATABASE_URI` |
    | `DB_USER` | `POSTGRES_USERNAME` |
    | `DB_PW` | `POSTGRES_PASSWORD` |

    <details>
    <summary>💡 Hint: same pattern as module 4</summary>

    ```yaml
              env:
                - name: DB_URI
                  valueFrom:
                    secretKeyRef:
                      name: todo-app-database-secret
                      key: POSTGRES_DATABASE_URI
                - name: DB_USER
                  # ... same for POSTGRES_USERNAME
                - name: DB_PW
                  # ... same for POSTGRES_PASSWORD
    ```

    </details>

4. Apply and check the backend logs:

    ```bash
    kubectl apply -f todo-app-deployment.yaml
    kubectl rollout status deployment todo-app-backend
    kubectl logs -f deploy/todo-app-backend
    ```

    ✅ **Expected result:** after 20–60 seconds, `HikariPool-1 - Start completed`, SQL lines like `CREATE TABLE public.task` (Liquibase creates the tables in PostgreSQL), and finally `Started DemoBackendApplication`. Stop following with `Ctrl+C`.

### Step 3: Test: what survives now?

1. Add some todos in the browser.
2. Restart the **backend**, then refresh the browser:

    ```bash
    kubectl rollout restart deployment todo-app-backend
    ```

    ✅ **Expected result:** todos are **still there**. They're stored in the database now. 🎉

3. Now restart the **database**, wait, then refresh:

    ```bash
    kubectl rollout restart deployment todo-app-database
    kubectl rollout status deployment todo-app-database
    ```

    ✅ **Expected result:** the app shows an **error** (`500` / todos don't load). The database stored its files *inside its own container*, so the new database Pod is completely **empty**: not only the todos, even the **tables** are gone.

4. The backend creates its tables only **when it starts** (with Liquibase). So restart it:

    ```bash
    kubectl rollout restart deployment todo-app-backend
    ```

    ✅ **Expected result:** the app works again, with an **empty** todo list.

### Step 4: Create a PersistentVolumeClaim

1. Read [`todo-app-database-pvc.yaml`](todo-app-database-pvc.yaml), then create it:

    ```bash
    kubectl apply -f todo-app-database-pvc.yaml
    kubectl get pvc
    ```

    ✅ **Expected result:** the PVC `todo-app-database-data` with status `Bound`, or `Pending`.
    `Pending` is fine on many clusters: the disk is only created once a Pod actually uses it (`WaitForFirstConsumer`).

### Step 5: Mount the PVC into PostgreSQL

1. In `todo-app-database-deployment.yaml`, follow the two `TODO`s:
    - in the **container**: mount a volume at `/var/lib/postgresql/data` with `subPath: postgres`
    - in the **Pod spec**: define that volume, pointing to the PVC `todo-app-database-data`

    <details>
    <summary>💡 Hint: where does what go?</summary>

    ```yaml
        spec:
          containers:
            - name: postgres
              # ... image, ports, env ...
              volumeMounts:              # <- belongs to the CONTAINER
                - name: data             #    must match the volume name below
                  mountPath: /var/lib/postgresql/data
                  subPath: postgres
          volumes:                       # <- belongs to the POD (same level as "containers")
            - name: data
              persistentVolumeClaim:
                claimName: todo-app-database-data
    ```

    </details>

    <details>
    <summary>🤔 Why <code>subPath: postgres</code>?</summary>

    A fresh disk often contains a `lost+found` folder. PostgreSQL refuses to initialise a data directory that isn't empty.
    `subPath` mounts an (empty) **sub-folder** of the disk instead of the disk root.

    </details>

2. Apply:

    ```bash
    kubectl apply -f todo-app-database-deployment.yaml
    kubectl rollout status deployment todo-app-database
    kubectl rollout restart deployment todo-app-backend
    ```

3. Check that the database really uses the PVC:

    ```bash
    kubectl describe pvc todo-app-database-data
    ```

    ✅ **Expected result:** `Status: Bound` and `Used By: todo-app-database-...`

### Step 6: The final test

1. Add some todos in the browser.
2. Restart the **database**, then the **backend**:

    ```bash
    kubectl rollout restart deployment todo-app-database
    kubectl rollout status deployment todo-app-database
    kubectl rollout restart deployment todo-app-backend
    kubectl rollout status deployment todo-app-backend
    ```

3. Refresh the browser.

    ✅ **Expected result:** your todos **survived**. The data now lives on the PVC. 🎉

## 🎁 Bonus: look into the database

```bash
kubectl exec -it deploy/todo-app-database -- psql -U postgres -d kubernetestraining
```

Inside `psql`, list the tables with `\dt` and look at their rows with `SELECT * FROM <table>;`. Leave `psql` with `\q`.

## 🏁 Checkpoint

```bash
kubectl get deployments,pvc
```

- [ ] `todo-app-database` uses the PVC `todo-app-database-data` (`Bound`)
- [ ] Todos survive a database restart

## 🤔 Questions

1. What's the difference between a PV and a PVC?
2. Why did we set `strategy: Recreate` on the database Deployment?
3. You scale the database Deployment to 2 replicas. What could go wrong? (Don't try it. Module 6 answers this.)

## 📚 Links

- [Volumes](https://kubernetes.io/docs/concepts/storage/volumes/)
- [Persistent Volumes](https://kubernetes.io/docs/concepts/storage/persistent-volumes/)
- [PostgreSQL Docker image](https://hub.docker.com/_/postgres)

➡️ Next: [Module 6: StatefulSets](../06-statefulsets/README.md)
