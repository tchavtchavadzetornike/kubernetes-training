# Module 10: Advanced Ingress & networking

## 🎯 Goal

You learn 5 things that you need in almost every real project:

| # | The problem | What you learn |
|---|---|---|
| 1 | "How do Pods find each other? Can I reach a Service in another namespace?" | the **full DNS name** of a Service |
| 2 | "Every API request takes a detour through the frontend" | send `/api` **directly** to the backend |
| 3 | "I have one address, but several apps or websites" | route by **host name**, with a **login** in Traefik |
| 4 | "I want to add headers, or protect my app from too many requests, without changing the app" | Traefik **Middlewares**: header, rate limit |
| 5 | "I have a new version and want to test it with only a few users first" | **split traffic** between two apps |

## 📁 The files in this folder

| File | What it is | Creates | Step |
|---|---|---|---|
| [`api-route.yaml`](api-route.yaml) | a second route: `/<your-namespace>/api/...` goes **directly to the backend** | IngressRoute `todo-app-api` | 2 |
| [`host-route.yaml`](host-route.yaml) | a route by **host name** instead of path, with a **login** | IngressRoute `todo-app-host`, Middleware `todo-app-login`, Secret `todo-app-login` | 3 |
| [`middlewares.yaml`](middlewares.yaml) | two extra steps for Traefik: **add a header**, and a **rate limit** | Middlewares `todo-app-headers`, `todo-app-ratelimit` | 4 |
| [`api-route-with-middlewares.yaml`](api-route-with-middlewares.yaml) | the route from step 2 again, now **with** the 2 Middlewares | changes IngressRoute `todo-app-api` | 4, 5 |
| [`split.yaml`](split.yaml) | a tiny second app `whoami`, and a route that **splits** the traffic 75% / 25% | Deployment + Service `whoami`, IngressRoute `todo-app-split`, Middleware `todo-app-strip-split` | 6 |

Each route must be unique in the whole cluster, so the files contain your namespace (for example `/john-smith/api`). You don't type it in by hand: **step 0 fills it in for all files at once.**

## 📖 What you have from module 9

You start with the todo app installed with Helm:

```text
Deployments   todo-app-frontend, todo-app-backend
Services      todo-app-frontend, todo-app-backend
IngressRoute  todo-app                 http://<TRAINING_HOST>/<your-namespace>/  ->  frontend
Middleware    todo-app-strip-prefix    cuts /<your-namespace> off the URL
```

**How Traefik picks a route:** every request that arrives at the training address is compared with **all** IngressRoutes in the cluster.
If more than one rule matches, the **longest rule wins**:

```text
Request: http://<TRAINING_HOST>/john-smith/api/info

  PathPrefix(`/john-smith`)        matches   (from Helm)
  PathPrefix(`/john-smith/api`)    matches   longer -> this one wins   (step 2)
```

## 🛠️ Steps

### Step 0: Get ready (once)

1. Go to the folder:

    ```bash
    cd 10-advanced-ingress
    ```

2. **This checks that the app from module 9 is there:**

    ```bash
    helm list
    kubectl get deployments,services,ingressroute,middleware
    ```

    ✅ **Expected result:** `todo-app` with `STATUS deployed`, and the objects from the box above. Not there? Do module 9 first.

3. **This saves 3 values in your terminal**, so all commands below work by copy-paste:
    - `NS` = your namespace (read from your kubeconfig)
    - `BASE` = the training address. **Replace `<TRAINING_HOST>` once**, with the address from the trainer
    - `APP` = the address of your app: `BASE` + `/` + `NS`

    **macOS / Linux / Git Bash**

    ```bash
    NS=$(kubectl config view --minify -o jsonpath='{..namespace}')
    BASE="http://<TRAINING_HOST>"
    APP="$BASE/$NS"
    echo "$APP"
    ```

    **Windows PowerShell**

    ```powershell
    $NS = kubectl config view --minify -o jsonpath='{..namespace}'
    $BASE = "http://<TRAINING_HOST>"
    $APP = "$BASE/$NS"
    echo $APP
    ```

    ✅ **Expected result:** your app address, for example `http://a2b4...elb.eu-central-1.amazonaws.com/john-smith`. Open it in the browser: your todo app.

    > ❗ New terminal? These 3 values are gone. Run this part again.

