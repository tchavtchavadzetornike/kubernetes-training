# Module 6: StatefulSets

## 🎯 Goal

- Run PostgreSQL as a **StatefulSet** instead of a Deployment
- Let Kubernetes **create PVCs automatically** with `volumeClaimTemplates`
- See what happens to Pods and PVCs when you **scale** and **delete** a StatefulSet

## 📖 Concept

### Why not just a Deployment with a PVC, like in module 5?

Module 5 works, but only with **one** database Pod. A Deployment thinks all its Pods are **the same and replaceable**. For a frontend or backend that's true. For a database it's dangerous.

**The real problem: scale the database Deployment from module 5 to 3 replicas.** We tried it on our cluster:

```text
$ kubectl scale deployment demo-db --replicas=3
$ kubectl get pods,pvc
demo-db-5d678f9d49-2c5dc   1/1   Running        <- 3 database Pods, all "Running"
demo-db-5d678f9d49-kklxw   1/1   Running
demo-db-5d678f9d49-r4cxn   1/1   Running
demo-db-data               Bound   1Gi          <- but only ONE disk

$ kubectl logs demo-db-5d678f9d49-2c5dc
LOG:  database system was not properly shut down; automatic recovery in progress
```

All 3 Pods use **the same disk**, because the Deployment template has only one `claimName`. Now **three PostgreSQL programs write into the same files at the same time**.
The new ones even think the database crashed and start "repairing" files the first one is still using. Kubernetes shows everything as `Running`. Nothing warns you. Your data slowly breaks.

> On another node it fails differently: the disk is `ReadWriteOnce`, so it can only be attached to **one node**. The Pod there hangs in `ContainerCreating` with a `Multi-Attach error`.

### What a StatefulSet does differently

A StatefulSet is for apps where **every Pod has its own data**: databases, message queues, search engines.

| | Deployment | StatefulSet | Why it matters for a database |
|---|---|---|---|
| **Disk** | all Pods share the PVCs you made | **each Pod gets its own PVC**, created from `volumeClaimTemplates` | No two databases write into the same files |
| **Name** | random, new every time: `todo-app-database-7d9c6-x2kqp` | fixed: `todo-app-database-0`, `-1`, ... | `-0` is always `-0`. In a database cluster, Pods must know who is who, e.g. "`-0` is the main one, `-1` copies from it" |
| **Disk after restart** | any free Pod takes the shared disk | **`-0` always gets `data-...-0` back** | Each database finds its **own** files again |
| **Start and stop** | all at once | in order: `-0` first, `-1` only when `-0` is ready. Stop in reverse | The main database must run before the copies start |
| **Update** | starts the new Pod, then stops the old one | stops a Pod, then starts its replacement. One by one, from the highest number | Never two Pods on one disk, not even for a second |
| **Delete / scale down** | — | **the PVCs stay** | You can't lose data by accident |

**Rule of thumb:**

- Pods are all the same, data is somewhere else → **Deployment** (frontend, backend)
- Every Pod keeps its own data → **StatefulSet** (PostgreSQL, MySQL, Kafka, Elasticsearch, Redis)

> ⚠️ **`replicas: 2` is NOT a copy of your data.** A StatefulSet gives each Pod its own disk, but it does **not** copy data between them.
> `todo-app-database-1` is a second, **empty** database. Copying data (replication) is the job of the database software itself, or of a tool like CloudNativePG for PostgreSQL.

### How the disks are made: `volumeClaimTemplates`

In module 5 you wrote a PVC file by hand. A StatefulSet has a **template** for PVCs instead, and makes one PVC per Pod:

```text
StatefulSet todo-app-database
├── Pod todo-app-database-0  ->  PVC data-todo-app-database-0  ->  its own AWS disk
└── Pod todo-app-database-1  ->  PVC data-todo-app-database-1  ->  its own AWS disk

PVC name = <template name>-<Pod name>   =   data  -  todo-app-database-0
```

## 🛠️ Steps

> `cd 06-statefulsets`

### Step 1: Remove the database Deployment and PVC from module 5

```bash
kubectl delete -f ../05-persistence/todo-app-database-deployment.yaml
kubectl delete -f ../05-persistence/todo-app-database-pvc.yaml
kubectl get pods,pvc
```

✅ **Expected result:** no `todo-app-database-...` Pod and no PVC anymore.
The Secret and the Service `todo-app-database` from module 5 **stay**. We reuse them.

> If you skipped module 5, create them now:
> `kubectl apply -f ../05-persistence/todo-app-database-secret.yaml -f ../05-persistence/todo-app-database-service.yaml`

### Step 2: Create the StatefulSet

