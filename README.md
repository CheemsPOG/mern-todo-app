# MERN Todo — DevOps capstone

React, Express, and MongoDB, packaged with Docker. Prometheus and Grafana watch the host, MongoDB, and the API. GitHub Actions and Jenkins publish the frontend and backend images to Docker Hub. Terraform creates the Azure VM. Ansible installs Docker on that VM and starts `docker-compose.prod.yml`.

The graded site is already running. Open these first. Do not run `terraform apply` just to review the app. That command creates or changes Azure resources.

| URL | What the examiner should see |
| --- | --- |
| http://20.196.205.165:3080 | Todo app. Register, add a task, tick the checkbox, delete the task, then reload. The tick and the delete stay. |
| http://20.196.205.165:8000/health | `{"status":"ok","database":"connected"}` |
| http://20.196.205.165:9090/targets | Jobs `backend`, `node`, `mongodb`, and `prometheus` are **UP** |
| http://20.196.205.165:3001 | Grafana login. User `admin`, password `admin`. Dashboards **Host hardware** and **MongoDB status** |
| https://gbtodoapp.io.vn | Same todo app over HTTPS. The domain is registered at Mắt Bão. Caddy on the VM holds the certificate. |

The VM is in resource group `mern-todo-tf`, region Korea Central, size `Standard_B2ls_v2`, SSH user `azureuser`. The app container is published on port **3080**. HTTPS is terminated on the VM by Caddy, which forwards to that port. The React and Express code do not change for the domain, because the page calls the API at the relative path `/api`.

## What each folder does

| Path | What it is for |
| --- | --- |
| [backend/](backend/) | Express API. `server.js` exposes `/health`, `/metrics`, and `/api`. Tasks support create, list, **PUT** ` /api/task/:id` (checkbox), and **DELETE** ` /api/task/:id`. `Dockerfile` builds the API image. |
| [frontend/](frontend/) | React UI. `src/Axios/axios.js` calls `/api`. `nginx.conf` proxies `/api` to the backend container. The checkbox and delete icon on each task call PUT and DELETE. `Dockerfile` builds the nginx image. |
| [prometheus/](prometheus/) | Prometheus image plus `prometheus.yml`. Scrapes the API, node-exporter, and the MongoDB exporter. |
| [grafana/](grafana/) | Grafana image, datasource, and two dashboards: host hardware and MongoDB status. |
| [jenkins/](jenkins/) | Jenkins controller image, `Jenkinsfile.ci` (build), and `Jenkinsfile.cd` (push images, then Ansible). Started only from the Jenkins UI. |
| [.github/workflows/](.github/workflows/) | `ci.yml` builds on every push. `cd.yml` pushes images and then deploys the VM. This is the automatic path. |
| [terraform/](terraform/) | Azure resource group, network, firewall, static public IP, and the Ubuntu VM. Run by hand. It is not part of each app push. |
| [ansible/](ansible/) | Playbook that installs Docker and starts `docker-compose.prod.yml`. GitHub Actions and Jenkins call it through [scripts/deploy-remote.sh](scripts/deploy-remote.sh). |
| [scripts/](scripts/) | The remote deploy script. It needs `SSH_HOST`, `SSH_USER`, and `SSH_PRIVATE_KEY`. It does not store those values. |
| Root compose files | `docker-compose.yml` builds locally. `docker-compose.prod.yml` pulls the app images from Docker Hub. `docker-compose.jenkins.yml` runs Jenkins on port 8081. |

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

`plan` must add the resource group, network, public IP, and one Ubuntu VM, and it must destroy nothing. The VM is `Standard_B2ls_v2` in `koreacentral`, user `azureuser`, Ubuntu 22.04. Open ports are **22, 80, 443, 3080, 8000, 9090, 3001**. Port **27017** must not appear. On the VM that already exists, `plan` should add only the **80** and **443** rules.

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

Use the table at the top of this file. The deploy link is **http://20.196.205.165:3080**.

On a task row, the existing checkbox sends `PUT /api/task/:id`. The existing delete icon sends `DELETE /api/task/:id`. Reload the page after each action. The result must still be there.

## 8. Remove the Terraform VM later

Leave `mern-todo-tf` running while the site needs to stay online. When the course is finished, from the `terraform` folder:

```powershell
cd terraform
terraform destroy
```

Type `yes`. That deletes only `mern-todo-tf`. It does not delete a VM that was created in the portal under a different resource group. Delete that older VM in the portal if it is still billed.

## 9. Domain and HTTPS

The public name is **gbtodoapp.io.vn**, registered at [Mắt Bão](https://id.matbao.net) until 12/12/2027. It points at the same VM as http://20.196.205.165:3080. No React or Express edit is required, because the page calls `/api` on the same host. Ansible and the GitHub deploy do not manage DNS or Caddy. A later push still updates the containers on port 3080, and Caddy keeps forwarding to them.

### 9.1 Ports 80 and 443

Caddy uses port 80 for the certificate and port 443 for HTTPS. The VM security group `mern-todo-nsg` in resource group `mern-todo-tf` allows inbound TCP **80** (priority 105, name `http`) and **443** (priority 106, name `https`) from `0.0.0.0/0`. Port **3080** stays open so the IP link still works. The same two ports are listed in `terraform/variables.tf`. On this existing VM they were added in the Azure portal. A later `terraform apply` should show those rules already present and **0 to destroy**.

### 9.2 DNS records

In Mắt Bão: **Tên miền → Quản lý tên miền → gbtodoapp.io.vn → Bản ghi DNS**. Nameservers stay `ns1.matbao.vn` and `ns2.matbao.vn`. The live records are:

| Host | Type | Value | TTL |
| --- | --- | --- | --- |
| `@` | A | `20.196.205.165` | 3600 |
| `www` | A | `20.196.205.165` | 3600 |
| `@` | NS | `ns1.matbao.vn`, `ns2.matbao.vn` | 3600 |

The host for the first row is the symbol `@`, which means `gbtodoapp.io.vn` itself. The letter `a` would only create `a.gbtodoapp.io.vn`.

Check from the PC:

```powershell
nslookup gbtodoapp.io.vn 1.1.1.1
```

**Pass:** the answer is `20.196.205.165`. A lookup that omits `1.1.1.1` uses `8.8.8.8`. Google can keep an older empty answer for about an hour after the `@` record is saved. The nameservers at Mắt Bão already have the address when `nslookup gbtodoapp.io.vn ns1.matbao.vn` prints `20.196.205.165`.

### 9.3 Caddy on the VM

Caddy is installed on the VM and enabled at boot. The site file is `/etc/caddy/Caddyfile`:

```text
gbtodoapp.io.vn {
	reverse_proxy 127.0.0.1:3080
}
```

Caddy obtained the certificate from Let's Encrypt. **Pass:** `systemctl status caddy` shows `active (running)`, and https://gbtodoapp.io.vn loads the same todo page as port 3080.

To install it again on a new VM, SSH in with the same key used for Ansible, then:

```bash
ssh -i ~/.ssh/mern-todo-azure.pem azureuser@20.196.205.165
sudo apt-get update
sudo apt-get install -y debian-keyring debian-archive-keyring apt-transport-https curl
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | sudo gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | sudo tee /etc/apt/sources.list.d/caddy-stable.list
sudo apt-get update
sudo apt-get install -y caddy
sudo tee /etc/caddy/Caddyfile >/dev/null <<'EOF'
gbtodoapp.io.vn {
	reverse_proxy 127.0.0.1:3080
}
EOF
sudo systemctl reload caddy
sudo systemctl status caddy --no-pager
```

From Windows PowerShell the key file is `C:\Users\LENOVO\Downloads\myfreevps_key.pem`. Run the `apt-get` and `tee` commands only after the prompt is `azureuser@mern-todo-vm`.

If Caddy fails, read `sudo journalctl -u caddy -n 50 --no-pager`. The usual causes are the `@` record not answering `20.196.205.165` yet, or ports 80 and 443 still closed.

### 9.4 What stays the same

| Piece | With this domain |
| --- | --- |
| http://20.196.205.165:3080 | Still the direct app link |
| GitHub Actions and Jenkins | Still push images and run Ansible. They do not configure DNS. |
| Prometheus on 9090 and Grafana on 3001 | Still HTTP on the IP. They are not on the domain. |
| MongoDB | Still private. Port 27017 stays closed. |
