# Tasks — Unleash on Kubernetes with Terraform

Brief: [docs/PROJECT.md](docs/PROJECT.md) · App: [docs/APP_UNLEASH_README.md](docs/APP_UNLEASH_README.md)

Objetivo: **20/20** = 19 pts dos critérios + 1 bónus do Helm chart (ou 20 completos), **zero penalizações**.

Regras sempre ativas:
- pelo menos **1 commit por fase** (images, compose, cluster, deployment) — nunca um único commit "final" (−2)
- deploy **só** com `terraform apply` — nunca `kubectl apply` / `helm install` à mão (−2)
- nunca commitar `.env`, `*.secrets.tfvars`, state, kubeconfig, chaves (−2)
- nada do upstream: imagens, compose, charts (`Unleash/helm-charts`), manifests (critério = 0)
- cada alteração a ficheiros em `src/` (incluindo `.dockerignore`) → commit próprio + explicação em Design decisions (−1 cada)
- ir anotando o uso de IA à medida em `docs/AI_USAGE.md` (secção 9 do README; sem ela −1)

---

## Respostas do formador

- **Recursos:** a quantidade é livre, mas tem de ser **justificada** (ver fases 5 e 8)
- **Acesso ao Gateway:** pode ser com o minikube → `minikube tunnel` (dentro do dev container usa-se `port-forward`, ver fase 0)

---

## 0. Setup do repositório

- [x] Repositório GitHub **público** novo (não o fork do enunciado)
- [x] Copiar Unleash `v8.4.0` (`57bd8f062cb0848efcf550ae84deacba3dd5a1cd`) para `src/`, sem `.git`, mantendo `LICENSE`
- [x] **`git add -f src/`** logo a seguir à cópia, antes de qualquer install ou build: os `.gitignore` do upstream apanham 4 ficheiros que fazem parte do código, incluindo `frontend/src/openapi/index.ts`, sem o qual o frontend não compila num clone limpo
- [x] Confirmar que não falta nada: `git ls-files src | wc -l` → **7516**
- [x] Commit **isolado** só com `src/`, mensagem com URL upstream + commit
- [x] `.gitignore`, `README.md` esqueleto com o layout (as pastas criam-se à medida das tasks)
- [x] Confirmar que o `.gitignore` da raiz não exclui nada de `src/` nem os `.example`
- [x] Criar `docs/AI_USAGE.md` (ferramenta, para quê, o que foi alterado)
- [x] Ler o código relevante: `Dockerfile` upstream, `src/lib/app.ts`, `frontend/src/utils/formatPath.ts`, config de DB/migrations (`src/lib/create-config.ts`, `src/migrator.ts`, scripts do `package.json`)
- [x] Perceber os comandos já identificados no CLAUDE.md: correr **só** as migrations, verificar se há migrations pendentes, arrancar o servidor (`node dist/server.js`)

### Dev container (opcional, não dá pontos: garante as mesmas versões em todo o lado)

- [x] `.devcontainer/devcontainer.json` com Docker-in-Docker e versões fixas (Docker, Terraform, minikube, kubectl, Helm, Trivy)
- [x] testar: contentor constrói, Terraform cria um cluster minikube com Calico lá dentro, `minikube image load` e `terraform destroy` funcionam
- [x] abrir no VS Code (**Reopen in Container**) e confirmar que a porta 8080 chega ao browser do Mac
- [x] Docker Desktop → Resources: subir a memória (agora ~23 GB; estava em ~8 GB, partilhados com os outros clusters e contentores) e parar o cluster `lab` quando não for preciso
- [x] **commit** de `.devcontainer/` (os dois ficheiros)
- [ ] fazer sempre `apply` e `destroy` de um ambiente no mesmo sítio (dentro **ou** fora do contentor): o state é partilhado, o cluster não

## 1. Imagens — 3 pts

- [x] `src/.dockerignore` partilhado: `.git`, `.env`, `*.pem`, `*.key`, `node_modules`, `**/node_modules`, `build`, `dist`, `frontend/build`, `coverage`, …
  - [x] já existe no upstream, em formato allow-list (`*` seguido de `!src`, `!frontend`, …): acrescentar as exclusões **no fim** e com `**/` (ex. `**/*.pem`), porque a última regra ganha
  - [x] confirmar que `patches/`, `frontend/index.html` e `frontend/public/` continuam no contexto
  - [x] commit próprio + Design decisions
