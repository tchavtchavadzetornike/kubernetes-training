# Module 1: Pods

## 🎯 Goal

- Create a Pod from a YAML file
- Find out **why** a container doesn't start, then fix it
- Read container logs and open a shell inside a container

## 📖 Concept

A **Pod** is the smallest thing Kubernetes runs. It wraps one or more containers that:

- always run **on the same machine** (node),
- share **one IP address**, so they can talk to each other via `localhost`,
- live and die **together**.

```mermaid
flowchart LR
    subgraph Pod [Pod: todo-app · one IP address]
        F[frontend<br/>:9080]
        B[backend<br/>:8080]
        F -- localhost:8080 --> B
    end
```

> In real projects you rarely create Pods directly. Module 2 shows you why.
> But every higher-level object (Deployment, StatefulSet, Job…) ends up creating Pods, so you need to know how to inspect them.

Open [`todo-app-pod.yaml`](todo-app-pod.yaml) and read it. Every field is commented.

## 🛠️ Steps

> Run all commands from inside the `01-pods` folder: `cd 01-pods`

### Step 1: Create the Pod and find the problem

1. Create the Pod:

    ```bash
    kubectl apply -f todo-app-pod.yaml
    ```

2. Check its status:

    ```bash
    kubectl get pods
    ```

    ✅ **Expected result:** something like this, which is **not** healthy:

    ```text
    NAME       READY   STATUS             RESTARTS   AGE
    todo-app   1/2     ImagePullBackOff   0          30s
    ```

    `READY 1/2` means: 1 of 2 containers is ready. One container has a problem.
    (You may also briefly see `ErrImagePull` or `ContainerCreating`; that's the same problem.)

3. Find out which container is failing, and why:

    ```bash
    kubectl describe pod todo-app
    ```

    Scroll down to the **`Events:`** section at the bottom. That is where Kubernetes explains what went wrong.

    <details>
    <summary>📖 What does each line of <code>kubectl describe</code> mean? (click to open)</summary>

    The output has 4 parts. Read it from top to bottom, but **look at Events first** when something is wrong.

    **Part 1: the Pod itself**

    ```text
    Name:             todo-app                  # metadata.name from your YAML
    Namespace:        <your-name>               # where the Pod lives. Comes from your kubeconfig
    Priority:         0                         # who gets kicked out first when a node is full. 0 = normal
    Service Account:  default                   # the identity the Pod uses to talk to the API. Every namespace has "default"
    Node:             ip-10-60-...internal/10.60.134.255  # the machine (node) the scheduler picked, and its IP
    Start Time:       Thu, 10 Dec 2026 ...      # when the Pod was created on the node
    Labels:           app.kubernetes.io/name=todo-app       # your labels from the YAML
                      topology.kubernetes.io/zone=...       # added by AWS: which data center (zone)
    Annotations:      kubernetes.io/limit-ranger: ...       # notes added by the cluster. Here: default CPU/memory was added
    Status:           Pending                   # Pending = not all containers run yet. Running = all started
    IP:               10.60.158.92              # the Pod's own IP. Shared by all its containers. Changes when the Pod is recreated
    ```

    **Part 2: each container** (one block per container, here `frontend` and `backend`)

    ```text
    Containers:
      backend:                                  # container name from the YAML
        Container ID:                           # empty = the container was never created
        Image:          ikirakosyan/demo_backend:...   # the image you asked for
        Image ID:                               # the exact image that was downloaded. Empty = download failed
        Port:           8080/TCP                # containerPort from the YAML
        Host Port:      0/TCP                   # 0 = not opened on the node. Normal
        State:          Waiting                 # Running = OK. Waiting = not started. Terminated = stopped
          Reason:       ImagePullBackOff        # WHY it is waiting. Same text as STATUS in kubectl get pods
        Ready:          False                   # True = ready for traffic
        Restart Count:  0                       # more than 0 = the container crashed and was restarted
        Limits:
          memory:  1Gi                          # max memory. More = killed (OOMKilled)
        Requests:
          cpu:        50m                       # reserved CPU. 50m = 0.05 CPU (1000m = 1 CPU)
          memory:     256Mi                     # reserved memory. The scheduler uses this to pick a node
        Environment:  <none>                    # env variables (module 4)
        Mounts:                                 # folders from volumes. This one is added to every Pod automatically
          /var/run/secrets/kubernetes.io/serviceaccount from kube-api-access-... (ro)
    ```

    > You didn't write `Limits` and `Requests`. The cluster added them for you (that's the `limit-ranger` annotation).

    **Part 3: the Pod's health, volumes and rules**

    ```text
    Conditions:                                 # checklist. All True = everything OK
      PodScheduled                True          # a node was found
      Initialized                 True          # init containers done (we have none)
      PodReadyToStartContainers   True          # network is ready
      ContainersReady             False         # not all containers are ready  ← problem
      Ready                       False         # so the Pod gets no traffic
    Volumes:                                    # disks and files for the Pod
      kube-api-access-...                       # automatic: a token so the Pod could talk to the API
    QoS Class:        Burstable                 # who is killed first when memory is low: BestEffort, then Burstable, then Guaranteed
    Node-Selectors:   <none>                    # rules for which node. <none> = any node
    Tolerations:      ...not-ready... for 300s  # automatic: if the node dies, move the Pod after 5 minutes
    ```

    **Part 4: Events (the most important part)**

    What happened to the Pod, oldest first. `Normal` = OK. **`Warning` = the error.**

    ```text
    Type     Reason     Age                 From               Message
    Normal   Scheduled  3m50s               default-scheduler  Successfully assigned ... to ip-10-60-...   # node picked
    Normal   Pulling    3m50s               kubelet            Pulling image "...demo_frontend..."      # download starts
    Normal   Pulled     3m47s               kubelet            Successfully pulled image ...            # download OK
    Normal   Created    3m47s               kubelet            Container created
    Normal   Started    3m47s               kubelet            Container started                        # frontend runs
    Warning  Failed     57s (x5 over 3m46s) kubelet            Failed to pull image "...": not found    # ← the error
    Normal   BackOff    2s (x13 over 3m45s) kubelet            Back-off pulling image ...               # waits longer each time, then tries again
    ```

    - **Age**: how long ago. `x5 over 3m46s` = happened 5 times in the last 3 min 46 s.
    - **From**: who wrote it. `default-scheduler` picks the node, `kubelet` runs the containers on the node.
    - Events are deleted after about 1 hour. Then you see `Events: <none>`.

    </details>

