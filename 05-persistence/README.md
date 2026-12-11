# Module 5: Persistence

## 🎯 Goal

- Prove that containers **lose their data** when they are replaced
- Add a **PostgreSQL** database and connect the backend to it
- Make the database survive restarts with a **PersistentVolumeClaim (PVC)**

## 📖 Concept

### Why data gets lost

A container always starts from its **image**: a clean, fresh copy. Everything the container writes, it writes **inside itself**.

PostgreSQL writes its tables to the folder `/var/lib/postgresql/data`. Without anything else, that folder is **inside the container**.

```text
restart / update / crash  ->  the old container is deleted  ->  a new one starts from the image
                                    (with its files)              (with an EMPTY folder)
```

So the data is gone. You will see this yourself in step 3.

**The solution:** the folder must be on a **disk that lives outside the container**. When the container is replaced, the new container gets **the same disk** back.

> Think of a laptop with a USB stick. You can throw the laptop away and take a new one. If your files are on the USB stick, you plug it into the new laptop, and everything is there.
> Container = laptop. Disk = USB stick.

### The three pieces, and why you need each one

```text
PostgreSQL writes to  /var/lib/postgresql/data          <- a folder in the container
                         |
                         |  volumeMounts   "put the disk at this folder"
                         v
                      PVC todo-app-database-data         <- your ORDER for a disk: 1 GiB
                         |
                         |  Bound           Kubernetes found/created a disk for the order
                         v
                      PV  pvc-6115160e-...               <- the REAL disk: an AWS EBS disk, 1 GiB
```

**1. PersistentVolume (PV): the real disk**

- **What:** a real piece of storage. In our cluster: an **AWS EBS disk**, like a hard drive in the AWS data center.
- **Why:** something must store the bytes **outside** the container, so they survive when the container is deleted.
- **Who makes it:** not you. Kubernetes asks AWS to create it, as soon as you order one with a PVC.
  You can't even see it: `kubectl get pv` is **Forbidden** for you. Disks belong to the whole cluster.

**2. PersistentVolumeClaim (PVC): your order for a disk**

- **What:** a small YAML in **your namespace**: "I need a disk with **1 GiB**, that **one node** can read and write" (`ReadWriteOnce`).
- **Why:** you don't want to deal with AWS details (disk IDs, data centers, disk types). You only say **what you need**. The same YAML works on AWS, Azure or your laptop.
- **What happens:** Kubernetes creates a matching disk (PV) and connects it to your PVC. The status goes from `Pending` to **`Bound`**.
- **Important:** the PVC **keeps the disk for you**, even when no Pod is running. Delete the PVC, and the disk and your data are deleted too.

**`accessModes`: who may use the disk at the same time?**

In the PVC you write `accessModes: [ReadWriteOnce]`. It says **how many servers (nodes)** may use the disk, and if they may **write**:

| Mode | Short | Means | Like... | Which disks can do it |
|---|---|---|---|---|
| `ReadWriteOnce` | RWO | read + write, but from **one node** at a time. Several Pods **on that node** may use it | a USB stick: plugged into one laptop | AWS EBS (**ours**), Azure Disk, Google PD |
| `ReadWriteOncePod` | RWOP | read + write, but only **one Pod** in the whole cluster | a USB stick for one program only | AWS EBS, newer disks |
| `ReadOnlyMany` | ROX | **read only**, from many nodes | a DVD everyone can read | NFS, CephFS |
| `ReadWriteMany` | RWX | read + write, from **many nodes** at the same time | a shared network folder | AWS EFS, NFS, Azure Files |

Our cluster only has AWS EBS disks (StorageClass `gp3`), so only **RWO** (and RWOP) work. A database needs only one writer anyway, so RWO is right.

Real test on our cluster: a PVC with `ReadWriteMany` never gets a disk:

```text
$ kubectl get pvc rwx-test
NAME       STATUS    STORAGECLASS
rwx-test   Pending   gp3
$ kubectl describe pvc rwx-test
Warning  ProvisioningFailed  ... rpc error: code = InvalidArgument desc = Volume capabilities not supported
```

**3. `volumes` + `volumeMounts`: plug the disk in**

A PVC alone does nothing. You must tell the Pod to **use** it, and the container **where** to put it:

```yaml
spec:
  containers:
    - name: postgres
      volumeMounts:                          # CONTAINER: where do I see the disk?
        - name: data                         #   the disk called "data" (from volumes below)
          mountPath: /var/lib/postgresql/data   #   appears as this folder
  volumes:                                   # POD: which disks does this Pod use?
    - name: data                             #   I call it "data"
      persistentVolumeClaim:
        claimName: todo-app-database-data    #   it is the disk from this PVC
```

- **`volumes`** (Pod level): "this Pod uses the disk from PVC `todo-app-database-data`. Inside this file, I call it `data`."
- **`volumeMounts`** (container level): "put the disk `data` at the folder `/var/lib/postgresql/data`."
- **Why two parts?** A Pod can have several containers. The Pod gets the disk once, and each container decides **if** and **where** it sees it.
- **Why this folder?** Because PostgreSQL stores its data there. The documentation of the `postgres` image says so.

After this, when PostgreSQL writes into `/var/lib/postgresql/data`, the bytes really go to the AWS disk.

### What happens on a restart now?

```text
1. the old database Pod stops         -> the disk is unplugged from it
2. a new database Pod starts           -> same PVC -> the same disk is plugged in
3. PostgreSQL finds its old files      -> your todos are still there
```

### What survives what

You will go step by step and test each one:

| Step | Where are the todos? | Restart the backend | Restart the database |
|---|---|---|---|
| 1 | In the **backend's memory** | ❌ lost: the new backend has empty memory | (no database yet) |
| 2–3 | In **PostgreSQL**, folder **inside** its container | ✅ kept: they are in the database | ❌ lost: the new database container has an empty folder |
| 4–5 | In **PostgreSQL**, folder on the **PVC disk** | ✅ kept | ✅ kept: the new database gets the same disk |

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

    <details>
    <summary>🤔 Why <code>strategy: Recreate</code> in the file?</summary>

    Normally a Deployment starts the **new** Pod first, and stops the old one after. For a database with a disk, that means: for a moment **two databases** use the **same files**.
    PostgreSQL is not built for that. The files can break.

    `Recreate` = first stop the old Pod, then start the new one. Only one database touches the disk at a time.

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