- [x] `api/Dockerfile`
  - [x] multi-stage: `pnpm install` → `pnpm prepare:backend` → `pnpm prune --prod` → stage final só com `dist/` + `node_modules` prod + `package.json` + os dois ficheiros do frontend abaixo
  - [x] dependências (`package.json`, `pnpm-lock.yaml`, `pnpm-workspace.yaml`, `patches/`, `frontend/package.json`) copiadas e instaladas **antes** do código (cache de layers)
  - [x] install com `--frozen-lockfile --ignore-scripts` (sem isto, o script `prepare` tenta fazer o build completo antes de haver código); prune com `CI=true` e `--ignore-scripts`
  - [x] base pequena com tag fixa (ex. `node:24.22.1-alpine3.23`, a do upstream; aceita ≥ 22), pnpm com versão fixa (corepack)
  - [x] `USER 1000` (numérico), não `node`; ficheiros com owner certo
  - [x] `EXPOSE 4242`, `CMD` em forma exec
  - [x] resolver o arranque do frontend embutido, sem mexer no upstream: copiar `frontend/index.html` e `frontend/public/favicon.ico` (os do código-fonte, não os do build) para `<workdir>/frontend/build/`
  - [x] nenhum segredo em nenhuma layer (`docker history` limpo)
- [x] `frontend/Dockerfile`
  - [x] stage build: Vite com pnpm (deps antes do código, com os mesmos ficheiros e `--ignore-scripts`)
  - [x] em Alpine, `apk add grep`: o build corre `check-imports.rc`, que usa `grep --include`
  - [x] stage final: `nginxinc/nginx-unprivileged:<tag fixa>`, só os estáticos + configuração do nginx
  - [x] configuração do nginx **gerada dentro do Dockerfile**, em `/etc/nginx/templates/` (um `nginx.conf` em `frontend/` fica fora do contexto `src/` e o `COPY` falha). Heredoc precisa de BuildKit; em Windows, com o provider docker do Terraform, usar `RUN printf`
  - [x] `USER 101` numérico; porta não privilegiada (8080)
  - [x] meta tag `baseUriPath` correta no `index.html` (vazia = raiz); substituir também `::cdnPrefix::`, `::faviconPrefix::`, `::unleashToken::` (vazios) e `::uiFlags::` (`{}`) com `sed` no resultado do build
  - [x] SPA fallback (`try_files $uri /index.html`)
  - [x] proxy same-origin para Compose: `/api`, `/auth`, `/logout`, `/health`, `/invite` → api (host do upstream via env/template, ex. `API_UPSTREAM`; tem de resolver no arranque, senão o nginx não inicia)
- [x] `trivy image` nas duas imagens finais → `trivy-api.txt`, `trivy-frontend.txt`
- [x] anotar **versão do Trivy + data** no README
- [x] **Commit: images**

## 2. Compose — 2 pts

- [x] `compose.yaml`: `db` (`postgres:<tag fixa>`, versão ≥ 15, + named volume), `api`, `frontend` (build dos Dockerfiles, context `src/`)
- [x] healthchecks: db `pg_isready`, api `/health` (ou `/ready`), frontend HTTP
- [x] `start_period` generoso na api: aqui há uma só api e as migrations correm no arranque dela
- [x] `depends_on: condition: service_healthy` (api ← db, frontend ← api)
- [x] credenciais via `.env`; commit só `.env.example`
- [x] `DATABASE_SSL=false`, admin default, `UNLEASH_SECRET`, `UNLEASH_FRONTEND_API_ORIGINS` restrito (não `*`)
- [x] testar: login admin, criar flag, ativar, `docker compose down && up` → flag persiste
- [x] **Commit: compose**

## 3. Cluster — `infra/cluster/`