4. Fix the error in `todo-app-pod.yaml`.

    <details>
    <summary>💡 Hint 1</summary>

    Look for a line in the events like `Failed to pull image "..."`. Which image is it?

    </details>

    <details>
    <summary>💡 Hint 2</summary>

    Check which **tags** (versions) of that image actually exist on Docker Hub:
    - [demo_backend tags](https://hub.docker.com/r/ikirakosyan/demo_backend/tags)
    - [demo_frontend tags](https://hub.docker.com/r/ikirakosyan/demo_frontend/tags)

    </details>

5. Recreate the Pod with your fix:

    ```bash
    kubectl delete -f todo-app-pod.yaml
    kubectl apply -f todo-app-pod.yaml
    ```

    > **Why delete first?** Most fields of an existing Pod (ports, env variables, adding containers, …) can't be changed in place.
    > Delete + create always works. Deployments (module 2) do this for you automatically.

6. Watch it start (`Ctrl+C` to stop watching):

    ```bash
    kubectl get pods -w
    ```

    ✅ **Expected result:** `READY 2/2` and `STATUS Running`.

7. Read the backend logs. With two containers, you must choose one with `-c`:

    ```bash
    kubectl logs todo-app -c backend
    ```

    ✅ **Expected result:** Java/Spring Boot startup logs ending with something like `Started ... in X seconds`.

    > Tip: `kubectl logs -f ...` *follows* the log live. Stop with `Ctrl+C`.

    > ⚠️ `2/2 Running` only means the containers **started**. Java needs another 20–60 seconds until `Started ...` appears.
    > Wait for that line before Step 2, otherwise `curl` fails with `Connection refused` (exit code 7). Module 7 fixes this properly with probes.

### Step 2: Look inside a container

1. Open a shell **in the frontend container**:

    ```bash
    kubectl exec -it todo-app -c frontend -- sh
    ```

    Your prompt changes to something like `/ $`. You are now *inside* the container.

2. Call the backend. Both containers share the network, so `localhost` works:

    ```bash
    curl localhost:8080/api/info
    ```

    ✅ **Expected result:** `We <3 Kubernetes`

3. Leave the container:

    ```bash
    exit
    ```

### Step 3: Clean up

```bash
kubectl delete -f todo-app-pod.yaml
```

## 🏁 Checkpoint

- [ ] You found the broken image with `kubectl describe` and fixed it
- [ ] The Pod reached `2/2 Running`
- [ ] You got `We <3 Kubernetes` from inside the frontend container
- [ ] The Pod is deleted again

## 🤔 Questions

1. Where do you look first when a Pod is not `Running`?
2. Why could the frontend reach the backend via `localhost`?
3. What happens to the Pod if you delete it? Does it come back? (Try it if you're curious!)

## 📚 Links

- [Pods: concepts](https://kubernetes.io/docs/concepts/workloads/pods/)
- [Debug Pods](https://kubernetes.io/docs/tasks/debug/debug-application/debug-pods/)
- [Pod API reference](https://kubernetes.io/docs/reference/kubernetes-api/workload-resources/pod-v1/)

➡️ Next: [Module 2: Deployments](../02-deployments/README.md)