4. **This writes your namespace into all YAML files of this folder**, in place of `<YOUR_NAMESPACE>`:

    **macOS / Linux / Git Bash**

    ```bash
    perl -pi -e "s/<YOUR_NAMESPACE>/$NS/g" *.yaml
    grep -h "match:" *.yaml
    ```

    **Windows PowerShell**

    ```powershell
    Get-ChildItem *.yaml | ForEach-Object { (Get-Content $_.FullName) -replace '<YOUR_NAMESPACE>', $NS | Set-Content $_.FullName }
    Select-String -Path *.yaml -Pattern "match:"
    ```

    ✅ **Expected result:** the routes now show your namespace, for example:

    ```text
    match: PathPrefix(`/john-smith/api`)
    match: Host(`john-smith.training.local`)
    match: PathPrefix(`/john-smith/split`)
    ```

    From now on the files are ready. You don't have to change them.

    > 🪟 In all commands below, Windows PowerShell users write `curl.exe` instead of `curl`.

### Step 1: How Pods find each other (DNS)

**The problem:** the frontend calls the backend just by the name `todo-app-backend`. How does that work? And can you call a Service in **another** namespace?

**What you learn:** every Service has a **full name**. The short name only works inside your own namespace.

1. **This asks, from inside the frontend container, which address the name `todo-app-backend` has:**

    ```bash
    kubectl exec deploy/todo-app-frontend -- nslookup todo-app-backend
    ```

    ✅ **Expected result** (real output, namespace `john-smith`):

    ```text
    nslookup: can't resolve '(null)': Name does not resolve      <- ignore this line, it is a small bug of nslookup
    Name:      todo-app-backend                                    <- the name you asked for
    Address 1: 172.20.95.89 todo-app-backend.john-smith.svc.cluster.local
               ^^^^^^^^^^^^ ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
               the IP        the full name
    ```

    **What this tells you:**
    - `172.20.95.89` is the IP of the **Service** `todo-app-backend`, not of a Pod. `kubectl get service todo-app-backend` shows the same IP. It never changes, even when the backend Pod is replaced.
    - `todo-app-backend.john-smith.svc.cluster.local` is the **full name** of the Service:

    | Part | Meaning |
    |---|---|
    | `todo-app-backend` | the Service name |
    | `john-smith` | the namespace |
    | `svc.cluster.local` | "a Service in this cluster" |

    So when the frontend calls `http://todo-app-backend`, the cluster DNS turns that name into `172.20.95.89`, and the Service sends it on to the backend Pod.

2. **This shows the DNS settings of the frontend container**, to see why the short name works:

    ```bash
    kubectl exec deploy/todo-app-frontend -- cat /etc/resolv.conf
    ```

    ✅ **Expected result** (real output):

    ```text
    search john-smith.svc.cluster.local svc.cluster.local cluster.local eu-central-1.compute.internal
    nameserver 172.20.0.10
    options ndots:5
    ```

    **What this tells you:**
    - `nameserver 172.20.0.10`: every name lookup in the container goes to the **cluster DNS** at this IP.
    - `search ...`: when you write a short name like `todo-app-backend`, the container adds these endings, one after another, until one works. The first one is `.john-smith.svc.cluster.local`, so `todo-app-backend` becomes `todo-app-backend.john-smith.svc.cluster.local`.
    - So the short name only works for Services in **your own** namespace. For another namespace you need the full name.

3. **This calls the backend of another participant**, from inside your frontend. Ask your neighbor for their namespace and put it in place of `<NEIGHBOR_NAMESPACE>`:

    ```bash
    kubectl exec deploy/todo-app-frontend -- curl -s http://todo-app-backend.<NEIGHBOR_NAMESPACE>.svc.cluster.local/api/info
    ```

    ✅ **Expected result:** `We <3 Kubernetes`.

    **What this tells you:** your frontend reached the backend in **another** namespace, only by using its full name. Nothing stopped it.

    > A namespace separates **names** and **rights**, but **not the network**. Every Pod can call every Service in the cluster.
    > To block that, Kubernetes has **NetworkPolicies** ("only the frontend may call the backend"). They are not turned on in our training cluster.

