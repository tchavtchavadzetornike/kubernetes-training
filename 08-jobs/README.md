# Module 8: Jobs & CronJobs

## 🎯 Goal

- Run a task **once** to completion with a **Job**
- Run a task **on a schedule** with a **CronJob**
- Control history and overlapping runs

## 📖 Concept

Deployments keep apps running **forever**. But some work should run **and then stop**: backups, reports, data imports, cleanups.

| Object | Runs | Example |
|---|---|---|
| **Job** | Once, until it succeeds | Database migration, one-off import |
| **CronJob** | On a schedule. Creates a new Job each time | Nightly backup, hourly report |

```mermaid
flowchart LR
    CJ[CronJob<br/>* * * * *] -->|every minute| J1[Job] --> P1[Pod ✅ Completed]
    CJ --> J2[Job] --> P2[Pod ✅ Completed]
    CJ --> J3[Job] --> P3[Pod ⏳ Running]
```

Schedules use the classic **cron syntax**. Use [crontab.guru](https://crontab.guru/) to build and check them.

| Schedule | Means |
|---|---|
| `* * * * *` | every minute |
| `*/5 * * * *` | every 5 minutes |
| `0 2 * * *` | every day at 02:00 |
| `0 8 * * 1-5` | 08:00 on weekdays |

## 🛠️ Steps

> `cd 08-jobs`

### Step 1: A one-off Job

1. Read [`job.yaml`](job.yaml) and run it:

    ```bash
    kubectl apply -f job.yaml
    kubectl get jobs,pods -w
    ```

    ✅ **Expected result:** 3 Pods run in parallel and end as `Completed`. The Job shows `COMPLETIONS 3/3`.

2. Read the output of all its Pods:

    ```bash
    kubectl logs -l job-name=count-to-five --prefix
    ```

    > Kubernetes adds the label `job-name` to every Pod of a Job automatically.

### Step 2: A CronJob

1. In [`cronjob.yaml`](cronjob.yaml), complete the `command:` so the container runs `date; echo Hello from the Kubernetes cluster`:

    ```yaml
                  command:
                    - /bin/sh
                    - -c
                    - date; echo Hello from the Kubernetes cluster
    ```

2. Create it and wait 1–2 minutes:

    ```bash
    kubectl apply -f cronjob.yaml
    kubectl get cronjobs
    kubectl get jobs -w
    ```

3. Read the output of one run:

    ```bash
    kubectl get pods
    kubectl logs <POD_NAME>
    ```

    ✅ **Expected result:** a date followed by `Hello from the Kubernetes cluster`.

4. Don't want to wait a minute? Start a run **right now** from the CronJob's template:

    ```bash
    kubectl create job hello-now --from=cronjob/hello-cronjob
    kubectl logs -f job/hello-now
    ```

### Step 3: Keep the history short

Wait 3–4 minutes and run `kubectl get jobs,pods`.

🤔 How many finished Jobs and Pods do you see? By default Kubernetes keeps the last **3 successful** and **1 failed** Job.

1. Keep only the **last** successful and failed Job. Add to the CronJob's `spec` (same level as `schedule:`):

    ```yaml
      successfulJobsHistoryLimit: 1
      failedJobsHistoryLimit: 1
    ```

2. Apply, wait a minute or two, and check that old Jobs are cleaned up:

    ```bash
    kubectl apply -f cronjob.yaml
    kubectl get jobs
    ```

### Step 4: What if a run takes longer than the schedule?

1. Change the command so each run takes **90 seconds** (longer than the 1-minute schedule):

    ```yaml
                    - date; sleep 90; echo Hello from the Kubernetes cluster
    ```

2. Apply and watch for ~3 minutes:

    ```bash
    kubectl apply -f cronjob.yaml
    kubectl get pods -w
    ```

    🤔 How many Pods are `Running` at the same time? For a backup job, would that be a problem?

3. Prevent overlapping runs. Add to the CronJob's `spec`:

    ```yaml
      concurrencyPolicy: Forbid    # skip the new run if the previous one is still running
    ```

    | `concurrencyPolicy` | Behaviour |
    |---|---|
    | `Allow` (default) | Runs may overlap |
    | `Forbid` | Skip the new run while the old one is still running |
    | `Replace` | Stop the old run, start the new one |

4. Apply and watch again: now only **one** Pod runs at a time.

### Step 5: Clean up

```bash
kubectl delete -f cronjob.yaml
kubectl delete -f job.yaml --ignore-not-found   # may already be gone: ttlSecondsAfterFinished
kubectl delete job hello-now --ignore-not-found
```

## 🏁 Checkpoint

- [ ] You ran a Job and read its logs
- [ ] Your CronJob ran on schedule and you limited its history
- [ ] You know what `concurrencyPolicy: Forbid` does

## 🤔 Questions

1. When would you use a Job instead of a Deployment?
2. What does `restartPolicy: OnFailure` mean, and why is `Always` not allowed for Jobs?
3. Your nightly backup takes 2 hours but sometimes 25. Which `concurrencyPolicy` do you choose?

## 📚 Links

- [Jobs](https://kubernetes.io/docs/concepts/workloads/controllers/job/)
- [CronJobs](https://kubernetes.io/docs/concepts/workloads/controllers/cron-jobs/)
- [crontab.guru](https://crontab.guru/)

---

## 🎉 You made it!

Want to remove **everything** from your namespace? Module 9 starts with exactly this.

```bash
kubectl delete deployment todo-app-frontend todo-app-backend todo-app-database --ignore-not-found
kubectl delete statefulset todo-app-database --ignore-not-found
kubectl delete service todo-app-frontend todo-app-backend todo-app-database --ignore-not-found
kubectl delete secret todo-app-basic-auth todo-app-database-secret --ignore-not-found
kubectl delete ingressroute todo-app --ignore-not-found
kubectl delete middleware todo-app-strip-prefix --ignore-not-found
kubectl delete pvc todo-app-database-data data-todo-app-database-0 data-todo-app-database-1 --ignore-not-found
```

➡️ Next: [Module 9: Helm](../09-helm/README.md)
