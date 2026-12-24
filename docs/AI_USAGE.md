# AI usage log

Running log used to write README section 9. One entry per piece of work.

Tool: Claude Code (Claude Opus 5.5; Claude Opus 5.6 from 2026-12-23).

| Date | Stage | What the AI did | What I checked / changed |
|------|-------|-----------------|--------------------------|
| 2026-12-21 | Setup | Drafted `TASKS.md`, `CLAUDE.md`, the README skeleton and `.gitignore` from the project and app briefs | Reviewed against the briefs; added the trainer's answers (resources must be justified, `minikube tunnel` accepted); confirmed Unleash specifics in the v8.4.0 source (migrate-only command, `UNLEASH_SECRET`, `SECURE_HEADERS`, `/ready` not checking the db, `workspace_dir` for remote state, migration Job not as a Helm hook) |
| 2026-12-21 | Setup | Gave the commands to import upstream into `src/` and ran the copy, `git add -f` and the commit | Checked 7516 files tracked, same as upstream, and that the 4 upstream-ignored files are included |
| 2026-12-21 | Setup | Explained what to look for in the upstream `Dockerfile`, `.dockerignore`, `app.ts`, `findPublicFolder.ts`, `formatPath.ts`, `create-config.ts` and `migrator.ts`, and what the migrate-only, pending-migrations and server commands do | Read the files myself; noted that `parseBasePath` already treats an unreplaced `::baseUriPath::` as an empty base path |
| 2026-12-23 | Setup | Compared the module's dev container with Docker-in-Docker, wrote `.devcontainer/`, tested it by creating and destroying a minikube cluster with Terraform inside it, and updated `CLAUDE.md`, `TASKS.md` and README Prerequisites | Asked for a dev container and chose Docker-in-Docker |
| 2026-12-23 | Images | Added the exclusions to `src/.dockerignore`, tested them with fake secrets in a copy of `src/`, and wrote the README explanation | Asked whether a new file could be used instead, and chose to extend the upstream one |
| 2026-12-23 | Images | Reviewed my first draft of `api/Dockerfile`, wrote the corrected version (fixed tags, lockfile and patches, two separate stages, `USER 1000`), and tested it with a temporary Postgres: `/health`, `/ready` and admin login | Wrote the first draft; asked how the multi-stage build works, why the images are separate and why upstream's image is not used; put the corrected version in `api/Dockerfile` |
| 2026-12-23 | Images | Wrote `frontend/Dockerfile` (Vite build, nginx config with the API proxy, `index.html` placeholders) and tested it with the API and a temporary Postgres: `/health`, admin login and flag creation through nginx, and the login page in a headless browser | Asked for the comments to be cut to the necessary ones, and for an explanation of what each part does |
| 2026-12-23 | Images | Scanned both images with Trivy, moved the frontend to a newer nginx image after the first scan (328 to 135 findings), retested it, and wrote README Build and Design decisions (base images) | Asked for the scans and an explanation of them; asked how base images should be chosen and kept the suggested ones |
| 2026-12-24 | Compose | Wrote `compose.yaml` and `.env.example` and tested them: start order, login, a flag still enabled after `down` and `up`, API tokens, allowed origins. Wrote README Run locally | Asked what Compose is for in this project and whether the brief allows it |
