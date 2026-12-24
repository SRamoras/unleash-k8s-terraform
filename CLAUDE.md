# CLAUDE.md

Graded individual project: deploy **Unleash v8.4.0** (feature flag platform) from source to a minikube cluster created and deployed **only with Terraform**, in `dev` and `prod` workspaces.

- Full brief: `docs/PROJECT.md` — App brief: `docs/APP_UNLEASH_README.md` — Progress: `TASKS.md` (keep it updated as tasks are done).
- Target: 20/20 with zero penalties. When in doubt, follow the letter of `docs/PROJECT.md` and record the reasoning for README → Design decisions.
- Keep track of what AI was used for in `docs/AI_USAGE.md`, as it happens (README section 9 is mandatory, −1 without it).
- Folders are created as tasks progress — no `.gitkeep` placeholders.
- The user communicates in Portuguese (pt-PT); reply in Portuguese. Repo content (README, code, comments, commits) in English.
- `src/` contains upstream's own `CLAUDE.md` and `AGENTS.md`. They are upstream's contribution rules, not this project's: this file wins.

## Layout

```
README.md            entry point the trainer follows (9 required sections)
.devcontainer/       dev container (Docker-in-Docker) with the pinned tools
.env.example         Compose credentials template (.env never committed)
compose.yaml         local run: db + api + frontend
trivy-api.txt        trivy image reports
trivy-frontend.txt
src/                 upstream Unleash @ 57bd8f062cb0848efcf550ae84deacba3dd5a1cd — build context of both images
src/.dockerignore    shared .dockerignore (exists upstream; we extend it in its own commit)
api/Dockerfile
frontend/Dockerfile  also generates the nginx config (a separate nginx.conf would be outside the build context)
scripts/fix-pod-network.sh   run by infra/cluster: recreates system pods that started before Calico (DNS fails otherwise)
scripts/load-image.sh   minikube -p <profile> image load <image>
infra/cluster/       Terraform: minikube_cluster
infra/platform/      Terraform: namespace, Envoy Gateway, images, app
chart/               own Helm chart of the app (+1 bonus) — CHOSEN approach
docs/                project and app briefs, AI_USAGE.md
```

## Hard rules (penalties if broken)

- **Never** `kubectl apply` / `helm install` as a deploy step. Everything via `terraform apply`. `kubectl` only for inspection/verification (including `port-forward`).
- **Never** commit: `.env`, secret `.tfvars`, Terraform state, kubeconfig, keys. Commit `.env.example`, `*.secrets.tfvars.example`, `dev.tfvars`, `prod.tfvars`, `.terraform.lock.hcl`.
- **Never** use upstream images, compose files, Helm charts (incl. `Unleash/helm-charts`) or k8s manifests. Reading them to understand the app is OK.
- Upstream files in `src/` change only when strictly needed for containers — each change in **its own commit** and documented in README → Design decisions. This includes `src/.dockerignore`.
- The upstream copy into `src/` is a commit on its own. Stage it with **`git add -f src/`**, right after copying and before any install or build: upstream's own `.gitignore` files match 4 tracked files, including `frontend/src/openapi/index.ts`, which the frontend build needs. A plain `git add` silently drops them and a clean clone no longer builds. Check: `git ls-files src | wc -l` = **7516**.
- Commit at least once per stage (images, compose, cluster, deployment). Only commit when the user asks.

## Dev container

