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

_TODO: build commands. Trivy version and scan date._

## 4. Run locally

_TODO: `cp .env.example .env`, `docker compose up`._

## 5. Deploy

_TODO: exact commands for `dev` and `prod`, including creating `.env` and `.tfvars` from their `.example`._

## 6. Verify

_TODO: "It works when" check in each environment, with evidence._

## 7. Clean up

_TODO: `terraform destroy` in `infra/platform/`, then `infra/cluster/`._

## 8. Design decisions

_TODO: every Kubernetes object and setting, Secret vs configuration, dev vs prod._

### Changes to the upstream code

Each change is in its own commit.

| File | Change | Why |
|------|--------|-----|
| `src/.dockerignore` | Exclusions added at the end: `.git`, `.env`, `*.pem`, `*.key`, and the dependency and build folders. The upstream rules are unchanged. | `src/` is the build context of both images, so Docker reads this file. Upstream ignores everything and then allows whole folders back (`src`, `frontend`, `scripts`, ...), so a secret or a local build inside one of them would be sent to the build and could end up in a layer. The new rules come last because the last matching rule wins. |

## 9. AI usage

_TODO: tool, what it was used for, what was changed._