- [x] `versions.tf`: `required_version` + provider `scott-the-programmer/minikube` com versões fixas
- [x] `minikube_cluster`: `driver = "docker"`, `cni = "calico"`, `addons = ["storage-provisioner-rancher", "storage-provisioner", "metrics-server"]` **sem** `default-storageclass`
- [x] `cluster_name = "unleash-${terraform.workspace}"`
- [x] variáveis com `description` + `type`: nodes, cpus, memory, kubernetes_version
- [x] outputs: host, CA, client cert, client key, nome do perfil (**cert/key `sensitive = true`**)
- [x] `dev.tfvars`, `prod.tfvars` (commitados)
- [x] `terraform fmt -check` + `validate`; commit `.terraform.lock.hcl`
- [x] verificar: `kubectl get pods -n kube-system` (calico a correr), `kubectl get storageclass` → `local-path` é a única default (`standard` também existe)
- [x] confirmar o DNS num cluster acabado de criar: no exercício 10, o CoreDNS arrancou antes do Calico e foi preciso reiniciá-lo. Se voltar a acontecer, resolver no Terraform, para o fluxo do README continuar só com `terraform apply` → aconteceu; resolvido com `scripts/fix-pod-network.sh`, corrido pelo Terraform
- [x] **Commit: cluster**

## 4. Platform + aplicação — `infra/platform/`

### Base
- [x] `terraform_remote_state` (backend local) com `workspace = terraform.workspace` e `workspace_dir = "${path.module}/../cluster/terraform.tfstate.d"` (só com `path`, os workspaces `dev` e `prod` seriam procurados dentro de `infra/platform/`)
- [x] providers `kubernetes`, `helm`, `kreuzwerker/docker`, `null` com versões fixas, configurados com os outputs do remote state (sem ficheiro kubeconfig)
- [x] namespace da app (`kubernetes_namespace_v1`)
- [x] Envoy Gateway `helm_release` (`oci://docker.io/envoyproxy/gateway-helm`, versão fixa) em `envoy-gateway-system`, `create_namespace = true`, `wait = true`
- [x] CRDs da Gateway API no plan: um só `terraform apply`, **sem** `-target` (o helm não valida CRs no plan). Testar num cluster novo; só se falhar, passar a um apply inicial `-target=helm_release.envoy_gateway` e atualizar o CLAUDE.md, este ficheiro e o README
- [x] **acesso ao Gateway a partir do host** (Works depende disto): `minikube tunnel -p <profile>` para o LoadBalancer do Envoy, sempre a correr noutro terminal (pode pedir sudo). Alternativa sem sudo: `kubectl port-forward` para o Service do Envoy. Não usar NodePort + `minikube ip`: com o driver docker não é acessível em macOS, Windows e WSL. Dentro do dev container, só o `port-forward` chega ao browser do Mac. Documentar os dois comandos no README

### Imagens
- [x] `docker_image` com bloco `build` (context `src/`, dockerfile com caminho absoluto: `abspath("${path.module}/../../api/Dockerfile")` / `.../frontend/Dockerfile`)
- [x] **testar o build pelo Terraform cedo**, assim que a primeira imagem existir: os Dockerfiles ficam fora do contexto
- [x] tag nova quando os inputs mudam: hash dos Dockerfiles + `.dockerignore` + ficheiros relevantes (`sha1(join("", [for f in fileset(...) : filesha1(f)]))`, truncado), sem `node_modules`, `dist` e `build`
- [x] `scripts/load-image.sh <profile> <image>` → `minikube -p <profile> image load <image>` (`set -euo pipefail`, valida args, executável)
- [x] `null_resource` com `triggers = { image_id = docker_image.x.image_id }` + `local-exec`
- [x] `helm_release` da app com `depends_on` nos dois `null_resource` e no release do Envoy Gateway
- [x] `imagePullPolicy: IfNotPresent` (ou `Never`) e tag igual à carregada

### Helm chart próprio (+1 bónus) — abordagem escolhida
- [x] `chart/Chart.yaml` (versão do chart + `appVersion: 8.4.0`), `values.yaml` documentado, `templates/_helpers.tpl` (labels/nomes)
- [x] todos os objetos abaixo como templates do chart
- [x] `helm_release` local (`chart = "${path.module}/../../chart"`), values vindos das variáveis Terraform (`values = [yamlencode(...)]`, `set_sensitive` para segredos), `wait = true`, **`wait_for_jobs = true`**, `timeout` generoso (o default é 300 s)
- [x] tags das imagens passadas como values → mudança de tag faz rollout
- [x] checksum do ConfigMap/Secret em annotation do Pod template → mudança de config faz rollout (não no Job, que é imutável)
- [x] `helm lint chart/` e `helm template chart/` sem erros