1. Open [`todo-app-database-statefulset.yaml`](todo-app-database-statefulset.yaml) and read it. It is the database from module 5, but as a **StatefulSet**. You don't have to change anything. The important part is at the end:

    ```yaml
                    secretKeyRef:
                      name: todo-app-database-secret
                      key: POSTGRES_DATABASE_NAME
              volumeMounts:                   # put the disk "data" into this folder of the container
                - name: data                  # the disk from volumeClaimTemplates below
                  mountPath: /var/lib/postgresql/data   # PostgreSQL stores its data here
                  subPath: postgres           # use the sub-folder "postgres" on the disk
      volumeClaimTemplates:                   # a PVC "form". The StatefulSet makes one PVC per Pod from it
        - metadata:
            name: data                        # PVC name = data-<pod name>, e.g. data-todo-app-database-0
          spec:
            accessModes: ["ReadWriteOnce"]    # read + write from ONE node at a time (see module 5)
            resources:
              requests:
                storage: 1Gi                  # each Pod gets its own disk of 1 GiB
    ```

    - `volumeMounts:` is the same as in module 5: under the **container**, same indentation as `env:`.
    - `volumeClaimTemplates:` is new. It is at the **top** level of the StatefulSet: same indentation as `template:` (2 spaces).
    - There is **no** `volumes:` part and **no** PVC file anymore. In module 5 you wrote the PVC yourself. Here the StatefulSet creates the PVC for each Pod from this "form".

2. Create it:

    ```bash
    kubectl apply -f todo-app-database-statefulset.yaml
    kubectl get statefulsets,pods,pvc
    ```

    ✅ **Expected result:**

    ```text
    NAME                                 READY
    statefulset.apps/todo-app-database   1/1

    NAME                      READY   STATUS
    pod/todo-app-database-0   1/1     Running

    NAME                                             STATUS
    persistentvolumeclaim/data-todo-app-database-0   Bound
    ```

    Note the names: Pod `<statefulset>-0`, PVC `<template-name>-<pod-name>`.

3. The backend still talks to the Service `todo-app-database`, which now points to the StatefulSet Pod (same labels!). Restart the backend so it connects to the new database and creates its tables there, then add a few todos in the browser.
   The StatefulSet got a **new, empty** PVC, so your todos from module 5 are gone. That's expected:

    ```bash
    kubectl rollout restart deployment todo-app-backend
    ```

### Step 3: Scale up and down

1. Scale to 2 replicas and watch the Pods start **one after another**:

    ```bash
    kubectl scale statefulset todo-app-database --replicas=2
    kubectl get pods -l app.kubernetes.io/component=database -w
    ```

2. Check the PVCs:

    ```bash
    kubectl get pvc
    ```

    ✅ **Expected result:** **two** PVCs: `data-todo-app-database-0` and `data-todo-app-database-1`.

    > ⚠️ This does **not** give you a replicated database! These are two **independent** PostgreSQL servers with separate data.
    > The backend keeps its already open connections (to Pod `-0`), so you may not notice anything right away. But every **new** connection can land on either Pod, so todos would randomly appear and disappear.
    > Real database replication needs extra tools, e.g. a Kubernetes *operator* like CloudNativePG.

3. Scale back to 1:

    ```bash
    kubectl scale statefulset todo-app-database --replicas=1
    kubectl get pods,pvc
    ```

    ✅ **Expected result:** Pod `-1` is gone, but **both PVCs still exist**. Kubernetes never deletes your data by accident.

### Step 4: Delete the StatefulSet

```bash
kubectl delete -f todo-app-database-statefulset.yaml
kubectl get pods,pvc
```

✅ **Expected result:** the Pods are gone, the PVCs are **still there**.

Create the StatefulSet again. Pod `-0` gets its **old PVC back**, so your todos are still there:

```bash
kubectl apply -f todo-app-database-statefulset.yaml
kubectl rollout status statefulset todo-app-database
kubectl rollout restart deployment todo-app-backend
```

### Step 5: Clean up the leftover PVC

```bash
kubectl delete pvc data-todo-app-database-1
```

## 🎁 Bonus: real copies of the database (replication)

With `replicas: 2` you got **two separate, empty** databases. Now you build what you really want:

- **one main database (primary)**: `todo-app-database-0`. The backend writes **only** here.
- **two copies (replicas)**: `todo-app-database-replica-0` and `-1`. Every write on the primary is **copied to them automatically**, within a second. They can only be **read**, not written.

> Kubernetes doesn't copy any data. **PostgreSQL itself** does it ("streaming replication"). Kubernetes only runs the Pods and gives each one its own disk.

```text
backend --writes--> Service todo-app-database ---------> todo-app-database-0          (primary, read + write)
                                                               |  every change is sent on
                                                               v
                    Service todo-app-database-replicas -> todo-app-database-replica-0  (copy, read only)
                                                          todo-app-database-replica-1  (copy, read only)
```

The files are in [`bonus-replication/`](bonus-replication/).

**Before you start:**

