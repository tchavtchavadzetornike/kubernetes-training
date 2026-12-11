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

1. Open [`cronjob.yaml`](cronjob.yaml) and read it. You don't have to change anything. The container `hello` runs this command:

    ```yaml
                - name: hello
                  image: busybox:1.36
                  command:                    # what the container runs, then it stops
                    - /bin/sh
                    - -c
                    - date; echo Hello from the Kubernetes cluster
    ```

    The container prints the date and a hello line, then it is finished.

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

1. Look at these 2 lines in `cronjob.yaml`, right under `schedule:`. They are already there:

    ```yaml
      schedule: "* * * * *"      # = every minute
      successfulJobsHistoryLimit: 1   # keep only the last successful Job (default: 3)
      failedJobsHistoryLimit: 1       # keep only the last failed Job (default: 1)
    ```

    Without them, Kubernetes keeps the last **3** successful Jobs and their Pods.

2. Wait a minute or two, and check that only the last Job is kept:

    ```bash
    kubectl apply -f cronjob.yaml
    kubectl get jobs
    ```

### Step 4: What if a run takes longer than the schedule?

1. Make each run take **90 seconds**, longer than the 1-minute schedule. In `cronjob.yaml`, change the last line of `command:`.

    Before:

    ```yaml
                    - date; echo Hello from the Kubernetes cluster
    ```

    After:

    ```yaml
                    - date; sleep 90; echo Hello from the Kubernetes cluster
    ```

2. Apply and watch for about 3 minutes:

    ```bash
    kubectl apply -f cronjob.yaml
    kubectl get pods -w
    ```

    ✅ **Expected result:** only **one** `hello-cronjob-...` Pod is `Running` at a time. A new run starts only when the old one is finished.
    That's because of this line in `cronjob.yaml`:

    ```yaml
      concurrencyPolicy: Forbid       # don't start a new run while the old one is still running
    ```

    | `concurrencyPolicy` | Behaviour |
    |---|---|
    | `Allow` (default) | Runs may overlap |
    | `Forbid` | Skip the new run while the old one is still running |
    | `Replace` | Stop the old run, start the new one |

3. 🧪 See what happens **without** it: in `cronjob.yaml`, change `Forbid` to `Allow`, apply, and watch again:

    ```bash
    kubectl apply -f cronjob.yaml
    kubectl get pods -w
    ```

    ✅ **Expected result:** now **2** Pods run at the same time, because each run takes 90 seconds but a new one starts every 60 seconds.
    🤔 For a backup job, would that be a problem?

4. Change it back to `Forbid` and apply.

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
