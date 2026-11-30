# Azure deployment (Docker Hub → Terraform → Azure Container Instances)

```
CI  (Jenkinsfile)        GitHub → test → build images → push to Docker Hub
CD  (Jenkinsfile.cd)     Docker Hub → lab PC (Docker Compose)          http://10.50.80.174:8082
CD  (Jenkinsfile.azure)  Docker Hub → Terraform → Azure Container Instances
                                                 http://queueless-app.eastasia.azurecontainer.io
```

`infra/terraform` creates one resource group and one ACI **container group**
running the same three containers as `docker-compose.prod.yml`:

| Container | Image | Port | Public |
| --- | --- | --- | --- |
| frontend | `danit778/queueless-frontend:<tag>` (nginx) | 80 | yes |
| backend | `danit778/queueless-backend:<tag>` (Node API) | 5000 | no |
| db | `postgres:16-alpine` | 5432 | no |

Containers in one group share a network, so nginx reaches the API on
`127.0.0.1:5000` and the API reaches Postgres on `127.0.0.1:5432`.

**Limits (demo only):**
- The database has no persistent disk. Data is lost when the group is recreated,
  which happens on every deploy of a new image tag.
- A running group uses Azure for Students credit every hour (about 1.25 vCPU and 2 GB).
  **Run the pipeline with `ACTION=destroy` after each demo.**
- The student subscription only allows `malaysiawest`, `eastasia`, `koreacentral`,
  `uaenorth` and `southafricanorth`.

---

## One-time setup (on your laptop, not the lab PC)

Needs Azure CLI, signed in with `az login` to the **Azure for Students** subscription.

### 1. Register the resource providers

```powershell
az provider register --namespace Microsoft.ContainerInstance
az provider register --namespace Microsoft.Storage
az provider show --namespace Microsoft.ContainerInstance --query registrationState -o tsv
```

Wait until it prints `Registered` (a few minutes).

### 2. Create the Terraform state storage

Terraform state must survive between Jenkins builds, so it lives in Azure Storage.
The storage account name must be globally unique, 3–24 lowercase letters and digits.

```powershell
$SA = "queuelesstfstate" + (Get-Random -Maximum 99999)
az group create --name queueless-tfstate-rg --location eastasia
az storage account create --name $SA --resource-group queueless-tfstate-rg --location eastasia --sku Standard_LRS --min-tls-version TLS1_2 --allow-blob-public-access false
az storage container create --name tfstate --account-name $SA --auth-mode login
echo $SA
```

Write down the printed name: it is the `TFSTATE_ACCOUNT` parameter in Jenkins.

If `az storage container create` says you lack permission, add `--auth-mode key` instead.

### 3. Create a service principal for Jenkins

Jenkins cannot use `az login`, so it signs in as a service principal.

```powershell
$SUB = az account show --query id -o tsv
az ad sp create-for-rbac --name queueless-jenkins --role Contributor --scopes "/subscriptions/$SUB"
```

It prints `appId`, `password` and `tenant`. The password is shown only once.
Do not commit it or paste it into chat.

If this fails with *Insufficient privileges*, the university tenant does not let
students create app registrations. Ask the lecturer for a service principal, or
run Terraform from your laptop instead (see "Run from a laptop").

### 4. Add the Jenkins credentials

Jenkins → Manage Jenkins → Credentials → (global) → Add Credentials → **Secret text**:

| ID | Value |
| --- | --- |
| `queueless-azure-client-id` | `appId` |
| `queueless-azure-client-secret` | `password` |
| `queueless-azure-tenant-id` | `tenant` |
| `queueless-azure-subscription-id` | output of `az account show --query id -o tsv` |

`queueless-postgres-password` and `queueless-jwt-secret` already exist for `Jenkinsfile.cd`.

### 5. Create the Jenkins job

New Item → `queueless-cd-azure` → Pipeline →
Definition *Pipeline script from SCM* → Git → this repository, branch `*/main`,
Script Path `Jenkinsfile.azure`.

The first build only registers the parameters and may fail. Then use
**Build with Parameters** and set `TFSTATE_ACCOUNT` to the name from step 2.

The lab agent pulls `hashicorp/terraform:1.17.2` from Docker Hub and needs
outbound HTTPS to Azure.

---

## Using the pipeline

| ACTION | What it does |
| --- | --- |
| `plan` | Shows what Terraform would change. Changes nothing. |
| `apply` | Deploys `IMAGE_TAG` and waits until `/api/health` returns `"status":"ok"`. |
| `destroy` | Deletes the container group and resource group (state storage is kept). |

After every successful `queueless-ci` build it runs automatically with `ACTION=apply`
and the default parameters.

## Run from a laptop

```powershell
cd infra/terraform
Copy-Item backend.hcl.example backend.hcl            # fill in storage_account_name
Copy-Item terraform.tfvars.example terraform.tfvars  # fill in the secrets
terraform init -backend-config=backend.hcl
terraform plan
terraform apply
terraform destroy
```

`backend.hcl` and `terraform.tfvars` are git-ignored. On a laptop the azurerm
provider uses your `az login` session.
