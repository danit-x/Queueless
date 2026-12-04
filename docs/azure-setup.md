# Azure deployment (Terraform + Ansible + Docker Hub images)

```
CI  (Jenkinsfile)        GitHub → test → build images → push to Docker Hub
CD  (Jenkinsfile.cd)     Docker Hub → lab PC (Docker Compose)        http://10.50.80.174:8082
CD  (Jenkinsfile.azure)  Terraform → Azure VM
                         Ansible   → Docker + docker-compose.prod.yml + Docker Hub images
                                                     http://queueless-app.eastasia.cloudapp.azure.com
```

| Tool | Folder | Job |
| --- | --- | --- |
| Terraform | `infra/terraform` | Creates the **infrastructure**: resource group, virtual network, subnet, firewall (NSG), static public IP with a DNS name, Ubuntu 24.04 VM with SSH-key login. |
| Ansible | `infra/ansible` | **Configures** the VM: swap, Docker Engine + Compose plugin, copies `docker-compose.prod.yml` and `schema.sql`, writes `.env`, pulls the Docker Hub images, starts the stack, checks `/api/health`. |

Firewall: port 80 is open to everyone. Port 22 is open only to the lab PC's
public IP, which Jenkins detects on every run. The API and PostgreSQL are
never exposed; they stay on the Docker network inside the VM, as on the lab PC.

**Free tier.** Azure for Students includes free services for 12 months,
including 750 hours/month of a small B-series Linux VM (`Standard_B2ats_v2`,
2 vCPU, 1 GiB RAM), two 64 GiB P6 managed disks and Standard public IPv4 hours.
One VM running the whole month is about 744 hours. Run a **single** VM: a
second one would double the hours and use credit. Check the current list at
Azure portal → *Free services*.

The student subscription only allows `malaysiawest`, `eastasia`, `koreacentral`,
`uaenorth` and `southafricanorth`. `Standard_B2ats_v2` is offered to it in `eastasia`.

---

## Already done (2026-11-30)

| Item | Value |
| --- | --- |
| Resource providers registered | `Microsoft.Compute`, `Microsoft.Network`, `Microsoft.Storage`, `Microsoft.ContainerInstance` |
| Terraform state storage | account `queuelesstfstate23007`, resource group `queueless-tfstate-rg`, container `tfstate`, key `queueless-vm.tfstate` |
| Service principal | `queueless-jenkins`, Contributor on the subscription. Its values are in `queueless-jenkins-sp.json` in the laptop's home folder (never commit it). |
| VM SSH keys | laptop: private `~/.ssh/queueless_azure`, public `infra/terraform/keys/queueless_azure.pub`. Lab PC: private `~/.ssh/queueless_azure_lab` (also stored in the Jenkins credential `queueless-azure-ssh-key`), public `infra/terraform/keys/queueless_azure_lab.pub`. The VM trusts both. |

To repeat any of this on another machine, see "Recreating the one-time setup" below.

---

## Jenkins setup (once, on the lab PC)

### 1. Credentials

Manage Jenkins → Credentials → (global) → Add Credentials.

**Secret text** (values from `queueless-jenkins-sp.json`, keys = IDs):

| ID | Value |
| --- | --- |
| `queueless-azure-client-id` | service principal `appId` |
| `queueless-azure-client-secret` | service principal password |
| `queueless-azure-tenant-id` | tenant ID |
| `queueless-azure-subscription-id` | subscription ID |

**SSH Username with private key:**

| Field | Value |
| --- | --- |
| ID | `queueless-azure-ssh-key` |
| Username | `azureuser` |
| Private Key | *Enter directly* → paste the whole of `~/.ssh/queueless_azure` (the file **without** `.pub`) |

`queueless-postgres-password` and `queueless-jwt-secret` already exist for `Jenkinsfile.cd`.

### 2. Job

New Item → `queueless-cd-azure` → Pipeline →
Definition *Pipeline script from SCM* → Git → this repository (same URL and
credentials as `queueless-ci`), branch `*/main`, Script Path `Jenkinsfile.azure`.

The first build only registers the parameters and may fail. After that use
**Build with Parameters**.

The lab agent pulls `hashicorp/terraform:1.17.2` and `python:3.12-slim` from
Docker Hub, and needs outbound HTTPS to Azure and to `api.ipify.org`, and
outbound SSH (port 22) to the VM.

---

## Using the pipeline

| ACTION | What it does |
| --- | --- |
| `plan` | Shows what Terraform would change. Changes nothing. |
| `apply` | Terraform creates/updates the VM, Ansible deploys `IMAGE_TAG`, then a smoke test checks `/api/health` from outside Azure. |
| `destroy` | Deletes the VM, its disk, IP and network (state storage is kept). |

After every successful `queueless-ci` build it runs automatically with `ACTION=apply`.
Once the VM exists, Terraform reports no changes and only the Ansible deploy does work.

Data lives in a Docker volume on the VM disk, so it survives deploys. It is
lost only on `destroy`.

---

## Running it from a laptop (optional)

Terraform runs on Windows. Ansible does not, so use WSL (Ubuntu) or Docker.

```powershell
cd infra/terraform
Copy-Item backend.hcl.example backend.hcl            # already filled in
Copy-Item terraform.tfvars.example terraform.tfvars  # put your public IP in admin_cidrs
terraform init -backend-config=backend.hcl
terraform plan
terraform apply
terraform output
```

Then, in WSL from the repository root:

```bash
pip install --user "ansible-core~=2.18.0"
cd infra/ansible
export POSTGRES_PASSWORD='...' JWT_SECRET='...32+ chars...' \
       CLIENT_ORIGIN="$(cd ../terraform && terraform output -raw app_url)"
ansible-playbook -i "<public_ip>," -u azureuser --private-key ~/.ssh/queueless_azure site.yml
```

Run the playbook twice: the second run should report `changed=0` (idempotent).

---

## Recreating the one-time setup

On a laptop with Azure CLI, signed in with `az login`:

```powershell
foreach ($n in 'Microsoft.Compute','Microsoft.Network','Microsoft.Storage') { az provider register --namespace $n --wait }

$SA = "queuelesstfstate" + (Get-Random -Minimum 10000 -Maximum 99999)
az group create --name queueless-tfstate-rg --location eastasia
az storage account create --name $SA --resource-group queueless-tfstate-rg --location eastasia --sku Standard_LRS --min-tls-version TLS1_2 --allow-blob-public-access false
az storage container create --name tfstate --account-name $SA --auth-mode key

$SUB = az account show --query id -o tsv
az ad sp create-for-rbac --name queueless-jenkins --role Contributor --scopes "/subscriptions/$SUB"

ssh-keygen -t ed25519 -N '""' -C queueless-azure-vm -f $HOME\.ssh\queueless_azure
```

Then update `TFSTATE_ACCOUNT` in `Jenkinsfile.azure` and `backend.hcl.example`,
and copy the new public key to `infra/terraform/keys/queueless_azure.pub`.
