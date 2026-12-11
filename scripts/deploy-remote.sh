#!/usr/bin/env bash
# Called by GitHub Actions and Jenkins after the images are on Docker Hub.
# Reads connection details from the environment. Does not write the gitignored inventory.
set -euo pipefail

: "${SSH_HOST:?Set SSH_HOST}"
: "${SSH_USER:?Set SSH_USER}"
: "${SSH_PRIVATE_KEY:?Set SSH_PRIVATE_KEY}"
: "${DOCKERHUB_USERNAME:?Set DOCKERHUB_USERNAME}"
: "${GITHUB_REPO:?Set GITHUB_REPO}"

case "${GITHUB_REPO}" in
  git@github.com:*)
    GITHUB_REPO="https://github.com/${GITHUB_REPO#git@github.com:}"
    ;;
esac

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
cleanup() { rm -rf "${WORK}"; }
trap cleanup EXIT

install -d -m 700 "${WORK}"
printf '%s\n' "${SSH_PRIVATE_KEY}" | tr -d '\r' > "${WORK}/deploy_key"
chmod 600 "${WORK}/deploy_key"

cat > "${WORK}/hosts.ini" <<EOF
[todo]
todo-vps ansible_host=${SSH_HOST} ansible_user=${SSH_USER} ansible_ssh_private_key_file=${WORK}/deploy_key
EOF

mkdir -p "${WORK}/group_vars"
cat > "${WORK}/group_vars/all.yml" <<EOF
---
app_user: "${SSH_USER}"
app_dir: /opt/mern-todo-app
github_repo: "${GITHUB_REPO}"
github_version: "${GITHUB_VERSION:-main}"
dockerhub_username: "${DOCKERHUB_USERNAME}"
image_tag: "${IMAGE_TAG:-latest}"
dockerhub_token: "${DOCKERHUB_TOKEN:-}"
jwt_secret: "${JWT_SECRET:-dev-only-change-me}"
gmail_username: "${GMAIL_USERNAME:-}"
gmail_password: "${GMAIL_PASSWORD:-}"
grafana_admin_user: "${GRAFANA_ADMIN_USER:-admin}"
grafana_admin_password: "${GRAFANA_ADMIN_PASSWORD:-admin}"
EOF

export ANSIBLE_HOST_KEY_CHECKING=False
export ANSIBLE_ROLES_PATH="${ROOT}/ansible/roles"
cd "${ROOT}/ansible"
ansible-playbook -i "${WORK}/hosts.ini" playbooks/site.yml
