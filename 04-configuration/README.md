# Module 4: Configuration

## 🎯 Goal

- Configure a container with **environment variables**
- Store a password in a **Secret** and use it in a Deployment
- Understand why Pods must be **restarted** to pick up a changed Secret

## 📖 Concept

Good container images are **configurable, not rebuilt**: the same image runs in dev, test and prod, and only the configuration changes.

Example: in test you want the login **off**, in production **on**. You don't build two images. You build one image and give it a different setting.

### What is an environment variable?

A **name** and a **value**, for example `TODO_APP_AUTH=on`.

- You set it in the Deployment, on the container, under `env:`.
- Kubernetes gives it to the container when the container **starts**.
- The app inside reads it and changes how it behaves. Our frontend reads `TODO_APP_AUTH`: `on` = ask for a login.
- Which variables an app understands is decided by the **app**, not by Kubernetes. You find them in the app's documentation (for our app: the table below).

See all variables of a running container:

```bash
kubectl exec deploy/todo-app-frontend -- env
```

### Where can the value come from?

| Way to configure | Use for | Example |
|---|---|---|
| `env:` with `value:` | Non-sensitive, simple values | `TODO_APP_AUTH: "on"` |
| **ConfigMap** | Non-sensitive values shared by several Pods | Feature flags, URLs |
| **Secret** | Sensitive values | Passwords, API tokens |

### What is a Secret?

A Kubernetes object that stores **secret values**: passwords, tokens, keys. Each value has a **key** (a name), for example `username` and `password`.

- The Deployment **doesn't contain** the password. It only says: "take the value of key `password` from the Secret `todo-app-basic-auth`".
- So you can share the Deployment file. The password stays in the Secret.
- Under `data:` the values are written in **base64** (a way to write any data as plain letters).

> ⚠️ **base64 is NOT encryption.** Anyone who can read the Secret can decode it in one second.
> Secrets are protected by **access rights** (RBAC): who is allowed to read Secrets in this namespace. Not by base64.
> Never put a real password in a Git repository, not even in base64.

### From the Secret to the app

```text
Secret todo-app-basic-auth        key: password   value: cGFzc3dvcmQxMjM=
   |
   |  secretKeyRef: name = todo-app-basic-auth, key = password
   v
env variable TODO_APP_AUTH_PASSWORD = password123   (Kubernetes decodes the base64 for you)
   |
   v
the frontend app reads it at start and uses it as the login password
```

### When does the app see a change?

The container reads its environment variables **only once, when it starts**.

| You change... | What Kubernetes does | What you do |
|---|---|---|
| `env:` in the Deployment | Starts new Pods with the new values, then stops the old ones | Nothing. `kubectl apply` is enough |
| The **Secret** (or ConfigMap) | **Nothing.** Running Pods keep the old value | `kubectl rollout restart deployment <name>` |

The frontend image supports **basic authentication** (a browser login popup) via these environment variables:

| Variable | Meaning | Default |
|---|---|---|
| `TODO_APP_AUTH` | `on` = login required | `off` |
| `TODO_APP_SECURITY_ENABLED` | `on` = log that security is enabled | (none) |
| `TODO_APP_AUTH_USERNAME` | Login user | `admin` |
| `TODO_APP_AUTH_PASSWORD` | Login password | `admin` |

## 🛠️ Steps

You start where module 3 ended: the app opens in your browser.

### Step 0: Go to the folder

```bash
cd 04-configuration
kubectl get svc,ingressroute
```

✅ **Expected result:** your 2 Services and 1 IngressRoute from module 3.

### Step 1: Turn the login on

1. Open [`todo-app-deployment.yaml`](todo-app-deployment.yaml) and read it. The **frontend** container now has `env:`:

    ```yaml
              env:
                - name: TODO_APP_AUTH
                  value: "on"
    ```

    What it means: `env:` gives the app a setting. `TODO_APP_AUTH = "on"` tells the app to ask for a login.

    > `"on"` is in quotes. Without quotes YAML reads it as `true`, and you get an error.

2. Apply it:

    ```bash
    kubectl apply -f todo-app-deployment.yaml
    kubectl get pods
    ```

    ✅ **Expected result:** a new frontend Pod starts, the old one stops.

3. Reload the app in the browser.

    ✅ **Expected result:** a login popup. Log in with **admin / admin** (the default user and password of the app).

    > No popup? Wait 10 seconds and reload. The old Pod may still answer while it stops.

### Step 2: Your own password from a Secret

4. Make base64 text from the user and the password:

    ```bash
    echo -n 'admin' | base64          # → YWRtaW4=
    echo -n 'password123' | base64    # → cGFzc3dvcmQxMjM=
    ```

    > `-n` matters! Without it, a newline is added to your password.

    <details>
    <summary>Windows PowerShell</summary>

    ```powershell
    [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("admin"))
    [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("password123"))
    ```

    </details>