- `.devcontainer/devcontainer.json`: Docker-in-Docker, with Docker, Terraform, minikube, kubectl, Helm and Trivy at fixed versions. Commit `devcontainer-lock.json` too. If a version changes there, change it in README → Prerequisites and in `required_version`.
- It is a convenience, not a requirement (the brief allows the cluster inside or outside a dev container): every README command must also work on a host with the same tools.
- Docker-in-Docker, not the module's docker-outside-of-docker: the minikube node and Terraform share one Docker daemon and network, so the API address in the Terraform outputs is reachable, and nothing mixes with the host's clusters.
- **Never mix host and container for the same environment.** The Terraform state is in the shared project folder, but the cluster exists only in the Docker where it was created. Destroy in the same place as the apply. Run `terraform init` again after switching (provider binaries differ per platform).
- Stopping the container (closing VS Code) stops the cluster. `minikube start -p <profile>` brings it back but turns `default-storageclass` on again, and Terraform then reports drift. For evidence and final tests, destroy and create it again.
- Deleting the container's Docker volume deletes the cluster: run `terraform destroy` first.
- Access from the host browser: `kubectl port-forward` to the Envoy Service on 8080, which VS Code forwards. The address given by `minikube tunnel` is only reachable from inside the container.
- `~/.minikube` uses its own volume (`unleash-minikube-config`): the minikube feature's default volume is shared with other dev containers and showed the module's `lab` profile here.

## Terraform conventions

- Pinned versions: Terraform `required_version`, every provider, every chart.
- Every variable has `description` and `type`. Nothing env-specific hard-coded.
- Secrets: `sensitive = true`, no default, in `<workspace>.secrets.tfvars` (gitignored) + committed `.example`.
- Cluster: `scott-the-programmer/minikube`, driver `docker`, `cni = "calico"`, addons `storage-provisioner-rancher`, `storage-provisioner` (minikube always turns it on: undeclared, every plan shows a change) and `metrics-server`, without `default-storageclass`; name uses `terraform.workspace`; nodes/cpus/memory are variables; cert/key outputs `sensitive`.
- Platform reads cluster via `terraform_remote_state` with `workspace = terraform.workspace`. With the local backend also set `workspace_dir = "${path.module}/../cluster/terraform.tfstate.d"`: `path` only applies to the `default` workspace, so with `path` alone `dev`/`prod` are looked up inside `infra/platform/` itself.
- Images: `kreuzwerker/docker` `docker_image` with `build {}`; tag derived from a hash of the build inputs (both Dockerfiles, `src/.dockerignore` and the source; leave out `node_modules`, `dist`, `build`); `null_resource` runs `scripts/load-image.sh` with `triggers` on image ID; app resources `depends_on` the load; `imagePullPolicy` compatible with a loaded image.
- The Dockerfiles are outside the build context (`src/`). Pass `dockerfile` as an absolute path: `abspath("${path.module}/../../api/Dockerfile")`. Test this early.
- The app is deployed as a `helm_release` of our own chart in `chart/` (not `kubernetes_*` resources). Terraform passes values (image tags, replicas, resources, config) with `set`/`values`, secrets with `set_sensitive`. The chart owns every app object: ConfigMap, Secret, StatefulSet + headless Service, migration Job, Deployments, Services, GatewayClass/Gateway/HTTPRoutes, NetworkPolicies. Check with `helm lint chart/`.
- The app release uses `wait = true`, **`wait_for_jobs = true`** and a generous `timeout` (the default is 300 s).
- GatewayClass `controllerName: gateway.envoyproxy.io/gatewayclass-controller`; the Gateway references it via `gatewayClassName`. Name the GatewayClass per release/env to avoid clashes (it is cluster-scoped).
- Gateway API CRDs don't exist at plan time. With our own chart in a `helm_release` this should not break the plan (helm doesn't validate CRs at plan); the app release `depends_on` the Envoy Gateway release. **One full `terraform apply` is the documented flow, no `-target`.** Only if testing on a fresh cluster proves it necessary, switch to a first `terraform apply -target=helm_release.envoy_gateway` here, in `TASKS.md` and in the README, so that only one version exists.
- Migration Job: a **normal Job, not a Helm hook**. A `post-install` hook only runs after `--wait` sees every resource ready, and the api cannot become ready without the tables the Job creates: a deadlock until timeout. Jobs are immutable, so put the image tag in the Job name. See "Migrations" below.
- Pod templates carry a checksum annotation of the ConfigMap/Secret so config changes roll out. Not on the Job: its template cannot change under the same name.
- Reaching the Gateway from the host (trainer accepts minikube for this): **`minikube tunnel -p <profile>`** for the Envoy LoadBalancer Service. It must stay running in its own terminal and may ask for sudo (routes, port 80). Until it runs, the Service has no external IP. Alternative, without sudo: `kubectl port-forward` to the Envoy Service. Do not use NodePort + `minikube ip`: with the docker driver the node IP is not reachable on macOS, Windows or WSL. Inside the dev container, `port-forward` is the one that works from the host browser. Both commands go in README → Deploy/Verify.
- Resources (trainer: the amounts are free, but **must be justified**): cluster nodes/CPUs/memory, requests/limits of every container, and dev vs prod. Measure with `kubectl top` (addon `metrics-server`) at idle and during use, derive requests/limits from that, and record measurement → value → reason in README → Design decisions. The brief's minimums still apply: prod has ≥ 2 replicas of api and frontend, and higher requests/limits than dev.
- Providers in `platform/` are configured from the remote-state outputs (host, CA, client cert/key), never from a committed kubeconfig.
- Destroy order: `platform/` before `cluster/`.
- Before finishing Terraform changes: `terraform fmt -check -recursive` and `terraform validate` in both dirs.

