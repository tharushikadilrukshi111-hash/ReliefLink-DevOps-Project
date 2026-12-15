# Evidence — ReliefLink CI/CD

Screenshots and logs from the verified run on 15 Dec 2026.

| File | Shows |
|------|-------|
| `01-ci-stage-view.png` | `ReliefLink-CI` #9 stage view, all stages green |
| `02-ci-console.txt` | Full console log of `ReliefLink-CI` #9 |
| `03-dockerhub-repositories.png` | Docker Hub with frontend, backend and database repositories |
| `04-cd-started-by-upstream.png` | `ReliefLink-CD-Azure` #10 "Started by upstream project ReliefLink-CI build number 9" |
| `05-cd-stage-view.png` | `ReliefLink-CD-Azure` #10 stage view, all stages green |
| `06-cd-console.txt` | Full console log of `ReliefLink-CD-Azure` #10 (Terraform + Ansible) |
| `07-azure-resource-group.png` | Azure portal, `relieflink-rg` with VM, network, NSG and public IP |
| `08-live-application.png` | The application running at http://20.247.115.95 |
| `09-cd-artifacts/` | Archived CD artifacts: `release-tag.txt`, `terraform-outputs.txt`, `ansible-deploy-report.txt`, `deployment-summary.txt` |

Never commit: passwords, tokens, `~/relieflink-azure/secrets`, SSH private keys, `*.tfvars`, `*.tfstate`.
