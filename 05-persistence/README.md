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

A PVC alone does nothing. It is only an order for a disk. You still have to say **which program** uses the disk, and **in which folder** that program sees it.

First, two words:

- **Pod** = the box Kubernetes runs, for example `todo-app-database-6947d7f5c9-9sflf`. It has an IP and can hold one or more programs.
- **Container** = one program inside that box. Our database Pod has **one** container, named `postgres`: the PostgreSQL program.

This is the **whole file** [`todo-app-database-deployment.yaml`](todo-app-database-deployment.yaml) after step 5, with the disk part marked:

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: todo-app-database                    # the Deployment for the database
spec:
  replicas: 1
  strategy:
    type: Recreate                           # stop the old database Pod before the new one starts (see step 5)
  selector:
    matchLabels:
      app.kubernetes.io/name: todo-app
      app.kubernetes.io/component: database
  template:                                  # ---- from here: what EACH database Pod looks like ----
    metadata:
      labels:
        app.kubernetes.io/name: todo-app
        app.kubernetes.io/component: database
    spec:                                    # the Pod (the box)
      containers:                            # the programs in the box. Here only one:
        - name: postgres                     # the container "postgres" = the PostgreSQL program
          image: postgres:16
          ports:
            - containerPort: 5432            # PostgreSQL listens here. The backend connects to it
          env:                               # user, password and database name, from the Secret
            - name: POSTGRES_USER
              valueFrom:
                secretKeyRef: {name: todo-app-database-secret, key: POSTGRES_USERNAME}
            - name: POSTGRES_PASSWORD
              valueFrom:
                secretKeyRef: {name: todo-app-database-secret, key: POSTGRES_PASSWORD}
            - name: POSTGRES_DB
              valueFrom:
                secretKeyRef: {name: todo-app-database-secret, key: POSTGRES_DATABASE_NAME}
          volumeMounts:                      # (B) INSIDE the postgres container: where does PostgreSQL see the disk?
            - name: data                     #     the disk called "data" -> defined in (A) below
              mountPath: /var/lib/postgresql/data   #  shows up as this folder for PostgreSQL
              subPath: postgres              #     use the sub-folder "postgres" on the disk (see step 5)
      volumes:                               # (A) for the WHOLE Pod: which disks are attached to this box?
        - name: data                         #     a name we choose, only used inside this file
          persistentVolumeClaim:
            claimName: todo-app-database-data   #  the disk comes from this PVC (todo-app-database-pvc.yaml)
```

**Read it from the bottom up:**

1. **(A) `volumes`** is written under the Pod's `spec`, at the same level as `containers`. It says: "attach the disk from PVC `todo-app-database-data` to this Pod, and call it `data`." The disk is now **attached to the box**, but no program sees it yet.
2. **(B) `volumeMounts`** is written **inside** the container `postgres`. It says: "inside the PostgreSQL program, show the disk `data` as the folder `/var/lib/postgresql/data`."
3. The two parts are connected by the **name**: `name: data` in (A) and `name: data` in (B) must be the **same**. Otherwise Kubernetes refuses the file.

**Why two parts, and not one?** A Pod can hold several programs. The disk is attached **once** to the box, and each program decides **if** and **where** it wants to see it. Our database Pod has only one program, so here it looks like double work.

**Why this folder?** PostgreSQL always stores its data in `/var/lib/postgresql/data`. The documentation of the `postgres` image says so. If you mount the disk at another folder, PostgreSQL keeps writing into its usual folder, **inside** the container, and the data is lost again.

**How your todo really travels, from the browser to the AWS disk:**

```text
1. Browser            "add todo: buy milk"
                        |  HTTP
                        v
2. frontend Pod       container "frontend" (nginx) passes /api/... on
                        |  HTTP to the Service todo-app-backend
                        v
3. backend Pod        container "backend" (Java) turns it into SQL:  INSERT INTO task ...
                        |  SQL over the network to the Service todo-app-database, port 5432
                        v
4. database Pod       container "postgres" (PostgreSQL) writes the row into a file in
                      /var/lib/postgresql/data/...               <- for PostgreSQL a normal folder
                        |
                        |  volumeMounts (B) says: put the disk "data" into the folder
                        |  /var/lib/postgresql/data of the container "postgres".
                        |  So everything PostgreSQL saves in this folder is saved on the disk.
                        v
5. volumes (A)        says: the disk "data" is the disk from the PVC todo-app-database-data.
                      "data" is the name we gave the disk in this file.
                      (B) and (A) use the same name, so Kubernetes knows they mean the same disk.
                        |
                        v
6. PVC                todo-app-database-data                     kind: PersistentVolumeClaim
   (your order)       "1Gi, ReadWriteOnce", in your namespace     file: todo-app-database-pvc.yaml
                        |  Bound: Kubernetes connected your order to a real disk
                        v
7. PV                 pvc-6115160e-...                           kind: PersistentVolume
   (the real disk)    created by Kubernetes (StorageClass gp3). Belongs to the cluster, you can't see it
                        |
                        v
