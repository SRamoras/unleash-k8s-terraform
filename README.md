# Unleash on Kubernetes with Terraform

## Repository layout

```
README.md
.devcontainer/        optional dev container with the tools at fixed versions
.env.example          Compose credentials template (.env is not committed)
compose.yaml          local run: db + api + frontend
trivy-api.txt         Trivy report of the api image
trivy-frontend.txt    Trivy report of the frontend image
src/                  upstream Unleash at the pinned commit; build context of both images
src/.dockerignore     shared .dockerignore
api/Dockerfile
frontend/Dockerfile
scripts/load-image.sh minikube image load <image> into a profile
scripts/fix-pod-network.sh  recreates the system Pods that started before Calico
infra/cluster/        Terraform: the minikube cluster
infra/platform/       Terraform: namespace, Envoy Gateway, images and the application
chart/                own Helm chart of the application
docs/                 project and application briefs, AI usage log, screenshots
```

## 1. Application

[Unleash](https://github.com/Unleash/unleash) is a self-hosted feature flag platform. An admin logs in, creates feature flags in a project and turns them on or off in each environment. Other applications read the state of the flags through an SDK, so a feature can be turned on without a new deployment.

```mermaid
flowchart LR
    browser["Browser or SDK"] -->|"HTTP 80"| gateway["Gateway<br/>(Envoy)"]
    gateway -->|"/api /auth /logout<br/>/health /ready /invite"| api["api<br/>Node.js, port 4242"]
    gateway -->|"all other paths"| frontend["frontend<br/>nginx, port 8080"]
    api -->|"5432"| db[("db<br/>PostgreSQL, port 5432")]
    job["migrations Job<br/>runs once"] -->|"5432"| db
    db --- volume[("volume")]
```

| Component | What it does | Port | Depends on |
|-----------|--------------|------|------------|
| api | REST API and login. Built from `src/` | 4242 | db, with its tables created |
| frontend | The UI: static files served by nginx. Built from `src/frontend/`. The browser, not nginx, calls the api | 8080 | nothing in Kubernetes; the api in Compose |
| db | Projects, flags, users and sessions. Official PostgreSQL image | 5432 | its volume |
| migrations Job | Creates and updates the tables, with the api image | none | db |

The UI calls the api with relative paths, so both must have the same address. In Kubernetes the Gateway does that. In Compose there is no Gateway, and nginx sends the api paths to the api.

Upstream: https://github.com/Unleash/unleash — tag `v8.4.0`, commit `57bd8f062cb0848efcf550ae84deacba3dd5a1cd`.

## 2. Prerequisites

Use one of these two options, and stay in the same one from `terraform apply` to `terraform destroy`: the cluster only exists in the Docker where it was created.

**Dev container.** Needs Docker and VS Code with the Dev Containers extension. Open the repository and choose **Reopen in Container**. All the tools below are installed at these versions.

**Your own machine.** Install:

| Tool | Version |
|------|---------|
| Docker | 29.10 |
| Terraform | 1.17.3 |
| minikube | 1.39.0 |
| kubectl | 1.38.0 |
| Helm (only for `helm lint`) | 4.3.3 |
| Trivy (only for the scans) | 0.77.0 |

Docker needs about 6 GB of free memory for `dev` and 10 GB for `prod`: each node may use up to 4 GiB, `prod` has two, and the image builds need some too.

## 3. Build

From the repository root. `src/` is the build context of both images:

```bash
docker build -f api/Dockerfile -t unleash-api:8.4.0 src
docker build -f frontend/Dockerfile -t unleash-frontend:8.4.0 src
```

Scan the final images:

```bash
trivy image --output trivy-api.txt unleash-api:8.4.0
trivy image --output trivy-frontend.txt unleash-frontend:8.4.0
```

Reports made with **Trivy 0.77.0** on **2026-12-23**:

| Image | Report | Critical | High | Medium | Low |
|-------|--------|----------|------|--------|-----|
| api | [trivy-api.txt](trivy-api.txt) | 0 | 48 | 40 | 14 |
| frontend | [trivy-frontend.txt](trivy-frontend.txt) | 5 | 34 | 36 | 60 |

## 4. Run locally

Create the credentials file and change its values. Do it before the first start: the database user, the admin account and the tokens are only created on an empty database.

```bash
cp .env.example .env
```

Build and start. The database starts first, then the api, then the frontend, each one only when the previous is healthy:

```bash
docker compose up -d --build --wait
```

Open http://localhost:8080 and log in with `UNLEASH_DEFAULT_ADMIN_USERNAME` and `UNLEASH_DEFAULT_ADMIN_PASSWORD` from `.env`.

```bash
docker compose down      # stop, the data stays in the volume
docker compose down -v   # stop and delete the data
```

## 5. Deploy

Run everything from the repository root, one environment at a time: destroy one (see [Clean up](#7-clean-up)) before creating the other.

Change the secrets before the first apply: the database user, the admin account and the tokens are only created on an empty database. Log in with `admin_username` and `admin_password` from that file. If Compose is running, stop it first, as it uses the same port.

### `dev`

```bash
# 1. Secrets: create the file, then change its values
cp infra/platform/dev.secrets.tfvars.example infra/platform/dev.secrets.tfvars

# 2. Cluster
terraform -chdir=infra/cluster init
terraform -chdir=infra/cluster workspace select -or-create dev
terraform -chdir=infra/cluster apply -var-file=dev.tfvars

# 3. Envoy Gateway, images and the application, in one apply
terraform -chdir=infra/platform init
terraform -chdir=infra/platform workspace select -or-create dev
terraform -chdir=infra/platform apply -var-file=dev.tfvars -var-file=dev.secrets.tfvars

# 4. Access: leave it running in a second terminal, then open http://localhost:8080
kubectl --context unleash-dev -n envoy-gateway-system port-forward \
  "$(kubectl --context unleash-dev -n envoy-gateway-system get svc -l gateway.envoyproxy.io/owning-gateway-name=unleash -o name)" 8080:80
```

### `prod`

```bash
# 1. Secrets: create the file, then change its values
cp infra/platform/prod.secrets.tfvars.example infra/platform/prod.secrets.tfvars

# 2. Cluster
terraform -chdir=infra/cluster init
terraform -chdir=infra/cluster workspace select -or-create prod
terraform -chdir=infra/cluster apply -var-file=prod.tfvars

# 3. Envoy Gateway, images and the application, in one apply
terraform -chdir=infra/platform init
terraform -chdir=infra/platform workspace select -or-create prod
terraform -chdir=infra/platform apply -var-file=prod.tfvars -var-file=prod.secrets.tfvars

# 4. Access: leave it running in a second terminal, then open http://localhost:8080
kubectl --context unleash-prod -n envoy-gateway-system port-forward \
  "$(kubectl --context unleash-prod -n envoy-gateway-system get svc -l gateway.envoyproxy.io/owning-gateway-name=unleash -o name)" 8080:80
```

### Access with `minikube tunnel`

Alternative to `port-forward` when the tools are on your own machine. It gives the Gateway its own address. Leave it running in a second terminal; it may ask for the sudo password:

```bash
minikube tunnel -p unleash-dev    # or unleash-prod
```

The address to open:

```bash
kubectl --context unleash-dev -n unleash get gateway unleash -o jsonpath='{.status.addresses[0].value}'
```

Without the tunnel, the Gateway shows `PROGRAMMED False` (`AddressNotAssigned`). This is normal with minikube, and `port-forward` works anyway.

## 6. Verify

The check of the application brief, through the Gateway. Do it in each environment, after [Deploy](#5-deploy), with `port-forward` running.

In the browser, at http://localhost:8080:

1. Log in with `admin_username` and `admin_password` from the `.secrets.tfvars` file of the environment.
2. In the `Default` project, create the feature flag `demo-flag` and enable it in `development`.
3. Delete the database Pod, wait for the new one, log in again. The flag is still there and enabled:

```bash
kubectl config use-context unleash-dev    # or unleash-prod
kubectl delete pod unleash-db-0 -n unleash
kubectl wait --for=condition=Ready pod/unleash-db-0 -n unleash --timeout=120s
```

The evidence below does the same steps with `curl` (needs `jq`). To repeat it, set these first:

```bash
URL=http://localhost:8080
LOGIN='{"username":"<admin_username>","password":"<admin_password>"}'
```

The Gateway shows `PROGRAMMED False` because `minikube tunnel` was not running. It only means that it has no external address: see [Access with `minikube tunnel`](#access-with-minikube-tunnel).

### Evidence: `dev`

Objects:

```console
$ kubectl get nodes
NAME          STATUS   ROLES           AGE     VERSION
unleash-dev   Ready    control-plane   9m51s   v1.37.0

$ kubectl get all -n unleash
NAME                                               READY   STATUS      RESTARTS   AGE
pod/unleash-api-689fd5f8b6-8kfsj                   1/1     Running     0          7m22s
pod/unleash-db-0                                   1/1     Running     0          7m22s
pod/unleash-frontend-6d5c748787-7649g              1/1     Running     0          7m22s
pod/unleash-migrations-1875e485a443-d4f86d-vcx2r   0/1     Completed   0          7m22s

NAME                       TYPE        CLUSTER-IP       EXTERNAL-IP   PORT(S)    AGE
service/unleash-api        ClusterIP   10.104.195.174   <none>        4242/TCP   7m22s
service/unleash-db         ClusterIP   None             <none>        5432/TCP   7m22s
service/unleash-frontend   ClusterIP   10.111.207.191   <none>        8080/TCP   7m22s

NAME                               READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/unleash-api        1/1     1            1           7m22s
deployment.apps/unleash-frontend   1/1     1            1           7m22s

NAME                                          DESIRED   CURRENT   READY   AGE
replicaset.apps/unleash-api-689fd5f8b6        1         1         1       7m22s
replicaset.apps/unleash-frontend-6d5c748787   1         1         1       7m22s

NAME                          READY   AGE
statefulset.apps/unleash-db   1/1     7m22s

NAME                                               STATUS     COMPLETIONS   DURATION   AGE
job.batch/unleash-migrations-1875e485a443-d4f86d   Complete   1/1           33s        7m22s

$ kubectl get pvc,configmap,secret,networkpolicy -n unleash
NAME                                      STATUS   VOLUME                                     CAPACITY   ACCESS MODES   STORAGECLASS   VOLUMEATTRIBUTESCLASS   AGE
persistentvolumeclaim/data-unleash-db-0   Bound    pvc-c4a80c71-b377-44f9-bd43-9f7d27ccc7d5   1Gi        RWO            local-path     <unset>                 7m22s

NAME                         DATA   AGE
configmap/kube-root-ca.crt   1      7m45s
configmap/unleash-config     7      7m22s

NAME                                   TYPE                 DATA   AGE
secret/sh.helm.release.v1.unleash.v1   helm.sh/release.v1   1      7m22s
secret/unleash-secret                  Opaque               7      7m22s

NAME                                                               POD-SELECTOR                                                                                             AGE
networkpolicy.networking.k8s.io/unleash-api-and-migrations-to-db   app.kubernetes.io/component=db,app.kubernetes.io/instance=unleash,app.kubernetes.io/name=unleash         7m22s
networkpolicy.networking.k8s.io/unleash-default-deny               <none>                                                                                                   7m22s
networkpolicy.networking.k8s.io/unleash-gateway-to-api             app.kubernetes.io/component=api,app.kubernetes.io/instance=unleash,app.kubernetes.io/name=unleash        7m22s
networkpolicy.networking.k8s.io/unleash-gateway-to-frontend        app.kubernetes.io/component=frontend,app.kubernetes.io/instance=unleash,app.kubernetes.io/name=unleash   7m22s

$ kubectl get gatewayclass
NAME          CONTROLLER                                      ACCEPTED   AGE
unleash-dev   gateway.envoyproxy.io/gatewayclass-controller   True       7m22s

$ kubectl get gateway,httproute -n unleash
NAME                                        CLASS         ADDRESS   PROGRAMMED   AGE
gateway.gateway.networking.k8s.io/unleash   unleash-dev             False        7m22s

NAME                                                   HOSTNAMES   AGE
httproute.gateway.networking.k8s.io/unleash-api                    7m22s
httproute.gateway.networking.k8s.io/unleash-frontend               7m22s
```

Health through the Gateway:

```console
$ curl -si $URL/health
HTTP/1.1 200 OK
content-type: application/json; charset=utf-8
content-length: 17
etag: W/"11-l2KnpZDAVe3o03fvxU6zoCm989A"
vary: Accept-Encoding
date: Fri, 25 Dec 2026 21:14:16 GMT

{"health":"GOOD"}
```

Steps 1 and 2, log in, create the flag and enable it:

```console
$ curl -s -c cookies -o /dev/null -w 'login: %{http_code}\n' -H 'Content-Type: application/json' -d "$LOGIN" $URL/auth/simple/login
login: 200

$ curl -s -b cookies -o /dev/null -w 'create: %{http_code}\n' -H 'Content-Type: application/json' -d '{"name":"demo-flag","type":"release"}' $URL/api/admin/projects/default/features
create: 201

$ curl -s -b cookies -o /dev/null -w 'strategy: %{http_code}\n' -H 'Content-Type: application/json' -d '{"name":"flexibleRollout","parameters":{"rollout":"100","stickiness":"default","groupId":"demo-flag"}}' $URL/api/admin/projects/default/features/demo-flag/environments/development/strategies
strategy: 200

$ curl -s -b cookies -o /dev/null -w 'enable: %{http_code}\n' -X POST -H 'Content-Type: application/json' $URL/api/admin/projects/default/features/demo-flag/environments/development/on
enable: 200

$ curl -s -b cookies $URL/api/admin/projects/default/features/demo-flag | jq -c '{name, environments: [.environments[] | {name, enabled}]}'
{"name":"demo-flag","environments":[{"name":"development","enabled":true},{"name":"production","enabled":false}]}
```

![demo-flag enabled in the development environment, in dev](docs/images/flag-dev.png)

Step 3, delete the database Pod. The new Pod uses the same volume, so the flag is still there and enabled:

```console
$ kubectl get pod unleash-db-0 -n unleash
NAME           READY   STATUS    RESTARTS   AGE
unleash-db-0   1/1     Running   0          7m28s

$ kubectl delete pod unleash-db-0 -n unleash
pod "unleash-db-0" deleted from unleash namespace

$ kubectl wait --for=condition=Ready pod/unleash-db-0 -n unleash --timeout=120s
pod/unleash-db-0 condition met

$ kubectl get pods -n unleash
NAME                                           READY   STATUS      RESTARTS   AGE
unleash-api-689fd5f8b6-8kfsj                   1/1     Running     0          7m32s
unleash-db-0                                   1/1     Running     0          3s
unleash-frontend-6d5c748787-7649g              1/1     Running     0          7m32s
unleash-migrations-1875e485a443-d4f86d-vcx2r   0/1     Completed   0          7m32s

$ curl -s -c cookies -o /dev/null -w 'login: %{http_code}\n' -H 'Content-Type: application/json' -d "$LOGIN" $URL/auth/simple/login
login: 200

$ curl -s -b cookies $URL/api/admin/projects/default/features/demo-flag | jq -c '{name, environments: [.environments[] | {name, enabled}]}'
{"name":"demo-flag","environments":[{"name":"development","enabled":true},{"name":"production","enabled":false}]}
```

### Evidence: `prod`

Objects:

```console
$ kubectl get nodes
NAME               STATUS   ROLES           AGE     VERSION
unleash-prod       Ready    control-plane   4m1s    v1.37.0
unleash-prod-m02   Ready    <none>          3m49s   v1.37.0

$ kubectl get all -n unleash
NAME                                               READY   STATUS      RESTARTS   AGE
pod/unleash-api-78b869674f-78hxv                   1/1     Running     0          49s
pod/unleash-api-78b869674f-rlw8q                   1/1     Running     0          49s
pod/unleash-db-0                                   1/1     Running     0          49s
pod/unleash-frontend-6cbcf54b7-c69hb               1/1     Running     0          49s
pod/unleash-frontend-6cbcf54b7-pg8kw               1/1     Running     0          49s
pod/unleash-migrations-1875e485a443-d4f86d-jxshk   0/1     Completed   0          49s

NAME                       TYPE        CLUSTER-IP       EXTERNAL-IP   PORT(S)    AGE
service/unleash-api        ClusterIP   10.97.209.179    <none>        4242/TCP   49s
service/unleash-db         ClusterIP   None             <none>        5432/TCP   49s
service/unleash-frontend   ClusterIP   10.107.162.187   <none>        8080/TCP   49s

NAME                               READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/unleash-api        2/2     2            2           49s
deployment.apps/unleash-frontend   2/2     2            2           49s

NAME                                         DESIRED   CURRENT   READY   AGE
replicaset.apps/unleash-api-78b869674f       2         2         2       49s
replicaset.apps/unleash-frontend-6cbcf54b7   2         2         2       49s

NAME                          READY   AGE
statefulset.apps/unleash-db   1/1     49s

NAME                                               STATUS     COMPLETIONS   DURATION   AGE
job.batch/unleash-migrations-1875e485a443-d4f86d   Complete   1/1           39s        49s

$ kubectl get pvc,configmap,secret,networkpolicy -n unleash
NAME                                      STATUS   VOLUME                                     CAPACITY   ACCESS MODES   STORAGECLASS   VOLUMEATTRIBUTESCLASS   AGE
persistentvolumeclaim/data-unleash-db-0   Bound    pvc-49655327-fa25-402c-b311-6c88e48cbee5   2Gi        RWO            local-path     <unset>                 49s

NAME                         DATA   AGE
configmap/kube-root-ca.crt   1      72s
configmap/unleash-config     7      49s

NAME                                   TYPE                 DATA   AGE
secret/sh.helm.release.v1.unleash.v1   helm.sh/release.v1   1      49s
secret/unleash-secret                  Opaque               7      49s

NAME                                                               POD-SELECTOR                                                                                             AGE
networkpolicy.networking.k8s.io/unleash-api-and-migrations-to-db   app.kubernetes.io/component=db,app.kubernetes.io/instance=unleash,app.kubernetes.io/name=unleash         49s
networkpolicy.networking.k8s.io/unleash-default-deny               <none>                                                                                                   49s
networkpolicy.networking.k8s.io/unleash-gateway-to-api             app.kubernetes.io/component=api,app.kubernetes.io/instance=unleash,app.kubernetes.io/name=unleash        49s
networkpolicy.networking.k8s.io/unleash-gateway-to-frontend        app.kubernetes.io/component=frontend,app.kubernetes.io/instance=unleash,app.kubernetes.io/name=unleash   49s

$ kubectl get gatewayclass
NAME           CONTROLLER                                      ACCEPTED   AGE
unleash-prod   gateway.envoyproxy.io/gatewayclass-controller   True       49s

$ kubectl get gateway,httproute -n unleash
NAME                                        CLASS          ADDRESS   PROGRAMMED   AGE
gateway.gateway.networking.k8s.io/unleash   unleash-prod             False        49s

NAME                                                   HOSTNAMES   AGE
httproute.gateway.networking.k8s.io/unleash-api                    49s
httproute.gateway.networking.k8s.io/unleash-frontend               49s
```

Health through the Gateway:

```console
$ curl -si $URL/health
HTTP/1.1 200 OK
content-type: application/json; charset=utf-8
content-length: 17
etag: W/"11-l2KnpZDAVe3o03fvxU6zoCm989A"
vary: Accept-Encoding
date: Fri, 25 Dec 2026 21:17:53 GMT

{"health":"GOOD"}
```

Steps 1 and 2, log in, create the flag and enable it:

```console
$ curl -s -c cookies -o /dev/null -w 'login: %{http_code}\n' -H 'Content-Type: application/json' -d "$LOGIN" $URL/auth/simple/login
login: 200

$ curl -s -b cookies -o /dev/null -w 'create: %{http_code}\n' -H 'Content-Type: application/json' -d '{"name":"demo-flag","type":"release"}' $URL/api/admin/projects/default/features
create: 201

$ curl -s -b cookies -o /dev/null -w 'strategy: %{http_code}\n' -H 'Content-Type: application/json' -d '{"name":"flexibleRollout","parameters":{"rollout":"100","stickiness":"default","groupId":"demo-flag"}}' $URL/api/admin/projects/default/features/demo-flag/environments/development/strategies
strategy: 200

$ curl -s -b cookies -o /dev/null -w 'enable: %{http_code}\n' -X POST -H 'Content-Type: application/json' $URL/api/admin/projects/default/features/demo-flag/environments/development/on
enable: 200

$ curl -s -b cookies $URL/api/admin/projects/default/features/demo-flag | jq -c '{name, environments: [.environments[] | {name, enabled}]}'
{"name":"demo-flag","environments":[{"name":"development","enabled":true},{"name":"production","enabled":false}]}
```

![demo-flag enabled in the development environment, in prod](docs/images/flag-prod.png)

Step 3, delete the database Pod. The new Pod uses the same volume, so the flag is still there and enabled:

```console
$ kubectl get pod unleash-db-0 -n unleash
NAME           READY   STATUS    RESTARTS   AGE
unleash-db-0   1/1     Running   0          51s

$ kubectl delete pod unleash-db-0 -n unleash
pod "unleash-db-0" deleted from unleash namespace

$ kubectl wait --for=condition=Ready pod/unleash-db-0 -n unleash --timeout=120s
pod/unleash-db-0 condition met

$ kubectl get pods -n unleash
NAME                                           READY   STATUS      RESTARTS   AGE
unleash-api-78b869674f-78hxv                   1/1     Running     0          55s
unleash-api-78b869674f-rlw8q                   1/1     Running     0          55s
unleash-db-0                                   1/1     Running     0          3s
unleash-frontend-6cbcf54b7-c69hb               1/1     Running     0          55s
unleash-frontend-6cbcf54b7-pg8kw               1/1     Running     0          55s
unleash-migrations-1875e485a443-d4f86d-jxshk   0/1     Completed   0          55s

$ curl -s -c cookies -o /dev/null -w 'login: %{http_code}\n' -H 'Content-Type: application/json' -d "$LOGIN" $URL/auth/simple/login
login: 200

$ curl -s -b cookies $URL/api/admin/projects/default/features/demo-flag | jq -c '{name, environments: [.environments[] | {name, enabled}]}'
{"name":"demo-flag","environments":[{"name":"development","enabled":true},{"name":"production","enabled":false}]}
```

## 7. Clean up

The platform goes first: without the cluster, Terraform could no longer remove what is in it. This also deletes the data.

`dev`:

```bash
terraform -chdir=infra/platform workspace select dev
terraform -chdir=infra/platform destroy -var-file=dev.tfvars -var-file=dev.secrets.tfvars
terraform -chdir=infra/cluster workspace select dev
terraform -chdir=infra/cluster destroy -var-file=dev.tfvars
```

`prod`:

```bash
terraform -chdir=infra/platform workspace select prod
terraform -chdir=infra/platform destroy -var-file=prod.tfvars -var-file=prod.secrets.tfvars
terraform -chdir=infra/cluster workspace select prod
terraform -chdir=infra/cluster destroy -var-file=prod.tfvars
```

## 8. Design decisions

### Base images

All of them use Alpine to stay small, and a fixed tag so that every build starts from the same version.

| Image | Used for | Why |
|-------|----------|-----|
| `node:24.22.1-alpine3.23` | build of both images, runtime of the api | Unleash needs Node 22 or newer, and upstream builds v8.4.0 with this version |
| `nginxinc/nginx-unprivileged:1.30.6-alpine3.24` | runtime of the frontend | The UI is only static files, so Node is not needed. This variant is ready to run as a non-root user on port 8080. It replaced 1.29.4 after the first Trivy scan: 135 findings instead of 328 |
| `postgres:17.12-alpine3.24` | database | Official image. Unleash v8.4.0 needs PostgreSQL 15 or newer |

### Cluster

| Setting | Why |
|---------|-----|
| `cni = "calico"` | The default CNI accepts NetworkPolicies but does not enforce them |
| `storage-provisioner-rancher`, without `default-storageclass` | `local-path` must be the only default StorageClass, or the PVC of the database could go to the wrong one. The `standard` class also exists, but it is not a default |
| `storage-provisioner` | minikube always turns it on. It is declared so that `terraform plan` does not show it as a change after an apply |
| `default-storageclass` in a second plan | On macOS, outside the dev container, minikube turned this addon on in every cluster we created, so the next `terraform plan` in `infra/cluster` shows 1 change that turns it off. It is harmless: `local-path` was still the only default. Applying again removes the change |
| `kubernetes_version` | Without it the provider uses `stable`, which changes with time. It is also set on the cluster itself, so Terraform keeps it in the state and a new version creates the cluster again |
| `metrics-server` | Needed by `kubectl top`, used to choose requests and limits |
| `scripts/fix-pod-network.sh` | CoreDNS and other system pods can start before Calico is ready. They then get an address from another network and cluster DNS does not answer. Terraform runs this script after it creates the cluster: it waits for Calico and recreates those pods |
| 1 node in `dev`, 2 in `prod` | `prod` runs 2 replicas of the api and the frontend, which can then be on different nodes |

### Resources

Measured on 2026-12-25 in both environments, with `kubectl top` and the cgroup counters of each container. The load was 8 clients through the Gateway for 72 seconds, about 230 requests per second (UI files, SDK API and admin API), all answered with 200. This is far more than a few people using the UI, and close to the rate limit of the Unleash admin API (6000 requests per minute).

| Container | Memory, highest | CPU under load | `dev` request / limit | `prod` request / limit |
|-----------|-----------------|----------------|-----------------------|------------------------|
| api | 127 MiB (`dev`), 160 MiB (`prod`) | 125m (`dev`), 88m per replica (`prod`) | 100m, 256Mi / 1 CPU, 512Mi | 200m, 384Mi / 1500m, 768Mi |
| frontend | 23 MiB | 7m | 10m, 32Mi / 100m, 64Mi | 20m, 48Mi / 200m, 96Mi |
| db | 112 MiB (`dev`), 147 MiB (`prod`) | 72m (`dev`), 82m (`prod`) | 100m, 128Mi / 1 CPU, 256Mi | 200m, 256Mi / 1500m, 512Mi |
| migrations Job | 222 MiB | about 2.3 s of CPU in total | 100m, 256Mi / 1 CPU, 512Mi | same as `dev` |

- **Memory requests** are above the highest value measured, so the scheduler reserves what the Pod really uses. **Memory limits** are twice the request: a container that goes over its limit is killed, so there must be room to grow.
- **CPU requests** are close to the use under load. **CPU limits** are much higher because the api needs a lot of CPU for a short time when it starts, and a run without pauses between requests took it to 672m. A low limit would only make it slower.
- **`prod` is higher than `dev`** because it is meant for more users, and each replica must be able to take all the traffic when the other one is down. The Job does the same work in both, so it has the same values.

| Cluster | Value | Why |
|---------|-------|-----|
| Memory of each node | 4 GiB | The `dev` node used 2.1 GiB with everything running. The `prod` nodes used 1.8 GiB and 0.9 GiB. The rest is room for the limits above and for a rollout, when old and new Pods run together |
| CPUs of each node | 2 | The minimum that minikube accepts. With the docker driver it was not enforced in our tests (the node has no CPU quota), so the limits of the containers are what holds CPU use |

### `dev` and `prod`

Same code and same chart. Only the `.tfvars` files change:

| Setting | `dev` | `prod` | Why |
|---------|-------|--------|-----|
| Nodes | 1 | 2 | The replicas run on different nodes |
| Replicas of the api and the frontend | 1 | 2 | The application keeps answering when one Pod stops |
| Requests and limits | lower | higher | See [Resources](#resources) |
| Database volume | 1Gi | 2Gi | More flags and more history |
| Secrets | `dev.secrets.tfvars` | `prod.secrets.tfvars` | A leaked `dev` password does not open `prod` |

The database has one replica in both: a second PostgreSQL needs replication, which a StatefulSet does not give.

Login works with 2 api replicas because sessions are stored in the database and every replica signs them with the same `UNLEASH_SECRET`. Tested by logging in on each Pod and using that session on the other one.

### Platform

| Setting | Why |
|---------|-----|
| `terraform_remote_state` with `workspace_dir` | Reads the address and certificates of the cluster from the state of `infra/cluster/`, in the same workspace, so no kubeconfig file is needed. `path` only applies to the `default` workspace |
| Envoy Gateway 1.10.1 | Its compatibility matrix lists Kubernetes 1.37, the version of the cluster; 1.9 stops at 1.36. The chart also installs the Gateway API definitions |
| `wait = true` on Envoy Gateway | Terraform only continues when the controller is ready |
| Image tag from a hash of the source and the Dockerfile | A change in either gives a new tag, so Kubernetes rolls out the new image. Files that `src/.dockerignore` leaves out do not count. Both images share the source hash because the UI imports code from the backend |
| `scripts/load-image.sh` | The nodes do not see the images of the local Docker. The script also checks that the image arrived, because `minikube image load` can fail without an error code |

### Kubernetes objects

| Object | Why |
|--------|-----|
| Namespace | Keeps the application apart from the rest of the cluster. The NetworkPolicies apply to all of it |
| Deployments: api and frontend | They keep nothing on disk, so any Pod can be replaced by another, and the number of replicas can change |
| StatefulSet: db | The Pod always has the same name and always gets the same volume back. This is why the flags are still there after the Pod is deleted |
| `volumeClaimTemplates`, with `storageClassName` set | The volume is created with the StatefulSet. The class is written down, instead of using the default of the cluster, because another cluster may have a different one |
| Headless Service: db | There is one Pod and nothing to balance. The name resolves directly to it |
| Services: api and frontend | One fixed name for all the replicas. `ClusterIP`, so the only way in from outside is the Gateway |
| Job: migrations | See [Helm chart](#helm-chart) |
| GatewayClass, Gateway | The entry point, HTTP on port 80. The GatewayClass belongs to the whole cluster, so its name has the environment |
| HTTPRoutes | Give the api and the UI the same address. The longest path wins, so `/api` goes to the api and the rest to the frontend. `/invite` is there because the UI uses it for sign-up links |

### Probes

| Container | Startup | Readiness | Liveness |
|-----------|---------|-----------|----------|
| api | `/health`, up to 3 minutes | `/ready` | `/health` |
| frontend | none, nginx starts at once | `/` | `/` |
| db | `pg_isready`, up to 2 minutes | `pg_isready` | `pg_isready` |

- **Startup** gives time for a slow start. Without it, the liveness probe could restart a Pod that is only starting.
- **Readiness** decides if the Pod receives requests, and **liveness** if it is restarted. Liveness allows more failures, because a restart is worse than a short wait.
- The liveness probe of the api does not depend on the database. If it did, a database restart would also restart every api Pod, which fixes nothing.
- **Known limit:** in v8.4.0, `/ready` does not notice that the database is gone. Unleash has a setting for it, `CHECK_DB_ON_READY`, but `src/src/lib/create-config.ts` never reads it: `Boolean(options.checkDbOnReady) ?? ...` always has a value. We did not change it, because the application runs in containers without that. The api connects again by itself when the database is back, as shown in [Verify](#6-verify).

### Secret or configuration

The rule: a value goes in the Secret if someone could use it to get in.

| Where | Values | Why |
|-------|--------|-----|
| Secret | Database user and password, admin username and password | Give access to the data |
| Secret | `UNLEASH_SECRET` | Signs the sessions: whoever has it could forge one. When it is not set, each replica may create its own and refuse the sessions of the other |
| Secret | `INIT_FRONTEND_API_TOKENS`, `INIT_BACKEND_API_TOKENS` | API tokens: they can read the flags |
| ConfigMap | Database host, port and name, `UNLEASH_URL` | Only addresses |
| ConfigMap | `DATABASE_SSL=false` | The PostgreSQL container has no certificate. The traffic stays inside the cluster |
| ConfigMap | `DATABASE_DISABLE_MIGRATION=true` | The Job runs the migrations, not each replica |
| ConfigMap | `UNLEASH_FRONTEND_API_ORIGINS` | The default is `*`, any site. Here only the address of the application is allowed |

The Job only receives the database user and password from the Secret, because it needs nothing else. `SECURE_HEADERS` is not set: it only sends the session cookie over HTTPS, and the Gateway uses HTTP, so login would stop working.

Kubernetes Secrets are encoded, not encrypted, and the Terraform state also has these values in plain text. That is why the state is not committed.

### Network

| NetworkPolicy | What it allows |
|---------------|----------------|
| `unleash-default-deny` | Nothing enters the namespace. The other three open only what is needed |
| `unleash-gateway-to-api`, `unleash-gateway-to-frontend` | The Envoy namespace to the api (4242) and to the frontend (8080) |
| `unleash-api-and-migrations-to-db` | Only the api and the migrations Job to the database (5432). The frontend has no reason to reach it |

Only incoming traffic is limited. Outgoing traffic is open, so DNS works without a rule.

### Pod security

| Setting | Why |
|---------|-----|
| `runAsNonRoot` and a numeric `runAsUser` (api 1000, frontend 101, db 70) | Kubernetes can only check that a user is not root when it is a number |
| `allowPrivilegeEscalation: false`, all capabilities dropped, `RuntimeDefault` seccomp profile | Someone who takes over the process can do less. None of the containers needs more |
| `automountServiceAccountToken: false` | The application does not call the Kubernetes API, so it does not get a token for it |
| `topologySpreadConstraints` | Puts the replicas on different nodes when there is more than one. `ScheduleAnyway`, so that `dev`, with one node, also works |
| `imagePullPolicy: IfNotPresent` | The api and frontend images only exist in the nodes. With `Always`, Kubernetes would look for them on the internet and fail |

### Helm chart

The application is our own chart in `chart/`, deployed by Terraform with a `helm_release`. To check it without a cluster:

```bash
helm lint --strict chart -f chart/ci/test-values.yaml
helm template unleash chart -f chart/ci/test-values.yaml
```

| Decision | Why |
|----------|-----|
| Values come from Terraform | The chart has no environment in it. Images, replicas, resources and configuration come from the `.tfvars` files, and secrets go through `set_sensitive` |
| Required values have no default | A missing image or password stops the render with a clear message, instead of deploying something broken |
| `wait` and `wait_for_jobs` | The apply only succeeds when the tables exist and every Pod passes its probes |
| Checksum of the ConfigMap and the Secret in the api Pods | Pods only read them at start. A change gives new Pods. Not on the Job, which cannot be changed, nor on the frontend and the database, which would restart for nothing |
| `chartHash` value | Terraform does not see changes in the files of a local chart. This value changes with them, so they are deployed |
| Migrations in a normal Job | They run once, whatever the number of api replicas. A `post-install` hook would wait for the api, which waits for the tables. The name has the image tag and a hash of the settings, because a Job cannot be changed |
| The api waits in an init container | It only starts when no migration is pending, so it never serves requests without tables |
| `enableServiceLinks: false` | Kubernetes would add variables such as `UNLEASH_API_PORT` for each Service, in the same `UNLEASH_*` names that Unleash uses |

### Changes to the upstream code

Each change is in its own commit.

| File | Change | Why |
|------|--------|-----|
| `src/.dockerignore` | Exclusions added at the end: `.git`, `.env`, `*.pem`, `*.key`, and the dependency and build folders. The upstream rules are unchanged. | `src/` is the build context of both images, so Docker reads this file. Upstream ignores everything and then allows whole folders back (`src`, `frontend`, `scripts`, ...), so a secret or a local build inside one of them would be sent to the build and could end up in a layer. The new rules come last because the last matching rule wins. |

## 9. AI usage

Tool: **Claude Code** (Claude Opus 5.5, and Claude Opus 5.6 from 2026-12-23). It was used in every stage. The full log, one entry per piece of work, is in [docs/AI_USAGE.md](docs/AI_USAGE.md).

| Stage | What the AI did | What I decided or changed |
|-------|-----------------|---------------------------|
| Setup | Drafted the task list and the project rules from the briefs, explained the upstream code, wrote the dev container | Read the upstream files myself, added the answers of the trainer, chose Docker-in-Docker |
| Images | Corrected the api Dockerfile, wrote the frontend one, ran the Trivy scans | Wrote the first draft of the api Dockerfile, chose to extend the upstream `.dockerignore` instead of adding a file, had the comments cut |
| Compose | Wrote and tested `compose.yaml` and `.env.example` | Checked with the brief what Compose is for |
| Cluster and platform | Wrote and tested the Terraform code and the scripts | Asked for one part at a time and an explanation of each, kept the `.tfvars` files next to the code, asked for a check against the brief before committing |
| Helm chart | Wrote and tested the chart | Opened the application in my browser and logged in |
| Environments and evidence | Ran `dev` and `prod`, measured the resources, collected the evidence | Asked how the state and the workspaces work |
| README | Wrote most of the text | Asked for the explanations that it is based on |

Mistakes of the AI that testing or review found, all corrected:

- The migrations Job never reached the database, because `pg_isready` fails when the user has no name in the image.
- Changes in the chart files were not deployed, because Terraform does not see them. The `chartHash` value fixes it.
- The first load test was not valid: many requests were rejected by the rate limits of Unleash. It was repeated.
- It said that the `kubernetes_version` variable was not used, but it was.