5. Open [`todo-app-basic-auth-secret.yaml`](todo-app-basic-auth-secret.yaml) and put the two values in:

    ```yaml
    data:
      username: YWRtaW4=
      password: cGFzc3dvcmQxMjM=
    ```

6. Create the Secret:

    ```bash
    kubectl apply -f todo-app-basic-auth-secret.yaml
    kubectl describe secret todo-app-basic-auth
    ```

    ✅ **Expected result:** `username: 5 bytes` and `password: 11 bytes`. The values themselves are hidden.

7. Tell the frontend to take the user and password from the Secret. In `todo-app-deployment.yaml`, **remove `# ` at the start of the 10 lines** under `# Step 7`. It must look like this:

    ```yaml
              env:
                - name: TODO_APP_AUTH
                  value: "on"
                - name: TODO_APP_AUTH_USERNAME
                  valueFrom:
                    secretKeyRef:
                      name: todo-app-basic-auth
                      key: username
                - name: TODO_APP_AUTH_PASSWORD
                  valueFrom:
                    secretKeyRef:
                      name: todo-app-basic-auth
                      key: password
    ```

    What it means: "The value is not here. Take it from the Secret `todo-app-basic-auth`, key `username` (or `password`)."

8. Apply it:

    ```bash
    kubectl apply -f todo-app-deployment.yaml
    ```

9. Open the app in a **private / incognito window** (the browser remembers the old login).

    ✅ **Expected result:** the login is now **admin / password123**.

### Step 3: Change the password. Does the app notice?

10. Make a new password and put its base64 text in the Secret file as `password:`:

    ```bash
    echo -n 'newpass' | base64
    ```

11. Apply **only the Secret**:

    ```bash
    kubectl apply -f todo-app-basic-auth-secret.yaml
    ```

12. Log in with `newpass` in a new private window.

    ❌ **Expected result:** it doesn't work. The **old** password still works.

    Why? The app reads its settings only **once, when it starts**. Changing the Secret doesn't restart anything.

13. Restart the frontend:

    ```bash
    kubectl rollout restart deployment todo-app-frontend
    kubectl get pods
    ```

14. Log in again in a new private window.

    ✅ **Expected result:** `newpass` works now.

### Step 4: All settings from one ConfigMap

A **ConfigMap** is like a Secret, but for normal settings: plain text, no base64. Here we put **all** settings into one ConfigMap and load them with one block.

15. Read [`todo-app-config.yaml`](todo-app-config.yaml). Every key under `data:` becomes an environment variable.

16. Read [`todo-app-deployment-configmap.yaml`](todo-app-deployment-configmap.yaml). The frontend has no `env:` anymore, only:

    ```yaml
              envFrom:
                - configMapRef:
                    name: todo-app-config
    ```

    What it means: "take **all** values of the ConfigMap `todo-app-config`".

    > `envFrom` + `configMapRef` = all values. `env` + `valueFrom` + `configMapKeyRef` = one value. Don't mix them up.

17. Apply both, the ConfigMap first:

    ```bash
    kubectl apply -f todo-app-config.yaml
    kubectl apply -f todo-app-deployment-configmap.yaml
    kubectl exec deploy/todo-app-frontend -- env | grep -E "TODO_APP_(AUTH|SECURITY)"
    ```

    ✅ **Expected result:** 4 variables: `TODO_APP_AUTH`, `TODO_APP_SECURITY_ENABLED`, `TODO_APP_AUTH_USERNAME`, `TODO_APP_AUTH_PASSWORD`.

18. Log in with **admin / password123** in a new private window.

    > ⚠️ Now the password is in a ConfigMap. `kubectl describe configmap todo-app-config` shows it in plain text. OK for this demo. Real passwords belong in a Secret.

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

## ❗ Common errors

| You see | Why | Fix |
|---|---|---|
| Pod status `CreateContainerConfigError` | The Secret doesn't exist, or the Secret name or key is wrong | `kubectl describe pod <name>`. Events say which Secret or key is missing |
| `cannot unmarshal bool into ... of type string` | `on` without quotes. YAML reads it as `true` | Write `"on"` |
| `illegal base64 data` | Plain text under `data:` | Encode it with base64, or use `stringData:` |
| Login fails with the right password | base64 was made without `-n`, so it contains a newline | `echo -n 'password123' \| base64` |
| The old password still works | You changed the Secret, but the Pod still has the old value | `kubectl rollout restart deployment todo-app-frontend` |
| No login popup after a change | The browser remembers your last login | Use a private (incognito) window |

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