### Objetos Kubernetes — 5 pts
- [x] **ConfigMap**: `DATABASE_HOST`, `DATABASE_NAME`, `DATABASE_PORT`, `DATABASE_SSL=false`, `UNLEASH_FRONTEND_API_ORIGINS`, `DATABASE_DISABLE_MIGRATION`, …
- [x] **Secret**: DB user/password, admin username/password, `INIT_FRONTEND_API_TOKENS`, `INIT_BACKEND_API_TOKENS`, `UNLEASH_SECRET` (sem ele, cada réplica gera o seu no primeiro arranque)
- [x] não definir `SECURE_HEADERS`: torna o cookie de sessão `Secure` e o login deixa de funcionar em HTTP
- [x] **StatefulSet** postgres + **headless Service** (`clusterIP: None`) + `volumeClaimTemplates`
  - [x] `storageClassName` como value/variável (default `local-path`)
  - [x] `PGDATA` numa subpasta do mount
  - [x] probes (`pg_isready`), requests/limits
- [x] **Migrations uma só vez**
  - [x] Job **normal**, não hook: com `post-install` e `wait = true`, o Helm espera pela API e a API espera pelas tabelas, até dar timeout
  - [x] nome com a tag da imagem, para não colidir por ser imutável; `backoffLimit` com margem
  - [x] initContainer do Job à espera da DB
  - [x] comando só de migrations (está no CLAUDE.md); **não** usar `node dist/server.js`, que não termina e sai com código 0 mesmo quando falha
  - [x] API com `DATABASE_DISABLE_MIGRATION=true` e um initContainer, com a mesma imagem, que espera até não haver migrations pendentes
- [x] **Deployment api**
  - [x] `startupProbe` (`/health`, margem para arranque), `livenessProbe` `/health`, `readinessProbe` `/ready`
  - [x] requests/limits
  - [x] `securityContext`: `runAsNonRoot: true`, `runAsUser: 1000`, `allowPrivilegeEscalation: false` (+ `capabilities.drop: [ALL]`, `seccompProfile: RuntimeDefault`)
  - [x] envFrom ConfigMap + Secret
- [x] **Deployment frontend**: probes, requests/limits, mesmo `securityContext` (`runAsUser: 101`), `API_UPSTREAM` com o Service da api
- [x] **Services**: api (4242), frontend (8080), db headless (5432)
- [x] **GatewayClass** (`controllerName: gateway.envoyproxy.io/gatewayclass-controller`, nome por ambiente), **Gateway** (listener HTTP 80, sem TLS), **HTTPRoutes**: `/api`, `/auth`, `/logout`, `/health`, `/ready`, `/invite` → api; `/` → frontend
- [x] **NetworkPolicies**
  - [x] default deny ingress (`podSelector: {}`)
  - [x] `envoy-gateway-system` → api:4242 e frontend:8080 (`namespaceSelector` com `kubernetes.io/metadata.name`)
  - [x] api e Job de migrations → db:5432
  - [x] DNS: não é preciso, só há policies de ingress
  - [x] testar que são enforced (Calico): pod de teste sem label não chega à db
- [x] confirmar que login/sessão funciona com 2 réplicas da api (sessões ficam na DB)
- [x] **Commit: deployment** (vários commits ao longo desta fase)

## 5. Dois ambientes

