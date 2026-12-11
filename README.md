# MERN Todo — DevOps capstone

React, Express, and MongoDB, packaged with Docker. Monitoring stays in Compose. GitHub Actions and Jenkins publish the frontend and backend images to Docker Hub. Terraform creates an Azure VM (the VPS). Ansible installs Docker on that VM and starts `docker-compose.prod.yml`. No domain or HTTPS is required; the public URL is `http://<vm-ip>:3080`.

## Secrets (set these yourself)

GitHub repository **Settings → Secrets and variables → Actions**:

| Secret | Value |
| --- | --- |
| `DOCKERHUB_USERNAME` | Docker Hub username |
| `DOCKERHUB_TOKEN` | Docker Hub access token with Read & Write |

Do not commit the token. Jenkins CD uses a separate credential with ID `dockerhub` (username + the same token).

## What runs where

| Piece | Role |
| --- | --- |
| [docker-compose.yml](docker-compose.yml) | Local stack: build images on this PC, plus MongoDB, Prometheus, and Grafana |
| [docker-compose.prod.yml](docker-compose.prod.yml) | Same stack, but frontend and backend are **pulled** from Docker Hub |
| [.github/workflows/ci.yml](.github/workflows/ci.yml) | On push or pull request to `main`: npm build and `docker compose build` |
| [.github/workflows/cd.yml](.github/workflows/cd.yml) | After CI succeeds on a push to `main`, or when you run the workflow by hand: push `username/todo-backend` and `username/todo-frontend` |
| [jenkins/Jenkinsfile.ci](jenkins/Jenkinsfile.ci) | Jenkins job `mern-todo-ci`: build the two app images |
| [jenkins/Jenkinsfile.cd](jenkins/Jenkinsfile.cd) | Jenkins job `mern-todo-cd`: log in and push the same two images |
| [terraform/](terraform/) | Azure resource group, network, NSG, static public IP, Ubuntu 22.04 VM |
| [ansible/](ansible/) | Install Docker and deploy `docker-compose.prod.yml` over SSH |

## Ports

| URL | Service |
| --- | --- |
| http://localhost:3080 | Todo app |
| http://localhost:8000/health | API health |
| http://localhost:9090 | Prometheus |
| http://localhost:3001 | Grafana (`admin` / `admin` unless `.env` overrides it) |
| http://localhost:8081 | Jenkins (`admin` / `admin`) |

## 1. Develop on Docker Desktop

```powershell
copy .env.example .env
docker compose up -d --build
```

Open http://localhost:3080, register, and add a task. http://localhost:8000/health should report the database connected. Prometheus targets and the Grafana **Capstone** dashboards are the monitoring check.

```powershell
docker compose down
```

## 2. GitHub CI and CD

Push to `main`. **Actions → CI** must be green. **CD** then starts automatically and pushes:

- `cheemspoggers/todo-backend:latest` (and a short SHA tag)
- `cheemspoggers/todo-frontend:latest` (and a short SHA tag)

You can also open **Actions → CD → Run workflow** after CI has succeeded at least once on `main`. Confirm the repositories on Docker Hub.

## 3. Deploy the published images (stand-in for a VPS)

```powershell
docker login -u cheemspoggers
$env:DOCKERHUB_USERNAME = "cheemspoggers"
docker compose -f docker-compose.prod.yml pull
docker compose -f docker-compose.prod.yml up -d
```

`docker compose ps` should show the app containers running from Hub images. Check http://localhost:3080 and http://localhost:8000/health.

```powershell
docker compose -f docker-compose.prod.yml down
```

## 4. Jenkins

```powershell
docker compose -f docker-compose.jenkins.yml up -d --build
```

1. Open http://localhost:8081 and sign in as `admin` / `admin`.
2. **Manage Jenkins → Credentials → System → Global → Add Credentials**. Kind: Username with password. ID: `dockerhub`. Username: Docker Hub username. Password: the access token.
3. Restart Jenkins once so it reloads the job definitions: `docker compose -f docker-compose.jenkins.yml restart`.
4. Run **mern-todo-ci**, then **mern-todo-cd**. The CD console should show `docker push` succeeding.

## 5. Terraform (create the VPS) and Ansible (install and deploy)

Terraform only creates a **new** resource group (`mern-todo-tf` by default). It does not change the VM you already made in the portal. Ansible clones `main` from GitHub, so push this repo before you deploy.