Typical flow (per env):
```
cd infra/cluster  && terraform init && terraform workspace select -or-create dev && terraform apply -var-file=dev.tfvars
cd ../platform    && terraform init && terraform workspace select -or-create dev \
  && terraform apply -var-file=dev.tfvars -var-file=dev.secrets.tfvars

# access: leave running in a second terminal
minikube tunnel -p unleash-dev
# address to open in the browser
kubectl get gateway -n <ns> -o jsonpath='{.items[0].status.addresses[0].value}'

# alternative without sudo → http://localhost:8080 (the Service name is generated, so select it by label)
kubectl -n envoy-gateway-system port-forward \
  "$(kubectl -n envoy-gateway-system get svc -l gateway.envoyproxy.io/owning-gateway-name=<gateway> -o name)" 8080:80
```

## Unleash specifics (from the app brief and the v8.4.0 source)

- **api**: repo root of `src/`, Express/TypeScript, pnpm, port **4242**. Build: `pnpm install` → `pnpm prepare:backend` → `pnpm prune --prod`; final stage still needs `node_modules`. Upstream runs as `node` → we must use a numeric `USER` (e.g. `1000`).
  - Install with `--frozen-lockfile --ignore-scripts`: otherwise the `prepare` script runs a full build, which fails in the dependency layer where the source is not copied yet.
  - Files needed before the install: `package.json`, `pnpm-lock.yaml`, `pnpm-workspace.yaml`, `patches/`, `frontend/package.json`.
  - Prune with `CI=true` and `--ignore-scripts`, as it asks for confirmation without a TTY.
  - Upstream builds on `node:24.22.1-alpine3.23`; `engines` accepts `>=22`. pnpm is pinned by `packageManager` (12.22.0) through corepack.
- At startup `src/lib/app.ts` reads `index.html` and `favicon.ico` from the API public folder → keep those files in the API image or disable the frontend startup code (that would be an upstream change).
  - Chosen: copy the **source** files `frontend/index.html` and `frontend/public/favicon.ico` to `<workdir>/frontend/build/`. They do not come from `frontend/build`, so no frontend build is needed in the API image and `.dockerignore` can exclude that folder.
- **frontend**: `src/frontend/`, React + Vite + pnpm, static files. No API URL setting: uses relative same-origin paths and a `baseUriPath` meta tag (`frontend/src/utils/formatPath.ts`). Same origin required:
  - Compose: frontend web server (nginx) proxies `/api`, `/auth`, `/logout`, `/health` to `api:4242`.
  - K8s: HTTPRoutes route those prefixes to the api Service and `/` to the frontend.
  - Also route `/invite` in both: the UI calls it for sign-up links.
  - `index.html` has `::baseUriPath::`, `::cdnPrefix::`, `::faviconPrefix::`, `::uiFlags::` and `::unleashToken::` placeholders that the API normally fills in. nginx does not, so replace them with `sed` in the frontend Dockerfile, with the API's defaults (empty; `{}` for `uiFlags`). This is done on the build output, not in `src/`.
  - The nginx config is generated inside `frontend/Dockerfile` (`COPY` only sees the `src/` context). A heredoc needs BuildKit; the Terraform docker provider uses the legacy builder on Windows, so use `RUN printf` there.
  - nginx refuses to start if the proxy host does not resolve → make it a variable (`API_UPSTREAM`): `api:4242` in Compose, the api Service in K8s.
