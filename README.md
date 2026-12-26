# HollyBike Monorepo

HollyBike is a multi-package repository orchestrated with [Moonrepo](https://moonrepo.dev/).

## Packages

- `packages/frontend`: Preact + TypeScript + Vite (Bun)
- `packages/backend`: Kotlin + Ktor + Gradle + GraalVM native build
- `packages/app`: Flutter Android app
- `packages/infrastructure`: Terraform (`k8s`, `aws`, `init_backend`)

## Monorepo Tooling

- Task orchestrator: `moon` (`@moonrepo/cli` pinned to `2.6.10`)
- JavaScript runtime: Bun `1.5.0`
- Node runtime: Node `26.15.1`
- Git hooks: Husky + lint-staged + commitlint

Moon configuration lives in `.moon/` and each package defines tasks in `packages/*/moon.yml`.

## Prerequisites

Install these tools locally:

- Bun `1.5.0`
- Node `26` (LTS)
- Java 21 (backend)
- Flutter `3.50.4` stable (Dart 3.14.4, Android SDK 37, NDK 30.0.16248370)
- Terraform `1.17.3` (infrastructure)
- Docker + Buildx (image/package tasks)

## Getting Started

Install root dependencies:

```bash
bun install
```

List all Moon projects:

```bash
bunx @moonrepo/cli projects
```

List all Moon tasks:

```bash
bunx @moonrepo/cli tasks
```

## Run locally

Start PostgreSQL from the repository root with `docker compose up -d database`.
Copy `packages/backend/app.exemple.json` to `packages/backend/app.json` and give
`security.secret` a unique value for local development. The API applies Liquibase
migrations on startup. Point `db.url` at a separate local database if the Compose
database already contains data you want to keep. This example stores files on disk.

In IntelliJ, link `packages/backend` as a Gradle project, set its Gradle JVM to
JDK 21, and select **Run backend**. From a terminal with Java 21, run
`./gradlew run -Pis_on_premise=true -PlocalPort=18080` from `packages/backend`
(`.\gradlew.bat` on Windows). The API is ready when
`http://127.0.0.1:18080/api/conf-done` returns `{"conf_done":true}`.

In `packages/frontend`, run `bun install --frozen-lockfile`. Copy
`environnement/.env.example` to `environnement/.env.development.local`, then run
`bun run dev` or select **frontend** in IntelliJ. Open `http://localhost:5173`.

For Android, point IntelliJ's Flutter settings at the same SDK as the terminal
and run `flutter pub get` in `packages/app`. With `android/app/google-services.json`
in place, start an emulator and select **app** in IntelliJ or run
`flutter run --dart-define-from-file=lib/config.json` from `packages/app`. On the
Android emulator, enter `http://10.0.2.2:18080` as the server URL.

## Common Commands

### Frontend

```bash
bunx @moonrepo/cli run frontend:lint
bunx @moonrepo/cli run frontend:build
```

### Backend

```bash
bunx @moonrepo/cli run backend:test
bunx @moonrepo/cli run backend:package
```

### Mobile App

```bash
bunx @moonrepo/cli run app:test
bunx @moonrepo/cli run app:lint
```

### Infrastructure

```bash
bunx @moonrepo/cli run infrastructure:lint
bunx @moonrepo/cli run infrastructure:validate
bunx @moonrepo/cli run infrastructure:plan
```

## Packaging and Deploy Tasks

These tasks require environment variables/secrets (usually from CI):

### Frontend image publish

```bash
REGISTRY=ghcr.io IMAGE_NAME=<owner/repo-frontend> VERSION=v1.2.3 \
  bunx @moonrepo/cli run frontend:package
```

### Backend native + image publish

```bash
IMAGE_NAME=hollybike_server bunx @moonrepo/cli run backend:package

REGISTRY=ghcr.io IMAGE_NAME=<owner/repo-backend> VERSION=v1.2.3 EXECUTABLE=hollybike_server \
  bunx @moonrepo/cli run backend:publish
```

### App artifacts

```bash
VERSION=v1.2.3 \
  bunx @moonrepo/cli run app:package-aab

VERSION=v1.2.3 \
  bunx @moonrepo/cli run app:package-apk
```

### Infrastructure apply

```bash
bunx @moonrepo/cli run infrastructure:deploy
```

## Git Hooks

- Pre-commit runs `lint-staged`.
- Commit messages are validated by commitlint (`@commitlint/config-conventional`).

Manual run:

```bash
bun run lint-staged
```

## CI/CD

GitHub Actions workflows remain split by domain and call Moon tasks internally:

- `.github/workflows/build-frontend.yml`
- `.github/workflows/build-backend.yml`
- `.github/workflows/build-backend-on-premises.yml`
- `.github/workflows/app-build.yml` and `.github/workflows/app-deploy.yml`
- `.github/workflows/infrastructure.yml`
- `.github/workflows/release.yml`

PR workflows use Moon affected/CI mode where configured (`moon ci ...`), while release/deploy paths use explicit `moon run ...` task targets.

Use **Release Pipeline** on `main` for every publication, including changes confined to Android. The API, web app, GitHub release and Google Play internal track share a version. Play uploads require a published GitHub release tagged at the tested commit. If the Play upload fails, retry the failed jobs in that release run.

An authorized release request can also start the same pipeline from GitHub. On `main`, change only `.github/release-request` in a single commit. Its contents must be the requested version and the commit subject must be `chore(release): request <version>`. This starts a full deployment. Use `check` in both places to test dispatch without deploying. The request job verifies the commit, and a separate job uses a temporary GitHub Actions token to dispatch the workflow. No personal token is required.

## Dependabot

Dependabot is configured in `.github/dependabot.yml` for:

- Gradle (`/packages/backend`)
- Bun (`/` and `/packages/frontend`)
- Pub (`/packages/app`)
- Terraform (`/packages/infrastructure/k8s`, `/aws`, `/init_backend`)

## Notes

- Liquibase changelog file is `packages/backend/src/main/resources/liquibase-changelog.sql`.
- Flutter generated files are committed in this repo (`*.g.dart`, `*.freezed.dart`, `*.gr.dart`).
- Terraform apply is expected to run in CI unless explicitly needed locally.