### Step 2: Send `/api` straight to the backend

**The problem:** right now every API call takes a detour:

```text
browser -> Traefik -> frontend (nginx) -> backend
```

The frontend's only job here is to pass `/api/...` on. That is an extra hop: slower, and if the frontend has a problem, the API is down too.

**The solution:** a second IngressRoute that sends `/<your-namespace>/api/...` **directly** to the backend:

```text
browser -> Traefik -> backend
```

1. **This calls the API the old way, and shows the headers of the answer** (`-i`):

    ```bash
    curl -i "$APP/api/info"
    ```

    ✅ **Expected result** (real output):

    ```text
    HTTP/1.1 200 OK                <- the status: OK
    Server: nginx/1.16.1           <- WHO answered last: the nginx in the frontend
    ...
    We <3 Kubernetes               <- the answer itself, from the backend
    ```

    **What this tells you:** the headers are the lines before the text. `Server: nginx` is the frontend's "fingerprint": the answer came from the backend, but it went **through the frontend**.

2. Look at [`api-route.yaml`](api-route.yaml). The two important lines:
    - `match: PathPrefix(`/<your-namespace>/api`)`: this route is for all URLs that start with `/<your-namespace>/api`
    - `name: todo-app-backend` under `services:`: send them to the **backend** Service, not the frontend

3. **This creates the new route, and lists all routes in your namespace:**

    ```bash
    kubectl apply -f api-route.yaml
    kubectl get ingressroute
    ```

    ✅ **Expected result:** 2 IngressRoutes: `todo-app` (from Helm) and `todo-app-api` (new).

4. **This calls the API again, to see which way it goes now:**

    ```bash
    curl -i "$APP/api/info"
    ```

    ✅ **Expected result** (real output):

    ```text
    HTTP/1.1 200 OK
    ...                            <- no "Server: nginx" line anymore
    We <3 Kubernetes
    ```

    **What this tells you:** the same answer, but the nginx fingerprint is gone, so the frontend was **not** on the way. Traefik sent the request straight to the backend, because `/<your-namespace>/api` is the longer rule.

    The app in the browser still works: its `/api` calls now also go straight to the backend.

### Step 3: Route by host name, with a login from Traefik

**The problem:** the training has **one** address for everyone, and until now we told the apps apart by the **path** (`/john-smith/`, `/max/`).
Real websites use **names** instead: `shop.example.com`, `blog.example.com`. All of them can point to the same Traefik.
And: you want a login in front of an app, but the app has no login of its own.

**The solution:** a route that looks at the **host name** (the name before the first `/` in the URL), plus a **login done by Traefik**.

1. Look at [`host-route.yaml`](host-route.yaml). It has 3 parts:
    - an IngressRoute with `match: Host(`<your-namespace>.training.local`)`: only requests for this name
    - a Middleware with `basicAuth`: "ask for user and password first"
    - a Secret with the user `trainee` and the password `traefik123`

2. **This creates the route, the login Middleware and the Secret:**

    ```bash
    kubectl apply -f host-route.yaml
    ```

3. The name `<your-namespace>.training.local` doesn't exist in DNS, so your browser can't open it. But `curl` can send any host name to the training address.
   **This sends a request for that host name, without a password:**

    ```bash
    curl -i -H "Host: $NS.training.local" "$BASE/"
    ```

    ✅ **Expected result** (real output, first line):

    ```text
    HTTP/1.1 401 Unauthorized
    ```

    **What this tells you:** `401` means "you must log in first". Two things worked at once:
    - Traefik found your route **by the host name**. Otherwise you would get `404 page not found`.
    - The login Middleware stopped the request. Your app never saw it.