- Your database must run with **1** Pod: `kubectl scale statefulset todo-app-database --replicas=1`
- The replicas need **2 new disks**. Your namespace allows only **4 PVCs**. Delete the leftovers first: step 5 above (`data-todo-app-database-1`), and `todo-app-database-data` from module 5 if it still exists. Check with `kubectl get pvc`.

1. **Allow copying on the primary.** Create a user for the replicas, allow it to copy, and reload the settings:

    ```bash
    kubectl exec todo-app-database-0 -- psql -U postgres -c "CREATE ROLE replicator WITH REPLICATION LOGIN PASSWORD 'replicator-pw';"
    kubectl exec todo-app-database-0 -- sh -c "echo 'host replication replicator all scram-sha-256' >> /var/lib/postgresql/data/pg_hba.conf"
    kubectl exec todo-app-database-0 -- psql -U postgres -c "SELECT pg_reload_conf();"
    ```

    ✅ **Expected result:** `CREATE ROLE`, then nothing, then `t` (= true).

    > `pg_hba.conf` is PostgreSQL's list of "who may connect, and how". The new line says: the user `replicator` may copy (`replication`) from any address, with a password.

2. **Start the 2 replicas:**

    ```bash
    kubectl apply -f bonus-replication/replication-secret.yaml
    kubectl apply -f bonus-replication/database-replicas.yaml
    kubectl rollout status statefulset todo-app-database-replica
    kubectl get pods,pvc
    ```

    ✅ **Expected result:** `todo-app-database-replica-0` and `-1` are `Running`, each with its own PVC.

    What happens when a replica starts (read `database-replicas.yaml`):
    - The **init container** `copy-from-primary` runs first. It copies the whole database from the primary with `pg_basebackup`. `-R` writes a small file that says "you are a copy, follow the primary".
    - Then PostgreSQL starts, sees that file, and starts as a **read-only copy** that receives every new change.

3. **Check that they copy:**

    ```bash
    kubectl logs todo-app-database-replica-0 -c postgres | grep -E "standby|streaming"
    kubectl exec todo-app-database-0 -- psql -U postgres -c "SELECT client_addr, state FROM pg_stat_replication;"
    ```

    ✅ **Expected result** (real output from our cluster):

    ```text
    LOG:  entering standby mode
    LOG:  started streaming WAL from primary at 0/3000000 on timeline 1

     client_addr  |   state
    --------------+-----------
     10.60.137.115 | streaming          <- replica-0
     10.60.173.5   | streaming          <- replica-1
    ```

4. **The proof: write on the primary, read on a copy.** Add a todo in the browser. Then read it directly from the replicas:

    ```bash
    kubectl exec todo-app-database-replica-0 -c postgres -- psql -U postgres -d kubernetestraining -c "SELECT id, name FROM task;"
    kubectl exec todo-app-database-replica-1 -c postgres -- psql -U postgres -d kubernetestraining -c "SELECT id, name FROM task;"
    ```

    ✅ **Expected result:** your new todo is in **both** copies, although the backend only wrote to the primary.

5. **A copy can't be written:**

    ```bash
    kubectl exec todo-app-database-replica-0 -c postgres -- psql -U postgres -d kubernetestraining -c "INSERT INTO task (id, name) VALUES (999, 'x');"
    ```

    ✅ **Expected result:** `ERROR:  cannot execute INSERT in a read-only transaction`

**Good to know:**

- **No automatic switch.** If the primary dies, the copies keep the data, but they stay read-only. Nobody makes a copy the new primary. In real projects, a tool called an **operator** does that for you, for example [CloudNativePG](https://cloudnative-pg.io/) for PostgreSQL.
- **Reading from the copies** only helps if the app sends its reads to `todo-app-database-replicas`. Our todo app always uses one address, so it uses only the primary.
- Why `component: database-replica` and not `database`? The Service `todo-app-database` finds Pods with `component: database`. The backend must write **only** to the primary, never to a read-only copy.

**Clean up the bonus:**

```bash
kubectl delete -f bonus-replication/database-replicas.yaml -f bonus-replication/replication-secret.yaml
kubectl delete pvc data-todo-app-database-replica-0 data-todo-app-database-replica-1
```

## 🏁 Checkpoint

- [ ] `todo-app-database-0` is running and uses `data-todo-app-database-0`
- [ ] You saw that PVCs survive scaling down and deleting
- [ ] The app works and shows your todos

## 🤔 Questions

1. Name two differences between a Deployment and a StatefulSet.
2. Why doesn't Kubernetes delete PVCs when you delete a StatefulSet?
3. Does `replicas: 3` make PostgreSQL highly available? Why not?

## 📚 Links

- [StatefulSets](https://kubernetes.io/docs/concepts/workloads/controllers/statefulset/)
- [StatefulSet basics tutorial](https://kubernetes.io/docs/tutorials/stateful-application/basic-stateful-set/)

➡️ Next: [Module 7: Probes](../07-probes/README.md)
