# MERN Todo — DevOps capstone

React, Express, and MongoDB, packaged with Docker. Prometheus and Grafana watch the host, MongoDB, and the API. GitHub Actions and Jenkins publish the frontend and backend images to Docker Hub. Terraform creates the Azure VM. Ansible installs Docker on that VM and starts `docker-compose.prod.yml`.

No domain or HTTPS. After Terraform and Ansible, the app is `http://<public-ip>:3080`.

| URL | What it is |
| --- | --- |
| `http://<public-ip>:3080` | Todo app |
| `http://<public-ip>:8000/health` | API health. Expect `{"status":"ok","database":"connected"}` |
| `http://<public-ip>:9090` | Prometheus. Targets `backend`, `node`, `mongodb`, and `prometheus` should be **UP** |
| `http://<public-ip>:3001` | Grafana. Dashboards: host hardware and MongoDB status |

The Terraform defaults are resource group `mern-todo-tf`, region **Korea Central**, size **Standard_B2ls_v2** (2 vCPUs, 4 GiB). The SSH user is whatever you set in `terraform.tfvars` and the Ansible inventory.

## What runs where

| Piece | Role |
| --- | --- |
| [docker-compose.yml](docker-compose.yml) | Local stack: build the app on this PC, plus MongoDB, Prometheus, and Grafana |
| [docker-compose.prod.yml](docker-compose.prod.yml) | Same stack. Frontend and backend are **pulled** from Docker Hub. Prometheus and Grafana are built on the machine from this repo |
| [prometheus/prometheus.yml](prometheus/prometheus.yml) | Scrapes Prometheus itself, node-exporter, the MongoDB exporter, and `backend:8000/metrics` |
| [grafana/dashboards/](grafana/dashboards/) | Host hardware dashboard and MongoDB status dashboard |
| [.github/workflows/ci.yml](.github/workflows/ci.yml) | On push or pull request to `main`: npm build and `docker compose build` |
| [.github/workflows/cd.yml](.github/workflows/cd.yml) | After CI succeeds on a push to `main`: push the two app images, then SSH to the VPS and run Ansible |
| [jenkins/Jenkinsfile.ci](jenkins/Jenkinsfile.ci) | Jenkins job `mern-todo-ci`: build the two app images |
| [jenkins/Jenkinsfile.cd](jenkins/Jenkinsfile.cd) | Jenkins job `mern-todo-cd`: push the two images, then run the same Ansible deploy |
| [terraform/](terraform/) | Azure resource group, network, NSG, static public IP, Ubuntu 22.04 VM |
| [ansible/](ansible/) | Install Docker and deploy `docker-compose.prod.yml` over SSH |

## Secrets

Do not commit tokens, `terraform.tfvars`, Terraform state, or `ansible/inventory/group_vars/vault.yml`. Those are listed in `.gitignore`.

GitHub repository **Settings → Secrets and variables → Actions**:

| Secret | Value |
| --- | --- |
| `DOCKERHUB_USERNAME` | Docker Hub username |
| `DOCKERHUB_TOKEN` | Docker Hub access token with Read & Write |
| `SSH_HOST` | VPS public IP |
| `SSH_USER` | SSH user on the VPS |
| `SSH_PRIVATE_KEY` | Private key that matches the VM |
| `JWT_SECRET` | Optional. Same value already used on the VM |

Jenkins uses a separate credential with ID `dockerhub` (username + the same token).

## Ports

| URL on your PC | Service |
| --- | --- |
| http://localhost:3080 | Todo app |
| http://localhost:8000/health | API health |
| http://localhost:9090 | Prometheus |
| http://localhost:3001 | Grafana (`admin` / `admin` unless `.env` overrides it) |
| http://localhost:8081 | Jenkins (`admin` / `admin`) |

On the VM the same services use the public IP instead of `localhost`. MongoDB port **27017** is not opened on the VM.

## 1. Run the full stack on this PC

From the repository root:

```powershell
copy .env.example .env
docker compose up -d --build
```

Open http://localhost:3080, register, and add a task. http://localhost:8000/health should report the database connected.

Prometheus: open http://localhost:9090/targets. These jobs must be **UP**:

- `backend` scrapes the API `/metrics`
- `node` scrapes host CPU, memory, and disk through node-exporter
- `mongodb` scrapes database stats through the MongoDB exporter
- `prometheus` scrapes Prometheus itself

Grafana: open http://localhost:3001 and sign in as `admin` / `admin`. The provisioned dashboards are **Host hardware** and **MongoDB status**.

```powershell
docker compose down
```

## 2. GitHub Actions CI and CD

Push to `main`. **Actions → CI** must be green. **CD** then pushes:

- `<dockerhub-username>/todo-backend:latest` (and a short SHA tag)
- `<dockerhub-username>/todo-frontend:latest` (and a short SHA tag)

When both pushes succeed, the **Deploy to VPS** job runs [scripts/deploy-remote.sh](scripts/deploy-remote.sh). That script SSHs to `SSH_HOST` and runs the Ansible playbook, which pulls the new images and restarts the stack. You do not run Ansible by hand after a normal push.

You can also open **Actions → CD → Run workflow** after CI has succeeded at least once on `main`. Confirm both repositories on Docker Hub, then confirm the VM is serving the new build.

## 3. Pull the published images on this PC

This checks the Hub images before they go to the VM. From the repo root:

```powershell
docker login -u <dockerhub-username>
$env:DOCKERHUB_USERNAME = "<dockerhub-username>"
docker compose -f docker-compose.prod.yml pull
docker compose -f docker-compose.prod.yml up -d
```

`docker compose ps` should show the app containers running from Hub images. Check http://localhost:3080 and http://localhost:8000/health. Prometheus and Grafana are still built from the local `prometheus/` and `grafana/` folders.

```powershell
docker compose -f docker-compose.prod.yml down
```

## 4. Jenkins

From the repo root:

```powershell
docker compose -f docker-compose.jenkins.yml up -d --build
```

1. Open http://localhost:8081 and sign in as `admin` / `admin`.
2. **Manage Jenkins → Credentials → System → Global → Add Credentials**.
   - Kind: Username with password. ID: `dockerhub`. Username: Docker Hub username. Password: the access token.
   - Kind: Secret text. ID: `vps-host`. Secret: the VPS public IP.
   - Kind: Secret text. ID: `vps-user`. Secret: the SSH user.
   - Kind: Secret text. ID: `vps-ssh-key`. Secret: the private key, including the `BEGIN` and `END` lines.
3. Rebuild Jenkins so the image contains Ansible and SSH: `docker compose -f docker-compose.jenkins.yml up -d --build`.
4. Run **mern-todo-ci**, then **mern-todo-cd**. The CD console should show `docker push`, then the Ansible playbook, then the health check.

## 5. Terraform: create the VPS

Terraform creates a **new** resource group, `mern-todo-tf`. It does not change a VM that was created earlier in the portal.

Tools:

- Terraform 1.5 or newer (`terraform version`)
- Azure CLI. After `winget install --id Microsoft.AzureCLI -e`, close the terminal and open a new one so `az` is on `PATH`. If `terraform plan` says `az` was not found, run this in that same terminal first:

```powershell
$env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
Get-Command az
```

Sign in with the same account that owns the subscription. A plain `az login` can fail with `AADSTS50076` when Azure requires MFA. Use the browser login:

```powershell
az logout
az config set core.enable_broker_on_windows=false
az login --tenant <tenant-id>
az account show --query "{name:name, id:id}" -o table
```

Complete the authenticator or SMS prompt. `az account show` must print the student subscription.

Create the variable file. Terraform needs only the public half of your SSH key, and `terraform.tfvars` stays uncommitted:

```powershell
cd terraform
copy terraform.tfvars.example terraform.tfvars
ssh-keygen -y -f <path-to-private-key.pem>
```

Paste that single `ssh-rsa` line into `ssh_public_key` in `terraform.tfvars`. Leave region and size commented out. The defaults in `variables.tf` are `koreacentral` and `Standard_B2ls_v2`.

Check the plan before creating anything. Stay in the `terraform` folder:

```powershell
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan
```

`plan` must say **13 to add, 0 to change, 0 to destroy**. The VM is `Standard_B2ls_v2` in `koreacentral`, user `azureuser`, Ubuntu 22.04. Open ports are **22, 3080, 8000, 9090, 3001**. Port **27017** must not appear.