4. **This sends the same request, with user and password:**

    ```bash
    curl -s -u trainee:traefik123 -H "Host: $NS.training.local" "$BASE/"
    ```

    ✅ **Expected result:** HTML starting with `<!doctype html>` and `<title>Kubernetes Training</title>`. That's your frontend.

    **What this tells you:** with the right user and password, Traefik lets the request through to your frontend.

    > In real projects, a DNS record like `todo.example.com` points to the load balancer, and the browser sends the host name by itself.
    > Module 4 had a login **inside the app**. This login is in **Traefik**: it works for any app, even one without its own login.

### Step 4: Add a header to every answer

**The problem:** you want every answer to carry an extra header, for example security settings, or "which server answered". Changing the app for that means: new code, new image, new deployment.

**The solution:** a Traefik **Middleware**. It is a step **between** the browser and the app: it can change the request or the answer. The app doesn't know about it.

1. **This creates two Middlewares** from [`middlewares.yaml`](middlewares.yaml): `todo-app-headers` (adds a header) and `todo-app-ratelimit` (used in step 5).
   They do **nothing yet**: a Middleware only works when a route uses it.

    ```bash
    kubectl apply -f middlewares.yaml
    kubectl get middleware
    ```

    ✅ **Expected result:** `todo-app-headers` and `todo-app-ratelimit` in the list.

2. Look at [`api-route-with-middlewares.yaml`](api-route-with-middlewares.yaml). It is the **same** route as `api-route.yaml` (same name `todo-app-api`), plus **2 lines**:

    ```yaml
          middlewares:
            - name: todo-app-strip-prefix
            - name: todo-app-headers        # step 4: adds the header X-Served-By (middlewares.yaml)
            - name: todo-app-ratelimit      # step 5: max 2 requests per second (middlewares.yaml)
    ```

3. **This replaces the route from step 2 with this new version:**

    ```bash
    kubectl apply -f api-route-with-middlewares.yaml
    ```

    ✅ **Expected result:** `ingressroute.traefik.io/todo-app-api configured` (changed, not new).

4. **This calls the API and shows the headers of the answer:**

    ```bash
    curl -i "$APP/api/info"
    ```

    ✅ **Expected result** (real output):

    ```text
    HTTP/1.1 200 OK
    X-Served-By: traefik-training    <- NEW: added by the Middleware
    ...
    We <3 Kubernetes
    ```

    **What this tells you:** this header doesn't come from the backend: its code didn't change. Traefik added it to the answer on the way back.

### Step 5: Protect the backend from too many requests

**The problem:** one user, a broken script or an attacker sends hundreds of requests per second. Your backend gets slow for **everybody**, or crashes.

**The solution:** a **rate limit** in Traefik: each client may send only a few requests per second. Everything above that is refused **before** it reaches your backend.
It is already on: the Middleware `todo-app-ratelimit` came with `api-route-with-middlewares.yaml` in step 4. The limit: 2 requests per second, short peaks up to 4.

1. **This sends 20 requests as fast as possible, and prints only the status code of each answer:**

    **macOS / Linux / Git Bash**

    ```bash
    for i in $(seq 1 20); do curl -s -o /dev/null -w "%{http_code} " "$APP/api/info"; done; echo
    ```

    **Windows PowerShell**

    ```powershell
    1..20 | ForEach-Object { curl.exe -s -o NUL -w "%{http_code} " "$APP/api/info" }
    ```

    ✅ **Expected result** (real output):

    ```text
    200 200 200 200 200 200 429 200 429 200 429 200 200 200 200 200 200 200 200 429
    ```

    **What this tells you:** each number is one request. `200` = it reached the backend. `429` = "Too Many Requests": Traefik refused it, and it **never reached** your backend.
    Not all are `429`, because each request needs some time over the internet, so you are only sometimes faster than the limit.

### Step 6: Test a new version with only a few users

**The problem:** you have a **new version** of your app. If you switch everybody to it and it has a bug, **all** users see the bug.

**The solution:** send only a **small part** of the users to the new version, for example 25%. If it works, give it more. If not, set it back to 0%. This is called a **canary**.
Here the "new version" is a tiny test app called `whoami`: it answers with its own name, so you can see who answered.

1. Look at [`split.yaml`](split.yaml). It has:
    - a Deployment and a Service `whoami`: the "new version"
    - an IngressRoute for `/<your-namespace>/split` with **two** Services: `todo-app-frontend` with `weight: 3`, and `whoami` with `weight: 1`
    - 3 + 1 = 4, so 3 of 4 requests (75%) go to the todo app and 1 of 4 (25%) to whoami

