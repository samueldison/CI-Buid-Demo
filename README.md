# Jenkins Pipeline — Dependencies & Inputs Reference

This document lists every input and external dependency of the pipeline defined in
[`Jenkinsfile.gvy`](Jenkinsfile.gvy), whose stage logic lives in
[`script.groovy`](script.groovy) (loaded in the `init` stage via
`load 'rhino-horn/script.groovy'`).

For each requirement: **where it is defined in the code**, **where it must be
provided**, and **which stage uses it**.

---

## 1. Jenkins Job Parameters

Defined in the `parameters` block of `Jenkinsfile.gvy` (lines 19–32). Provided
by the user when triggering the build, or stored as job-level parameters.

| Parameter | Type | Default | Used In | Purpose |
|---|---|---|---|---|
| `BRANCH_NAME` | choice: `main`, `dev`, `staging` | — | Checkout | Branch to clone (`*/${BRANCH_NAME}`) |
| `PROJECT_VERSION` | choice: `0.1`, `0.2`, `0.3` | — | Build Docker Image | Base of `IMAGE_TAG` (`v${PROJECT_VERSION}.${BUILD_NUMBER}`); passed as `APP_VERSION` build-arg |
| `ENVIRONMENT` | choice: `dev`, `staging` | — | Smoke Test, Push, post | Container name suffix (`rhino-horn-${ENVIRONMENT}`); forwarded to `helm-chart-update` |
| `TRIVY_SEVERITY` | choice: `HIGH`, `CRITICAL` | — | Trivy Scan | `--severity` filter for the scan |
| `HOST_PORT` | string | `8084` | Smoke Test | Host-side port mapped to the container |
| `CONTAINER_PORT` | string | `8084` | Smoke Test | Container-side port the app listens on |
| `FAIL_ON_LEAKS` | boolean | `true` | Security & Lint | Whether Gitleaks findings fail or mark the build unstable |
| `MAIL_TO` | choice: `user1`, `user2` | — | post (success/failure) | Recipient ID(s), mapped to emails in `getEmailForUsers()` |
| `BUILD_NUM_TO_KEEP` | string | `2` | options / buildDiscarder | Build retention (count) |
| `BUILD_DAYS_TO_KEEP` | string | `7` | options / buildDiscarder | Build retention (days) |
| `BUILD_ARTIFACT_NUM_TO_KEEP` | string | `2` | options / buildDiscarder | Artifact retention (count) |
| `BUILD_ARTIFACT_DAYS_TO_KEEP` | string | `2` | options / buildDiscarder | Artifact retention (days) |

> `MAIL_TO` accepts a comma-separated list of IDs; each ID must exist in the
> `emailMap` inside `getEmailForUsers()` in `script.groovy` (lines 309–322),
> **or** that map must be updated with the real recipient addresses.

---

## 2. Environment Variables (hardcoded in `Jenkinsfile.gvy`, lines 46–58)

These are fixed values in the pipeline; edit the `environment` block if they
change.

| Variable | Value | Purpose / Where Used |
|---|---|---|
| `GIT_URL` | `https://github.com/samueldison/CI-Buid-Demo.git` | `checkoutCode()` — GitSCM remote URL |
| `GIT_CREDS` | `gitcreds` | `checkoutCode()` — credentials ID for the Git remote |
| `DOCKERFILE` | `rhino-horn/Dockerfile` | Sanity checks, `docker build -f` |
| `DOCKER_NAMESPACE` | `colanta06` | Prefix of `IMAGE_NAME` (Docker Hub user/org) |
| `PATCH_VERSION` | `${BUILD_NUMBER}` | Auto-derived from the Jenkins build number |
| `IMAGE_TAG` | `v${PROJECT_VERSION}.${BUILD_NUMBER}` | Tag for built/pushed images |
| `IMAGE_NAME` | `colanta06/<job-name>:<tag>` | Image built, scanned, smoke-tested, pushed |
| `CONTAINER_NAME` | `rhino-horn-${ENVIRONMENT}` | `docker run` / `docker rm` / cleanup |
| `TRIVY_CACHE_DIR` | `/tmp/trivy` | Trivy DB cache on the agent |
| `TRIVY_SCAN_STATUS` | `-1` (init) | Exit status of the Trivy scan; gates Smoke Test & Push |
| `S3_BUCKET_NAME` | `trivy-reports-fj6v9d81` | Destination for the Trivy HTML report upload |

---

## 3. Jenkins Credentials (must exist in Jenkins → Manage Credentials)

| Credential ID | Type | Used In | Purpose |
|---|---|---|---|
| `gitcreds` | Username/Password (or SSH) | Checkout (`script.groovy:17`) | Read access to `GIT_URL` |
| `nexus-credentials` | Username/Password | `deployToNexus()` (`script.groovy:119–125`) | Maven deploy to Nexus; injected as `MAVEN_USERNAME`/`MAVEN_PASSWORD` |
| `gitAuth` | Username/Password | `trivyScan()` (`script.groovy:178–184`) | Registry credentials for private base images; injected as `GHCR_USERNAME`/`GHCR_TOKEN` (GitHub Container Registry token) |
| `docker_Id` | Username/Password | `pushDockerImage()` (`script.groovy:281`) | Docker Hub push to `index.docker.io`; namespace must be `colanta06` |
| `maven-settings` | Maven settings file (Config File Provider or similar) | `sonarcloudAnalysis()`, `deployToNexus()` via `withMaven(mavenSettingsConfig:)` | Maven settings containing Nexus repo URLs, Sonar/SonarCloud token, etc. |
| SonarCloud token | Via `maven-settings` / `withSonarQubeEnv('SonarCloud')` | `sonarcloudAnalysis()` | Auth for SonarCloud analysis of the Maven project |