- **db**: official `postgres` (pinned tag, 15 or newer: older is unsupported by v8.4.0), port 5432, StatefulSet + headless Service + `volumeClaimTemplates`. `storageClassName` set explicitly from a value/variable (default `local-path`, created by the `storage-provisioner-rancher` addon; binding mode `WaitForFirstConsumer`, so the PVC stays `Pending` until the Pod is scheduled — that is normal). Set `PGDATA` to a subdirectory of the mount.
- Env: `DATABASE_HOST/NAME/USERNAME/PASSWORD` (or `DATABASE_URL`), `DATABASE_SSL=false`, `DATABASE_DISABLE_MIGRATION`, `UNLEASH_DEFAULT_ADMIN_USERNAME/PASSWORD`, `INIT_FRONTEND_API_TOKENS`, `INIT_BACKEND_API_TOKENS`, `UNLEASH_FRONTEND_API_ORIGINS` (default `*` → restrict it).
  - `UNLEASH_SECRET` (session signing, goes in the Secret): when unset, each api replica generates one on first start and saves it to the db. Two replicas starting together could keep different values and reject each other's sessions. Set it explicitly.
  - Leave `SECURE_HEADERS` unset: it marks the session cookie `Secure`, and login would break over plain HTTP.
  - The admin account and the init tokens are only created on an empty database; changing the values later has no effect.
- **Migrations** (420+) run on every api start unless `DATABASE_DISABLE_MIGRATION` is set → run them **once** (Job) and disable them on the api replicas (prod has ≥2).
  - Upstream has no migrate-only command for the production image. These work on the built output, from the folder that contains `dist/`, without changing upstream:
    ```
    # Job
    node --input-type=module -e "import {createConfig} from './dist/lib/create-config.js'; import {migrateDb} from './dist/migrator.js'; await migrateDb(createConfig({})); process.exit(0)"
    # api initContainer: exit 0 = nothing pending, 1 = still pending or db unreachable; repeat until 0
    node --input-type=module -e "import {createConfig} from './dist/lib/create-config.js'; import {requiresMigration} from './dist/migrator.js'; process.exit(await requiresMigration(createConfig({})) ? 1 : 0)"
    ```
  - Order: db ready → Job (initContainer waits for the db) → api (initContainer waits for the migrations, same api image).
  - Do not use `node dist/server.js` as the Job: it never ends, and when startup fails it exits with code **0**, so a failure looks like success.
  - Compose has a single api, so there migrations can run in the api process.
- Probes: liveness `/health` (process only), readiness `/ready`; use a `startupProbe` or generous delays, as the api only listens once startup is complete.
  - `/ready` does not detect a lost database in v8.4.0: `CHECK_DB_ON_READY` is ignored by a bug in `create-config.ts`. Say so in Design decisions; do not claim that `/ready` checks the db.
- NetworkPolicies: default-deny ingress in the namespace; allow from `envoy-gateway-system` to api/frontend, api and migration Job → db, DNS if egress is restricted.
- prod: api + frontend ≥ 2 replicas and higher requests/limits than dev.

## "It works when" (Verify)

Through the Gateway: log in as default admin → create a flag in project `default` and enable it in an environment → `kubectl delete pod -n <ns> <db-pod>` → after it returns, log in again and the flag is still there and enabled. Evidence in README: `curl /health` via Gateway, screenshot, kubectl output.