```powershell
terraform apply
terraform output deploy_url
terraform output -raw public_ip
```

Type `yes`. `terraform output -raw public_ip` prints the new address. The app is not running yet. Ansible does that.

## 6. Ansible: install Docker and deploy

Ansible does not run in Windows PowerShell on this PC. Ubuntu is already installed in WSL. From any PowerShell window:

```powershell
wsl -d Ubuntu
```

The prompt must change to a Linux prompt. `sudo` then asks for the Ubuntu user password created the first time Ubuntu opened. It is not the Windows password and not `azureuser`. If you do not remember it, open a second PowerShell and run `wsl -d Ubuntu -u root`, then `passwd YOUR_UBUNTU_USERNAME`.

Inside Ubuntu:

```bash
sudo apt update
sudo apt install -y ansible
mkdir -p ~/.ssh
cp <path-to-private-key.pem> ~/.ssh/mern-todo-azure.pem
chmod 600 ~/.ssh/mern-todo-azure.pem
ssh -i ~/.ssh/mern-todo-azure.pem <ssh-user>@<public-ip>
```

Type `yes` if SSH asks to trust the host. **Pass:** you get a shell on the VM. Type `exit`.

Copy the examples and fill the fields. `hosts.ini` and `all.yml` stay on your machine and are not committed:

```bash
cd ansible
cp inventory/hosts.ini.example inventory/hosts.ini
cp inventory/group_vars/all.yml.example inventory/group_vars/all.yml
```

`hosts.ini` needs `ansible_host`, `ansible_user`, and `ansible_ssh_private_key_file`. `all.yml` needs `app_user`, `app_dir`, `github_repo`, `github_version`, `dockerhub_username`, and `image_tag`.

Deploy from the `ansible` directory inside Ubuntu:

```bash
cd ansible
ansible-playbook -i inventory/hosts.ini playbooks/site.yml --syntax-check
ansible -i inventory/hosts.ini todo -m ping
ansible-playbook -i inventory/hosts.ini playbooks/site.yml
ansible-playbook -i inventory/hosts.ini playbooks/site.yml
```

`ping` must return `pong`. The first playbook installs Docker Engine and the Compose plugin, clones `github_repo` into `app_dir`, writes `.env`, and runs `docker compose -f docker-compose.prod.yml up -d --pull always`. It waits until `http://127.0.0.1:8000/health` returns 200. The second run is the repeat check: Docker install tasks stay `ok`, and the health check passes again.

Push to `main` before this step. Ansible clones GitHub. It does not copy uncommitted files from the laptop. The app images still come from Docker Hub.

Optional secrets: `cp inventory/group_vars/vault.yml.example inventory/group_vars/vault.yml`, edit it, then `ansible-vault encrypt inventory/group_vars/vault.yml` and add `--ask-vault-pass`. Public Hub images do not need a token.

On the VM:

```bash
ssh -i ~/.ssh/mern-todo-azure.pem <ssh-user>@<public-ip>
sudo docker compose -f /opt/mern-todo-app/docker-compose.prod.yml ps
```

`<dockerhub-username>/todo-frontend` and `<dockerhub-username>/todo-backend` must be running, plus MongoDB, Prometheus, and Grafana.

## 7. Prove the live site

| Check | Expected |
| --- | --- |
| `http://<public-ip>:3080` | Todo UI loads |
| Register, then add a task | The task is stored |
| `http://<public-ip>:8000/health` | `{"status":"ok","database":"connected"}` |
| `http://<public-ip>:9090/targets` | `backend`, `node`, `mongodb`, and `prometheus` are **UP** |
| `http://<public-ip>:3001` | Grafana login page loads |

Use `http://<public-ip>:3080` as the deploy link.

## 8. Remove the Terraform VM later

Leave `mern-todo-tf` running while the site needs to stay online. When the course is finished, from the `terraform` folder:

```powershell
cd terraform
terraform destroy
```

Type `yes`. That deletes only `mern-todo-tf`. It does not delete a VM that was created in the portal under a different resource group. Delete that older VM in the portal if it is still billed.
