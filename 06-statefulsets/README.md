# Module 6: StatefulSets

## 🎯 Goal

- Run PostgreSQL as a **StatefulSet** instead of a Deployment
- Let Kubernetes **create PVCs automatically** with `volumeClaimTemplates`
- See what happens to Pods and PVCs when you **scale** and **delete** a StatefulSet

## 📖 Concept

Deployments treat Pods as **identical and replaceable**: random names, shared PVC.
Databases need more: each instance needs **its own disk** and a **stable identity**.

| | Deployment | StatefulSet |
|---|---|---|
| Pod names | random: `todo-app-database-7d9c6-x2kqp` | stable, numbered: `todo-app-database-0`, `-1`, … |
| Start order | all at once | one after another: `0`, then `1`, … |
| Storage | all Pods share the PVCs you created by hand | **one PVC per Pod**, created from a template |
| On delete | — | **PVCs are kept** (your data is safe) |
| Typical use | stateless apps (frontend, backend) | databases, queues, clusters |

```mermaid
flowchart LR
    STS[StatefulSet<br/>todo-app-database] --> P0[Pod<br/>todo-app-database-0] --> C0[(PVC<br/>data-todo-app-database-0)]
    STS --> P1[Pod<br/>todo-app-database-1] --> C1[(PVC<br/>data-todo-app-database-1)]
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

1. Open [`todo-app-database-statefulset.yaml`](todo-app-database-statefulset.yaml) and complete the two `TODO`s:
    - a `volumeClaimTemplates` entry named **`data`**: `ReadWriteOnce`, `1Gi`
    - a `volumeMounts` entry in the container: name `data`, mountPath `/var/lib/postgresql/data`, subPath `postgres`

    > Unlike module 5, you **don't** need a `volumes:` section. The template creates the volume for you.

    <details>
    <summary>💡 Hint: indentation</summary>

    ```yaml
    spec:
      serviceName: todo-app-database
      replicas: 1
      selector: ...
      template:
        metadata: ...
        spec:
          containers:
            - name: postgres
              # ... image, ports, env ...
              volumeMounts:
                - name: data
                  mountPath: /var/lib/postgresql/data
                  subPath: postgres
      volumeClaimTemplates:          # <- same level as "template:"
        - metadata:
            name: data
          spec:
            accessModes: ["ReadWriteOnce"]
            resources:
              requests:
                storage: 1Gi
    ```

    </details>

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
