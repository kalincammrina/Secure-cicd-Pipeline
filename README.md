# Secure CI/CD Pipeline (DevSecOps)

A GitHub Actions pipeline for a Node.js API that **won't deploy anything unless every security check passes**. Code, secrets, dependencies, the container image and the Kubernetes manifests are all scanned automatically, and only a clean build is rolled out to a **k3s** Kubernetes cluster.

## Pipeline

**Live interactive overview: https://kalincammrina.github.io/Secure-cicd-Pipeline/** (pick a change to see which gate blocks it). Source: [`docs/pipeline-overview.html`](docs/pipeline-overview.html), published by `.github/workflows/pages.yml`.


```
 push / pull request
        │
        ├─► unit-tests       npm test + npm audit (vulnerable dependencies)
        ├─► semgrep          SAST: injection, XSS, insecure code patterns
        ├─► gitleaks         secrets in ANY commit in git history
        └─► build-and-scan   docker build → Trivy image CVEs → Trivy K8s/Dockerfile misconfig
                 │
        all four green? AND it's a push to main?
                 │
                 ▼
          push-image          → ghcr.io/<you>/secure-tasks-api:<commit-sha>
                 │
                 ▼
          deploy (self-hosted runner on the k3s machine)
                 kubectl apply → set image → rollout status → smoke test
```

"Shift left" means catching problems at pull-request time, before they reach production.

| Tool | Type | Catches |
|---|---|---|
| **Semgrep** | SAST (static analysis) | Command/SQL injection, `eval`, XSS, insecure crypto |
| **Gitleaks** | Secret scanning | AWS keys, GitHub tokens, private keys in any commit |
| **Trivy** (image) | SCA / container scanning | Known CVEs in OS packages and npm libraries |
| **Trivy** (config) | IaC scanning | Privileged pods, running as root, missing limits |
| **npm audit** | SCA | Vulnerable npm dependencies |

## Security built into the app and cluster
- **App:** `helmet` security headers, input validation, 10 KB body limit, no stack traces leaked, `x-powered-by` hidden.
- **Image:** multi-stage build, production dependencies only, base image pinned by digest, OS packages upgraded, and npm/npx/yarn/corepack **removed** from the final image (the app doesn't need them, and Trivy found HIGH/CRITICAL CVEs in npm's bundled packages). Runs as the non-root `node` user, has a health check.
- **Kubernetes:**
  - The namespace enforces the Pod Security Standard **`restricted`**.
  - Pods run as non-root, read-only root filesystem, all capabilities dropped, `seccomp: RuntimeDefault`, no service-account token.
  - CPU and memory limits are set, and readiness and liveness probes enable zero-downtime rolling updates.
  - A **NetworkPolicy** allows only port 3000 in and DNS out.
- **Pipeline:**
  - Least-privilege `GITHUB_TOKEN` permissions per job.
  - Images are tagged with the commit SHA, never `latest`, so every deploy can be traced to a commit.
  - Results are uploaded as SARIF to GitHub's **Security** tab.
- **Supply chain:**
  - Every GitHub Action is pinned to a full commit SHA, so a moved or hijacked tag can't change what runs.
  - npm dependencies use exact versions; `package-lock.json` is enforced with `npm ci`.
  - **Dependabot** opens update PRs weekly, waits 7 days before suggesting a brand-new release (cooldown), and skips major versions, which need a manual upgrade. Every Dependabot PR goes through the full pipeline.
  - The deploy runs on a self-hosted runner inside your network, so the **Kubernetes API is never exposed to the internet**.

## Folder layout
```
app/                       Express API + tests + Dockerfile
k8s/                       namespace, deployment, service, network policy (numbered = apply order)
.github/workflows/devsecops.yml
.gitleaks.toml
demo/README.md             how to make each gate fail on purpose
```

## Step 1: run the app and tests locally
```bash
cd app
npm install
npm test          # 5 tests
npm start         # http://localhost:3000/healthz
```

## Step 2: put it on GitHub
This folder must be the **root** of its own repository, because GitHub only reads `.github/workflows` at the root.
```bash
git init && git add . && git commit -m "DevSecOps pipeline"
git branch -M main
git remote add origin https://github.com/<you>/secure-cicd-pipeline.git
git push -u origin main
```
The four scan jobs run straight away, and `push-image` publishes the image to **Packages**. `deploy` is skipped until you set up k3s (Steps 3–5) and add a repository variable **`K3S_DEPLOY` = `true`** (Settings → Secrets and variables → Actions → Variables).

## Step 3: create the k3s cluster
**Fastest:** [`infra/`](infra/README.md) creates an EC2 VM with k3s and the runner already installed (one `terraform apply`), which covers Steps 3 to 5. To do it by hand instead:

On any Ubuntu VM (an AWS EC2 `t3.small`, a spare laptop, or a local VM in VirtualBox or Multipass):
```bash
curl -sfL https://get.k3s.io | sh -
sudo k3s kubectl get nodes                       # should say Ready
# let your user run kubectl:
mkdir -p ~/.kube && sudo cp /etc/rancher/k3s/k3s.yaml ~/.kube/config && sudo chown $USER ~/.kube/config
```

## Step 4: install a self-hosted GitHub runner on the same machine
GitHub repo → **Settings → Actions → Runners → New self-hosted runner** → Linux. Run the commands it shows. When `config.sh` asks for labels, add **`k3s`**. Then:
```bash
sudo ./svc.sh install && sudo ./svc.sh start
```

## Step 5: let the cluster pull the image
GHCR packages start private. Choose one:
- **Easiest:** GitHub → your profile → Packages → `secure-tasks-api` → Package settings → change visibility to **Public**.
- **Private:** create a pull secret:
  ```bash
  kubectl -n secure-tasks create secret docker-registry ghcr \
    --docker-server=ghcr.io --docker-username=<you> --docker-password=<PAT with read:packages>
  ```
  Then add `imagePullSecrets: [{ name: ghcr }]` under `spec.template.spec` in `k8s/10-deployment.yaml`.

## Step 6: optional manual approval
Settings → Environments → `production` → **Required reviewers**. Every deploy then waits for your approval.

Now push a change to `main` and watch it flow through. Visit `http://<vm-ip>:30080/healthz`.

## Step 7: show the gates working
Follow `demo/README.md` to make each scanner block a bad change.

## ⚠️ Self-hosted runner safety
Self-hosted runners execute code from your repository. In this workflow only `deploy` runs on it, and only after a push to `main`. Pull requests from forks never reach it. If your repository is public, also go to **Settings → Actions → General** and require approval for workflows from outside collaborators.
