# ReliefLink — CI/CD Pipeline

End-to-end pipeline for the ReliefLink disaster-relief platform
(React frontend, Node/Express backend, MySQL database).

**GitHub → Jenkins CI → Docker Hub → Jenkins CD → Terraform → Azure VM → Ansible**

![ReliefLink CI/CD pipeline](cicd-swimlane.png)

PDF version: [CICD-diagram.pdf](CICD-diagram.pdf)

## Pipeline steps

| # | Step | Tool | Where it is defined |
|---|------|------|---------------------|
| 1 | Developer pushes code | Git / GitHub | — |
| 2 | Pull request, review and merge to `main` | GitHub | — |
| 3 | Build trigger (webhook / poll) | Jenkins | `ReliefLink-CI` job |
| 4 | Build Docker images: frontend, backend, database | Docker | `Dockerfile`, `backend/Dockerfile`, `database/Dockerfile` |
| 5 | Integration, smoke, WebSocket, persistence and DB-init tests | Docker Compose, Python | `scripts/ci-verify.sh`, `scripts/smoke-test.py`, `Jenkinsfile` |
| 6 | Push tested images, tagged `git-<commit>-<id>` | Docker Hub | `Jenkinsfile` → *Publish Approved Release* |
| 7 | Trigger CD with the release tag | Jenkins | `Jenkinsfile` → `post { success }` |
| 8 | Provision VNet, NSG (22, 80), public IP, NIC and Ubuntu VM | Terraform | `infrastructure/azure-vm/*.tf` |
| 9 | Configure the VM and deploy over SSH | Ansible | `ansible/deploy.yml` |
| 10 | Pull the release images on the VM | Docker Compose | `deploy/azure/docker-compose.azure.yml` |
| 11 | Verify frontend and `/api/health` on the public IP | Jenkins | `Jenkinsfile.cd-azure` → *Verify Public Deployment* |
| 12 | Users open the application on port 80 | Browser | — |

## Jenkins jobs

| Job | Script path | Stages |
|-----|-------------|--------|
| `ReliefLink-CI` | `Jenkinsfile` | Source Checkout → Environment Verification → Validate Test Scripts → Build Test and Prepare Release → Build and Test Database Image → Publish Approved Release (`PUBLISH_RELEASE`) → triggers CD |
| `ReliefLink-CD-Azure` | `Jenkinsfile.cd-azure` | CD Tool Verification → Resolve Release Image → Prepare SSH Key → Terraform Provision Azure → Ansible Deploy to Azure VM → Verify Public Deployment |

`ACTION=destroy` on `ReliefLink-CD-Azure` removes the Azure resources.

## Docker Hub images

- `tharushika2003/relieflink-devops-frontend`
- `tharushika2003/relieflink-devops-backend`
- `tharushika2003/relieflink-devops-database`

## Verified run (15 Dec 2026)

| Item | Result |
|------|--------|
| CI build | `ReliefLink-CI` #9 — SUCCESS (13 smoke tests ×2, WebSocket, persistence, DB image test) |
| Release tag | `git-934e537a44e6124fc79ee4728a18b934469776a8-223b6313f2` |
| CD build | `ReliefLink-CD-Azure` #10 — SUCCESS, started automatically by `ReliefLink-CI` #9 |
| Azure | Resource group `relieflink-rg` (East Asia), VM `relieflink-devops-vm` (`Standard_B2als_v2`, Ubuntu 24.04) |
| Ansible | `ok=14 changed=7 failed=0` |
| Health check | `{"ok":true,"database":"connected"}` |
| Application URL | http://20.247.115.95 |

Screenshots and Jenkins logs: [evidence/](evidence/)

## Running the demo

1. Make sure the Jenkins agent `rootless-user-agent` is online and `az login` / `docker login` are done as the agent user.
2. If the VM was stopped to save credits: `az vm start -g relieflink-rg -n relieflink-devops-vm`
3. Run `ReliefLink-CI` with **PUBLISH_RELEASE** ticked. `ReliefLink-CD-Azure` starts automatically.
4. Open the URL printed at the end of the CD console.

## Simplified view (Mermaid)

```mermaid
flowchart LR
  Dev[Developer] -->|git push| GH[GitHub repo]
  GH -->|webhook / poll| C1

  subgraph CI["CI - Jenkins (Jenkinsfile)"]
    C1[Checkout] --> C2[Verify] --> C3[Build images: frontend, backend, database] --> C4[Test with MySQL] --> C5[Push images]
  end

  C5 -->|docker push| DH[(Docker Hub)]
  C5 -.->|triggers CD| D1

  subgraph CD["CD - Jenkins (Jenkinsfile.cd-azure)"]
    D1[Resolve release] --> D2[Terraform apply] --> D3[Ansible deploy] --> D4[Verify health]
  end

  subgraph AZ["Azure - relieflink-rg"]
    NET[VNet + NSG + Public IP] --- VM[Ubuntu VM: frontend + backend + database]
  end

  D2 -->|provisions| NET
  D3 -->|SSH deploy| VM
  DH -->|docker pull| VM
  U[Users] -->|http :80| VM
```