CI/CD does not change: Actions and Jenkins still push images. Ansible pulls those images.

### 5.1 Tools

- [Terraform](https://developer.hashicorp.com/terraform/install) 1.5 or newer
- Azure CLI (`az login`) or these environment variables from an app registration that has **Contributor** on the subscription: `ARM_SUBSCRIPTION_ID`, `ARM_TENANT_ID`, `ARM_CLIENT_ID`, `ARM_CLIENT_SECRET`
- Ansible. This PC’s Python 3.10 cannot run current Ansible on Windows (`os.get_blocking` is missing). Install Ubuntu with `wsl --install -d Ubuntu`, then inside Ubuntu run `sudo apt update && sudo apt install -y ansible`. The playbook still targets the Azure VM.

### 5.2 Create the VM

```powershell
cd terraform
copy terraform.tfvars.example terraform.tfvars
ssh-keygen -y -f C:\Users\LENOVO\Downloads\my-free-vps_key.pem
```

Paste that one public-key line into `ssh_public_key` in `terraform.tfvars`.

```powershell
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan
terraform apply
terraform output deploy_url
terraform output -raw public_ip
```

`plan` must show a resource group, VNet, subnet, static public IP, network security group (ports **22**, **3080**, **8000**, **9090**, **3001**), NIC, and one Ubuntu VM in **Korea Central** (`Standard_B2ls_v2`, user `azureuser`). MongoDB port **27017** must not appear.

### 5.3 Deploy onto the VM

Inside Ubuntu (WSL), copy the key and point the inventory at the VM:

```bash
mkdir -p ~/.ssh
cp /mnt/c/Users/LENOVO/Downloads/my-free-vps_key.pem ~/.ssh/mern-todo-azure.pem
chmod 600 ~/.ssh/mern-todo-azure.pem
cd /mnt/c/Users/LENOVO/Downloads/mern-todo-app/mern-todo-app/ansible
```

Edit `inventory/hosts.ini`: set `ansible_host` to `terraform output -raw public_ip` (or `4.230.10.100` to redeploy the current VM). `ansible_ssh_private_key_file` should be `~/.ssh/mern-todo-azure.pem`.

```bash
ansible-playbook playbooks/site.yml --syntax-check
ansible -i inventory/hosts.ini todo -m ping
ansible-playbook playbooks/site.yml
ansible-playbook playbooks/site.yml
```

The second playbook run is the idempotency check. Docker packages should stay `ok`, and the health wait should pass again.

Optional secrets: `cp group_vars/vault.yml.example group_vars/vault.yml`, edit it, then `ansible-vault encrypt group_vars/vault.yml` and add `--ask-vault-pass` to the playbook command.

### 5.4 Prove the deployment

From your PC, using the IP from `terraform output -raw public_ip`:

| Check | Expected |
| --- | --- |
| `http://IP:3080` | Todo UI loads |
| Register, log in, add a task | Task appears |
| `http://IP:8000/health` | `{"status":"ok","database":"connected"}` |
| `http://IP:9090/targets` | Backend, node, and MongoDB targets **UP** |
| `http://IP:3001` | Grafana login (`admin` / `admin` unless vault overrides it) and the Capstone dashboard |

On the VM:

```bash
docker compose -f /opt/mern-todo-app/docker-compose.prod.yml ps
```

`todo-frontend` and `todo-backend` must be Hub images (`cheemspoggers/todo-frontend`, `cheemspoggers/todo-backend`), not locally built app images. Prometheus and Grafana are built on the VM from this repo, which matches Compose.

### 5.5 Use the VM you already have instead of a second one

Skip `terraform apply` if you want to keep `http://4.230.10.100:3080`. Point `ansible_host` at that IP. **Stop the stack you started by hand first**, or ports 3080 and 8000 are already taken:

```bash
cd ~/mern-todo-app
docker compose -f docker-compose.prod.yml down
```

Then run the playbook. It deploys to `/opt/mern-todo-app`. The public URL stays `http://4.230.10.100:3080`.

`terraform plan` / `terraform validate` still count as a review of the infrastructure code. For the marking story “Terraform creates the VPS”, run `terraform apply` once (new IP), deploy with Ansible, then delete the old portal VM so you are not billed twice.

### 5.6 Remove the Terraform VPS

```powershell
cd terraform
terraform destroy
```

That deletes only the `mern-todo-tf` group. It does not delete a VM you created in the portal under a different resource group.

