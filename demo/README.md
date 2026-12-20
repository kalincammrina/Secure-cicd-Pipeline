# Demo: show the security gates blocking a bad change

Use these on a **separate branch** and open a pull request. Each one should turn the pipeline red, and the deploy job never runs. Close the PR afterwards without merging.

## 1. Gitleaks: a hard-coded secret
Create `app/src/config.js` with an AWS-style access key. The key is the letters `AKIA` followed by 16 capital letters and digits, for example `AKIA` + `QW3RTY7UIOPLKJ5H`, typed as **one** word (it's split here only so this README doesn't trip the scanner itself):
```js
module.exports = { awsKey: "<AKIA + 16 characters, as one string>" };
```
Commit and push: the gitleaks job fails. Even if you delete the file in a later commit, gitleaks still finds it in **history**. That's why leaked keys must be revoked, not just deleted.

## 2. Semgrep: an injection bug
Add a route to `app/src/app.js`:
```js
const { exec } = require("node:child_process");
app.get("/ping", (req, res) => {
  exec("ping -c 1 " + req.query.host, (err, out) => res.send(out)); // command injection!
});
```

## 3. Trivy: a vulnerable base image or package
In `app/Dockerfile`, change both `FROM node:22-alpine` lines to an old image such as `node:14-alpine`,
or run `npm install lodash@4.17.15` inside `app/`.

## 4. Trivy config: an insecure Kubernetes manifest
In `k8s/10-deployment.yaml`, set `privileged: true` under the container's `securityContext`.

Screenshot each red run and the GitHub **Security → Code scanning** tab. They make great portfolio and LinkedIn material.
