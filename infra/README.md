# Deploy target: k3s on one EC2 VM

Creates one `t3.small` Ubuntu 24.04 VM in Mumbai (`ap-south-1`) that installs, on first boot:
- **k3s** (single-node Kubernetes), pinned version, secrets encrypted at rest, Traefik off.
- A **GitHub self-hosted runner** with the label `k3s`, as an unprivileged `runner` user. The download is checked against a pinned SHA-256.

The pipeline's `deploy` job runs on that runner, so the Kubernetes API is **never exposed to the internet**.

Security choices:
- **No SSH:** port 22 is closed, and there's no key pair. Open a shell with AWS Systems Manager: `terraform output -raw connect`.
- Only port **30080** (the app) is open inbound. Outbound is limited to HTTP/HTTPS and DNS.
- **IMDSv2 required**, with hop limit 1, so pods can't steal the VM's AWS credentials.
- The disk is encrypted.

**Cost:** about USD 0.03/hour, around USD 22/month if never stopped. Stop it when you're not using it: `terraform output -raw stop`.

## Deploy
```bash
cd infra
terraform init
read -rs TF_VAR_runner_token && export TF_VAR_runner_token   # paste the GitHub token, press Enter
terraform apply
```
The token comes from **Settings → Actions → Runners → New self-hosted runner**, in the `--token` part of the `config.sh` command. It works once and expires after 1 hour.

After about 5 minutes the runner shows as **Idle** on that page. Then:
1. Set the repository variable `K3S_DEPLOY = true` (**Settings → Secrets and variables → Actions → Variables**).
2. Re-run the latest pipeline.
3. Open `terraform output -raw app_url`.

## Remove everything
```bash
terraform destroy
```
Then remove the offline runner under **Settings → Actions → Runners**.
