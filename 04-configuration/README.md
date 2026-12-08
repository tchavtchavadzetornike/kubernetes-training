# Module 4: Configuration

## 🎯 Goal

- Configure a container with **environment variables**
- Store a password in a **Secret** and use it in a Deployment
- Understand why Pods must be **restarted** to pick up a changed Secret

## 📖 Concept

Good container images are **configurable, not rebuilt**: the same image runs in dev, test and prod, and only the configuration changes.

| Way to configure | Use for | Example |
|---|---|---|
| `env:` with `value:` | Non-sensitive, simple values | `TODO_APP_AUTH: "on"` |
| **ConfigMap** | Non-sensitive values shared by several Pods | Feature flags, URLs |
| **Secret** | Sensitive values | Passwords, API tokens |

> ⚠️ **base64 is NOT encryption.** Anyone who can read the Secret can decode it in one second.
> Secrets are protected by **access rights** (RBAC), not by base64.

The frontend image supports **basic authentication** (a browser login popup) via these environment variables:

| Variable | Meaning | Default |
|---|---|---|
| `TODO_APP_AUTH` | `on` = login required | `off` |
| `TODO_APP_SECURITY_ENABLED` | `on` = log that security is enabled | (none) |
| `TODO_APP_AUTH_USERNAME` | Login user | `admin` |
| `TODO_APP_AUTH_PASSWORD` | Login password | `admin` |

## 🛠️ Steps

> `cd 04-configuration`
> Services and IngressRoute from module 3 must still exist: `kubectl get svc,ingressroute`

### Step 1: Turn on the login with environment variables

1. In [`todo-app-deployment.yaml`](todo-app-deployment.yaml), add two variables to the **frontend** container's `env:` list (below `BASE_HREF`):

    ```yaml
              env:
                - name: BASE_HREF
                  value: "./"
                - name: TODO_APP_AUTH
                  value: "on"
                - name: TODO_APP_SECURITY_ENABLED
                  value: "on"
    ```

    > Quote `"on"`! Unquoted, YAML may read `on` as the boolean `true`, and Kubernetes rejects it.

2. Apply and watch the frontend Pod being **replaced** (a new Pod starts, then the old one stops):

    ```bash
    kubectl apply -f todo-app-deployment.yaml
    kubectl get pods -w
    ```

3. Reload the app in your browser.

    ✅ **Expected result:** a login popup. Log in with `admin` / `admin`.

    > No popup? The old Pod may still answer for a few seconds while it shuts down. Wait ~10 seconds and reload.

### Step 2: Your own credentials in a Secret

1. Encode the values with base64:

    ```bash
    echo -n 'admin' | base64
    echo -n 'password123' | base64
    ```

    > `-n` matters! Without it, a newline is encoded too, and your password becomes `password123⏎`.

    <details>
    <summary>Windows PowerShell</summary>

    ```powershell
    [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("password123"))
    ```

    </details>

2. Put the results into [`todo-app-basic-auth-secret.yaml`](todo-app-basic-auth-secret.yaml) and create the Secret:

    ```bash
    kubectl apply -f todo-app-basic-auth-secret.yaml
    kubectl get secrets
    kubectl describe secret todo-app-basic-auth
    ```

    ✅ **Expected result:** `describe` shows the keys `username` and `password` with their **size** in bytes, but not their values (`5 bytes` and `11 bytes`).

3. Reference the Secret from the frontend container. Add to its `env:` list:

    ```yaml
                - name: TODO_APP_AUTH_USERNAME
                  valueFrom:
                    secretKeyRef:
                      name: todo-app-basic-auth   # name of the Secret
                      key: username               # key inside the Secret
                - name: TODO_APP_AUTH_PASSWORD
                  valueFrom:
                    secretKeyRef:
                      name: todo-app-basic-auth
                      key: password
    ```

4. Apply and test:

    ```bash
    kubectl apply -f todo-app-deployment.yaml
    ```

    ✅ **Expected result:** the browser login now needs `admin` / `password123`.
    (Use a private/incognito window: browsers remember basic-auth logins.)

    <details>
    <summary>💡 Login still accepts the old password?</summary>

    Your browser cached the old login. Open a private window, or test from the command line:

    ```bash
    kubectl exec deploy/todo-app-backend -- curl -s -o /dev/null -w '%{http_code}\n' http://todo-app-frontend/
    kubectl exec deploy/todo-app-backend -- curl -s -o /dev/null -w '%{http_code}\n' -u admin:password123 http://todo-app-frontend/
    ```

    `401` = login required, `200` = login OK.

    </details>

### Step 3: Change the Secret. Does the Pod notice?

1. Change the password in the Secret file to something else (base64-encoded!) and apply **only the Secret**:

    ```bash
    kubectl apply -f todo-app-basic-auth-secret.yaml
    ```

2. Try logging in with the new password. 🤔 It doesn't work. The **old** one still does!

    Environment variables are read **once, when the container starts**. A changed Secret doesn't restart anything.

3. Restart the frontend so it reads the new value:

    ```bash
    kubectl rollout restart deployment todo-app-frontend
    kubectl rollout status deployment todo-app-frontend
    ```

    ✅ **Expected result:** now the new password works.

## 🎁 Bonus

<details>
<summary>Create a Secret without base64 by hand</summary>

`kubectl` can generate the YAML for you (`--dry-run=client` means "don't send it to the cluster, just print it"):

```bash
kubectl create secret generic todo-app-basic-auth \
  --from-literal=username=admin \
  --from-literal=password=password123 \
  --dry-run=client -o yaml
```

Or use `stringData:` instead of `data:` in the YAML. There you write plain text and Kubernetes encodes it for you. Module 5 uses that.

</details>

<details>
<summary>Move <code>TODO_APP_AUTH</code> into a ConfigMap</summary>

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: todo-app-frontend-config
data:
  TODO_APP_AUTH: "on"
  TODO_APP_SECURITY_ENABLED: "on"
```

and load **all** its keys as environment variables at once:

```yaml
          envFrom:
            - configMapRef:
                name: todo-app-frontend-config
```

</details>

## 🏁 Checkpoint

- [ ] The app asks for a login
- [ ] The credentials come from the Secret `todo-app-basic-auth`
- [ ] You know why `rollout restart` was needed in Step 3

## 🤔 Questions

1. Is a Secret encrypted? Who can read it?
2. Why should you never commit real passwords in a Secret YAML file to Git?
3. When does a container read its environment variables?

## 📚 Links

- [Secrets](https://kubernetes.io/docs/concepts/configuration/secret/)
- [ConfigMaps](https://kubernetes.io/docs/concepts/configuration/configmap/)
- [Define environment variables](https://kubernetes.io/docs/tasks/inject-data-application/define-environment-variable-container/)

➡️ Next: [Module 5: Persistence](../05-persistence/README.md)