2. **This creates whoami and the split route, and shows the new Pod:**

    ```bash
    kubectl apply -f split.yaml
    kubectl get pods
    ```

    ✅ **Expected result:** a `whoami-...` Pod, `Running`.

3. **This sends 8 requests to the split route, and prints the first line of each answer:**

    **macOS / Linux / Git Bash**

    ```bash
    for i in $(seq 1 8); do curl -s "$APP/split/" | head -n 1; done
    ```

    **Windows PowerShell**

    ```powershell
    1..8 | ForEach-Object { curl.exe -s "$APP/split/" | Select-Object -First 1 }
    ```

    ✅ **Expected result** (real output):

    ```text
    <!doctype html>                         <- todo app
    <!doctype html>                         <- todo app
    Hostname: whoami-7c9b6596f5-vmgs7       <- the new version (whoami)
    <!doctype html>
    <!doctype html>
    <!doctype html>
    <!doctype html>
    Hostname: whoami-7c9b6596f5-vmgs7       <- the new version
    ```

    **What this tells you:** each line is one request. 2 of 8 went to the new version: that is the 25% from `weight: 1` (out of 3 + 1). Each request goes to one or the other, at random, but in this proportion.

4. Try it: in `split.yaml`, set both weights to `1`, and run `kubectl apply -f split.yaml` again: now it's 50/50. Set whoami to `0`: nobody goes to the new version anymore.

### Step 7: See everything

**This lists all routes and Middlewares in your namespace:**

```bash
kubectl get ingressroute,middleware
```

✅ **Expected result:** 4 IngressRoutes (`todo-app`, `todo-app-api`, `todo-app-host`, `todo-app-split`) and 5 Middlewares.

| URL | Goes to | Extra | Step |
|---|---|---|---|
| `$APP/` | frontend | (from Helm) | |
| `$APP/api/...` | backend directly | header, rate limit | 2, 4, 5 |
| host `<your-namespace>.training.local` | frontend | login by Traefik | 3 |
| `$APP/split/` | 75% frontend, 25% whoami | | 6 |

## ❗ Common errors

| You see | Why | Fix |
|---|---|---|
| `curl: (3) URL rejected` or an empty address | `$APP` / `$BASE` are not set in this terminal | Step 0.3 again |
| `404 page not found` | No route matches: the namespace was not filled in | Step 0.4 again, then apply the file again |
| Step 2: still `Server: nginx` | `api-route.yaml` not applied | `kubectl apply -f api-route.yaml`, then `kubectl get ingressroute` |
| `404` or `500` after step 4 | The route uses a Middleware that doesn't exist yet | `kubectl apply -f middlewares.yaml` first |
| Step 3: `401` even with the password | Wrong user or password | User `trainee`, password `traefik123` |
| PowerShell: `Invoke-WebRequest: A parameter cannot be found` | You wrote `curl` | Write `curl.exe` |

## 🧹 Clean up (only at the very end)

**This deletes everything from this module, and then the app from module 9:**

```bash
kubectl delete -f split.yaml -f host-route.yaml -f middlewares.yaml -f api-route-with-middlewares.yaml
helm uninstall todo-app
```

## 🤔 Questions

1. What is the full DNS name of the Service `todo-app-frontend` in the namespace `max`?
2. Two IngressRoutes match the same request. Which one does Traefik use?
3. What is the difference between the login in module 4 and the login in step 3?
4. When would you use a 90/10 traffic split in a real project?

## 📚 Links

- [Traefik: IngressRoute](https://doc.traefik.io/traefik/routing/providers/kubernetes-crd/)
- [Traefik: Middlewares](https://doc.traefik.io/traefik/middlewares/overview/)
- [DNS for Services and Pods](https://kubernetes.io/docs/concepts/services-networking/dns-pod-service/)
- [NetworkPolicies](https://kubernetes.io/docs/concepts/services-networking/network-policies/)

⬅️ Back to the [overview](../README.md)