---

## 4. Jenkins Global Tools / Plugins / Configuration

| Requirement | Where Provided | Used In |
|---|---|---|
| Maven `maven-3.9.9` | Jenkins → Global Tool Configuration (must be named exactly `maven-3.9.9`) | `tools { maven }`, `withMaven()` |
| `SonarCloud` server | Jenkins → Configure System → SonarQube servers (server named `SonarCloud`) | `withSonarQubeEnv('SonarCloud')` |
| AWS CLI credentials | Agent IAM role / `~/.aws/credentials` / env on the agent | `aws s3 cp` in `uploadTrivyReportToS3()` — **must have write access to `S3_BUCKET_NAME`** |
| Docker daemon access | Agent must run as a user in the `docker` group | `docker build/run/push/inspect/rmi` |
| Git mirror cache | `/var/lib/jenkins/git-cache/CI-Buid-Demo.git` must exist on the agent (referenced in `CloneOption.reference`, `script.groovy:13`) | Checkout — or remove `reference` if not used |

---

## 5. Agent Software (must be installed on the Jenkins agent)

| Tool | Used By | Notes |
|---|---|---|
| `git` | Checkout | Required by GitSCM |
| `mvn` | Build, Sonar, Deploy | Via the `maven-3.9.9` tool |
| `gitleaks` | `secretsScan()` | Build fails with exit 127 if missing |
| `hadolint` | `hadolintCheck()` | Must be on `PATH` |
| `trivy` | `trivyScan()` | `trivy --version` is run first; needs network to download the vuln DB (retried 3×) |
| `docker` (+ BuildKit for `DOCKER_BUILDKIT=1`) | Build image, Smoke Test, Push, cleanup | |
| `wget` | `trivyScan()` | Downloads `html.tpl` report template |
| `aws` CLI | S3 upload | With credentials for bucket `trivy-reports-fj6v9d81` |
| `chmod`, `sleep`, standard shell utils | Throughout | POSIX shell on the agent |

---

## 6. Files Expected Inside the Checked-Out Repository

The repo cloned from `GIT_URL` must contain a `rhino-horn/` directory with:

| Path | Required By | Notes |
|---|---|---|
| `rhino-horn/` (Maven project root) | `buildMavenProject()`, `sonarcloudAnalysis()`, `deployToNexus()` | Must be a valid Maven project (`mvn clean verify`) |
| `rhino-horn/Dockerfile` | `checkDockerfile()`, `hadolintCheck()`, `buildDockerImage()` | Path set by `DOCKERFILE`; must not contain `FROM scratch` |
| `rhino-horn/Dockerfile.dev` | `hadolintCheck()` | Optional — linted only if present |
| `rhino-horn/dockerfile-check.sh` | `dockerfileUserCheck()` | Must exist and be executable-able (chmod +x is run) |
| `rhino-horn/check.sh` | `smokeTest()` | Health-check script run with `APP_PORT=${HOST_PORT}` |
| `contrib/html.tpl` | `trivyScan()` | Auto-downloaded from aquasecurity/trivy repo if absent (in workspace root, **not** `rhino-horn/`) |

---

## 7. Downstream Job Dependency

| Requirement | Where Provided | Used In |
|---|---|---|
| Jenkins job `helm-chart-update` | Must exist in the same Jenkins instance | `post { success }` triggers it via `build job: 'helm-chart-update'` with parameters `IMAGE_NAME`, `IMAGE_TAG`, `ENVIRONMENT` |

---

## 8. Pipeline Plugins (Jenkins plugin manager)

| Plugin | Used For |
|---|---|
| Pipeline (Workflow) | `pipeline {}` |
| Git / GitSCM | `checkoutCode()` |
| Maven Integration (`withMaven`, `maven-settings`) | Maven build/deploy, Sonar analysis |
| SonarQube Scanner | `withSonarQubeEnv` |
| Docker Pipeline / Docker Workflows (`withDockerRegistry`) | `pushDockerImage()` |
| Credentials Binding | `withCredentials` blocks |
| Email Extension (`emailext`) | Notifications in `post` |
| Build Discarder / Timestamper / Workspace Cleanup (`cleanWs`) | `options`, `post.always` |

---

## Quick Checklist — "Where should each requirement be provided?"

- **User inputs (per build):** the 12 job parameters in section 1.
- **Code edits:** `environment` block values, `emailMap`, hardcoded paths like `/var/lib/jenkins/git-cache/...`.
- **Jenkins credentials store:** `gitcreds`, `nexus-credentials`, `gitAuth`, `docker_Id`, `maven-settings`.
- **Jenkins global config:** Maven tool `maven-3.9.9`, SonarQube server `SonarCloud`, plugin set.
- **Agent:** all binaries in section 5, Docker access, AWS credentials, git cache path.
- **Source repo:** `rhino-horn/` Maven project + Dockerfile(s) + `dockerfile-check.sh` + `check.sh`.
- **Sibling Jenkins job:** `helm-chart-update` accepting `IMAGE_NAME`, `IMAGE_TAG`, `ENVIRONMENT`.
- **Update:** `<sonar.host.url>https://sonarcloud.io</sonar.host.url>`
