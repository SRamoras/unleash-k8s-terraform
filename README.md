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
infra/cluster/        Terraform: the minikube cluster
infra/platform/       Terraform: namespace, Envoy Gateway, images and the application
chart/                own Helm chart of the application
docs/                 project and application briefs
```

## 1. Application

_TODO: what Unleash is, component diagram with ports and dependencies._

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

_TODO: "It works when" check in each environment, with evidence._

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

_TODO: every Kubernetes object and setting, Secret vs configuration, dev vs prod._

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
| `storage-provisioner` | minikube always turns it on. It is declared so that `terraform plan` shows no change after an apply |
| `kubernetes_version` | Without it the provider uses `stable`, which changes with time |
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

_TODO: tool, what it was used for, what was changed._