- [x] workspaces `dev` e `prod` em `cluster/` **e** `platform/`
- [x] `dev.tfvars` / `prod.tfvars` em cada diretório (não secretos, commitados)
- [x] `infra/platform/dev.secrets.tfvars.example` / `prod.secrets.tfvars.example` (commitados); reais no `.gitignore`
- [x] prod: api + frontend **≥ 2 réplicas**, requests/limits **mais altos** que dev
- [x] medir o consumo com `kubectl top pods` e `kubectl top nodes` (addon `metrics-server`), parado e em uso, e definir requests/limits a partir daí
- [x] outras diferenças (ex. nodes/cpus/memory do cluster, tamanho do PVC, origins) → explicar em Design decisions
- [x] `dev`: apply cluster → apply platform → verificar → destroy platform → destroy cluster
- [x] `prod`: idem
- [x] destroy limpo: sem namespace `Terminating`, sem perfil minikube órfão (`minikube profile list`)

## 6. Evidência (por ambiente, colar como texto)

- [x] `kubectl get all -n <ns>` (+ `get pvc`, `get gateway,httproute`, `get networkpolicy`)
- [x] `curl -i http://<gateway>/health` → `{"health":"GOOD"}`
- [x] login via `curl` em `/auth/simple/login` (opcional, reforça)
- [x] screenshot: flag criada e ativada no projeto `default` (único caso com imagem)
- [x] `kubectl delete pod -n <ns> <db-pod>` → `kubectl get pods -w` → login de novo → flag continua lá e ativa (+ `curl /api/admin/projects/default/features`)

## 7. Regras Terraform (checklist final, ambos os diretórios)

- [x] nada hard-coded; todas as variáveis com `description` + `type`
- [x] segredos `sensitive = true`, **sem default**, em `.tfvars` não commitados + `.example`
- [x] versões fixas: Terraform, providers, Envoy Gateway chart, imagens base, postgres
- [x] `.terraform.lock.hcl` commitado; nenhum state no git
- [x] `terraform fmt -check -recursive` e `terraform validate` OK

## 8. README — 3 pts (9 secções)

- [x] 1. Application: o que é, diagrama dos componentes com portas e dependências, upstream URL + commit
- [x] 2. Prerequisites: ferramentas + versões (docker, terraform, minikube, kubectl, helm, trivy), com as duas opções: dev container ou ferramentas na máquina
- [x] 3. Build: comandos + versão Trivy + data
- [x] 4. Run locally: `cp .env.example .env`, `docker compose up -d --build`, URL
- [x] 5. Deploy: comandos exatos dev **e** prod, criar `.env` / `.tfvars` a partir dos `.example`, como aceder ao Gateway
- [x] 6. Verify: "It works when" em cada ambiente com evidência (secção 6 acima)
- [x] 7. Clean up: platform antes de cluster, por ambiente
- [x] 8. Design decisions: porquê de cada objeto e setting (probes, limits, NetworkPolicies, StatefulSet, Job de migrations, storageClassName, Secret vs ConfigMap), dev vs prod, cada alteração ao upstream (incluindo `src/.dockerignore`)
  - [x] **justificar os recursos** (pedido do formador): nodes/CPU/memória do cluster e requests/limits de api, frontend, db e Job, em dev e em prod; tabela com valor medido → valor escolhido → porquê
  - [x] referir que `/ready` não deteta a perda da DB na v8.4.0 (`CHECK_DB_ON_READY` é ignorado)
- [x] 9. AI usage: ferramenta, para quê, o que foi alterado no que deu (a partir de `docs/AI_USAGE.md`)

## 9. Entrega

- [x] `git log` com commits por fase; `git log -p` sem segredos/state/kubeconfig
- [x] clone limpo do repo noutra pasta + seguir o README do zero no dev container (Compose, dev e prod) — **sem isto o máximo é 10**
- [x] o mesmo fora do dev container, em `dev` (macOS: Compose, deploy, verificação com `port-forward` e destroy; `minikube tunnel` e `prod` não testados fora do contentor)
- [ ] tag `v1.0` num commit antes do deadline + `git push --tags`
- [ ] submeter URL + nome da tag no Classroom

---

## Mapa de nota

| Critério | Pts | Onde |
|---|---|---|
| Images | 3 | fase 1 |
| Compose | 2 | fase 2 |
| Kubernetes | 5 | fase 4 (objetos) |
| Terraform | 5 | fases 3, 4, 5, 7 |
| Works | 2 | fases 5, 6 |
| Documentation | 3 | fase 8 |
| Bónus Helm | +1 | fase 4 (chart) |
