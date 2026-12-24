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
chart/                optional: own Helm chart of the application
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

_TODO: memory and CPUs that Docker needs, once measured._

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

_TODO: exact commands for `dev` and `prod`, including creating `.env` and `.tfvars` from their `.example`._

## 6. Verify

_TODO: "It works when" check in each environment, with evidence._

## 7. Clean up

_TODO: `terraform destroy` in `infra/platform/`, then `infra/cluster/`._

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
| `metrics-server` | Needed by `kubectl top`, used to choose requests and limits |
| `scripts/fix-pod-network.sh` | CoreDNS and other system pods can start before Calico is ready. They then get an address from another network and cluster DNS does not answer. Terraform runs this script after it creates the cluster: it waits for Calico and recreates those pods |
| 1 node in `dev`, 2 in `prod` | `prod` runs 2 replicas of the api and the frontend, which can then be on different nodes |

_TODO: justify CPUs and memory with measurements._

### Platform

| Setting | Why |
|---------|-----|
| `terraform_remote_state` with `workspace_dir` | Reads the address and certificates of the cluster from the state of `infra/cluster/`, in the same workspace, so no kubeconfig file is needed. `path` only applies to the `default` workspace |
| Envoy Gateway 1.10.1 | Its compatibility matrix lists Kubernetes 1.37, the version of the cluster; 1.9 stops at 1.36. The chart also installs the Gateway API definitions |
| `wait = true` on Envoy Gateway | Terraform only continues when the controller is ready |
| Image tag from a hash of the source and the Dockerfile | A change in either gives a new tag, so Kubernetes rolls out the new image. Files that `src/.dockerignore` leaves out do not count. Both images share the source hash because the UI imports code from the backend |
| `scripts/load-image.sh` | The nodes do not see the images of the local Docker. The script also checks that the image arrived, because `minikube image load` can fail without an error code |

### Changes to the upstream code

Each change is in its own commit.

| File | Change | Why |
|------|--------|-----|
| `src/.dockerignore` | Exclusions added at the end: `.git`, `.env`, `*.pem`, `*.key`, and the dependency and build folders. The upstream rules are unchanged. | `src/` is the build context of both images, so Docker reads this file. Upstream ignores everything and then allows whole folders back (`src`, `frontend`, `scripts`, ...), so a secret or a local build inside one of them would be sent to the build and could end up in a layer. The new rules come last because the last matching rule wins. |

## 9. AI usage

_TODO: tool, what it was used for, what was changed._
