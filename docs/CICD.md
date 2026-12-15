# ReliefLink CI/CD Pipeline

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
