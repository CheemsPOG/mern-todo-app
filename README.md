# MERN Todo — DevOps capstone

React, Express, and MongoDB, packaged with Docker. Monitoring stays in Compose. Continuous delivery publishes the frontend and backend images to Docker Hub. There is no VPS in this phase.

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

## Still later

Terraform, Ansible, and a real VPS are not in this phase. The same Hub images are what a server would pull.