8. AWS                EBS disk, 1 GiB, in the Frankfurt data center   <- the bytes are stored here
```

Only the **database** Pod has a disk. The frontend and the backend have no disk and don't need one: they keep nothing, they only pass the todo on.

So when the database container is replaced, steps 4 to 6 still point to the **same** AWS disk, and the new PostgreSQL finds the todos again.

### What happens on a restart now?

You run:

```bash
kubectl rollout restart deployment todo-app-database
```

Kubernetes then **replaces** the database Pod: it deletes the Pod that is running now, and creates a new Pod from the same YAML. Step by step:

1. The Pod that runs now, for example `todo-app-database-6947d7f5c9-9sflf`, is deleted. PostgreSQL in it stops.
   The AWS disk is **detached** from this Pod. The disk itself is **not** deleted, because the PVC `todo-app-database-data` still exists.
2. Kubernetes creates a **new** Pod, with a new name, for example `todo-app-database-6947d7f5c9-k2m8p`.
   Its YAML says: use the disk from the PVC `todo-app-database-data`. So Kubernetes attaches the **same** AWS disk to the new Pod, at the folder `/var/lib/postgresql/data`.
3. PostgreSQL starts in the new Pod, looks into `/var/lib/postgresql/data`, and finds the files from before. Your todos are still there.

Without a disk (step 3 of the exercise), the new Pod would find an **empty** folder, and the todos would be gone.

### What you will test in this module

You save **2 todos**, then you restart parts of the app, and you check: are the todos still there?
You do this **3 times**. Each time the setup is better.

**Test 1 (exercise step 1): no database yet**

- The backend keeps the todos only in its **memory** (RAM). Like a text editor where you never press "save".
- You restart the backend: `kubectl rollout restart deployment todo-app-backend`. Kubernetes deletes the backend Pod and starts a new one. The new one starts with **empty** memory.
- ❌ Result: the todos are **gone**.

**Test 2 (exercise steps 2 and 3): a database, but no disk**

- Now the backend saves the todos in **PostgreSQL**. PostgreSQL writes them into the folder `/var/lib/postgresql/data`. But this folder is **inside** the database container.
- You restart the **backend**: ✅ the todos are still there. They are in the database, not in the backend.
- You restart the **database**: `kubectl rollout restart deployment todo-app-database`. Kubernetes deletes the database Pod and starts a new one. The new container has an **empty** folder.
- ❌ Result: the todos are **gone**. The app even shows error `500`, because the tables are gone too.

**Test 3 (exercise steps 4 to 6): a database with a disk (PVC)**

- Now the folder `/var/lib/postgresql/data` is on the **AWS disk**, not inside the container.
- You restart the **backend**: ✅ the todos are still there.
- You restart the **database**: the new database Pod gets the **same** disk back.
- ✅ Result: the todos are **still there**. This is the goal of the module.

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

3. Now tell the backend **where** the database is, and how to log in.
   Open [`todo-app-deployment.yaml`](todo-app-deployment.yaml). In the **backend** container you find a block that starts with `# Step 2`.
   **Remove `# ` at the start of the 16 lines** under it (keep the `# Step 2` line or delete it, both are fine). It must look like this:

    ```yaml
            - name: backend
              image: ikirakosyan/demo_backend:0.3.0
              ports:
                - containerPort: 8080
              env:                            # where the database is, and how to log in. All from the Secret
                - name: DB_URI                # the address of the database
                  valueFrom:
                    secretKeyRef:
                      name: todo-app-database-secret
                      key: POSTGRES_DATABASE_URI
                - name: DB_USER               # the database user
                  valueFrom:
                    secretKeyRef:
                      name: todo-app-database-secret
                      key: POSTGRES_USERNAME
                - name: DB_PW                 # the database password
                  valueFrom:
                    secretKeyRef:
                      name: todo-app-database-secret
                      key: POSTGRES_PASSWORD
    ```

    What it means: the backend gets 3 settings. Each one comes from the Secret `todo-app-database-secret` that you created in 1.:

    | Setting in the backend | Comes from this key in the Secret |
    |---|---|
    | `DB_URI` | `POSTGRES_DATABASE_URI` (the address: `jdbc:postgresql://todo-app-database:5432/...`) |
    | `DB_USER` | `POSTGRES_USERNAME` |
    | `DB_PW` | `POSTGRES_PASSWORD` |

    > ❗ Remove exactly `# ` (hash **and** space). Then `env:` is right under `ports:`, with the same indentation.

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

1. Open [`todo-app-database-deployment.yaml`](todo-app-database-deployment.yaml). At the bottom you find **two** blocks that start with `# Step 5`.
   **Remove `# ` at the start of the 4 lines under each of them** (8 lines in total). The end of the file must look like this:

    ```yaml
                    secretKeyRef:
                      name: todo-app-database-secret
                      key: POSTGRES_DATABASE_NAME
              volumeMounts:                   # put the disk "data" into this folder of the container
                - name: data
                  mountPath: /var/lib/postgresql/data   # PostgreSQL stores its data here
                  subPath: postgres           # use the sub-folder "postgres" on the disk (see step 5)
          volumes:                            # the disk "data" is the disk from this PVC
            - name: data
              persistentVolumeClaim:
                claimName: todo-app-database-data
    ```

    - `volumeMounts:` is under the **container** `postgres`: same indentation as `env:`.
    - `volumes:` is under the **Pod**: same indentation as `containers:`.
    - What each line means: see "The three pieces" at the top of this README.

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

    > ❗ **`rollout status` waits and nothing happens?** Look at the new database Pod:
    >
    > ```bash
    > kubectl get pods
    > kubectl describe pod -l app.kubernetes.io/component=database | grep -A3 Events
    > ```
    >
    > Real output when the PVC is missing:
    >
    > ```text
    > todo-app-database-84db56d9b9-tgp24   0/1   Pending
    > Warning  FailedScheduling  0/2 nodes are available: persistentvolumeclaim "todo-app-database-data" not found.
    > ```
    >
    > The Deployment wants the disk from the PVC `todo-app-database-data`, but the PVC doesn't exist. You skipped **step 4**. Create it, and the Pod starts by itself:
    >
    > ```bash
    > kubectl apply -f todo-app-database-pvc.yaml
    > ```
    >
    > The first start with a new disk takes 30 to 60 seconds: AWS creates the disk and attaches it to the node.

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
