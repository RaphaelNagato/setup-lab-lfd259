#!/usr/bin/env bash
# Provision the VMs, build the Kubernetes cluster and join the worker.
# Safe to re-run: steps that already succeeded are skipped.
set -euo pipefail

TF_DIR="$(cd "$(dirname "$0")" && pwd)"
SCRIPTS="$TF_DIR/LFD259/SOLUTIONS/s_02"
KEY="${SSH_KEY:-$HOME/.ssh/gcp_lfs259}"
SSH_USER="${SSH_USER:-student}"

for f in "$KEY" "$SCRIPTS/k8scp.sh" "$SCRIPTS/k8sWorker.sh"; do
  [ -f "$f" ] || { echo "Missing file: $f" >&2; exit 1; }
done

step() { printf '\n==> %s\n' "$*"; }

step "Terraform apply"
terraform -chdir="$TF_DIR" init -input=false >/dev/null
terraform -chdir="$TF_DIR" apply

ip_of() {
  terraform -chdir="$TF_DIR" output -json public_ips |
    python3 -c "import json,sys; print(json.load(sys.stdin)['$1'])"
}
CP_IP="$(ip_of cp)"
WORKER_IP="$(ip_of worker)"

# Drop old host keys for these IPs so a manual ssh after a rebuild is not rejected.
for ip in "$CP_IP" "$WORKER_IP"; do
  ssh-keygen -R "$ip" >/dev/null 2>&1 || true
done

# Rebuilt VMs can reuse IPs with new host keys, so use a throwaway known_hosts.
KNOWN_HOSTS="$(mktemp)"
trap 'rm -f "$KNOWN_HOSTS"' EXIT
SSH_OPTS=(-i "$KEY" -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$KNOWN_HOSTS"
  -o ConnectTimeout=10 -o ServerAliveInterval=30 -o LogLevel=ERROR)

run() { local host="$1"; shift; ssh "${SSH_OPTS[@]}" "$SSH_USER@$host" "$@"; }

wait_for_vm() {
  local host="$1" i
  for i in $(seq 1 60); do
    run "$host" true 2>/dev/null && break
    [ "$i" -eq 60 ] && { echo "SSH to $host timed out" >&2; exit 1; }
    sleep 5
  done
  run "$host" 'sudo cloud-init status --wait >/dev/null || true'
  # Wait for the apt lock instead of failing while first-boot updates run.
  run "$host" 'echo "DPkg::Lock::Timeout \"600\";" | sudo tee /etc/apt/apt.conf.d/99lock-timeout >/dev/null'
}

# $1 host, $2 course script, $3 file that exists once the node is set up
setup_node() {
  local host="$1" script="$2" done_file="$3"
  if run "$host" "test -f $done_file"; then
    echo "Already set up, skipping"
    return
  fi
  if run "$host" 'test -f /k8scp_run'; then
    echo "An earlier run of $script failed part way on $host." >&2
    echo "Recreate the VMs: terraform -chdir=$TF_DIR destroy, then run init.sh again." >&2
    exit 1
  fi
  scp "${SSH_OPTS[@]}" "$SCRIPTS/$script" "$SSH_USER@$host:"
  run "$host" "DEBIAN_FRONTEND=noninteractive bash ./$script 2>&1 | tee ${script%.sh}.log"
}

shell_setup() {
  run "$1" 'bash -s' <<'REMOTE'
set -euo pipefail
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y bash-completion vim >/dev/null

if ! grep -q '# lab-setup' ~/.vimrc 2>/dev/null; then
  cat >> ~/.vimrc <<'EOF'
" # lab-setup
set expandtab
set tabstop=2
set shiftwidth=2
EOF
fi

if ! grep -q '# lab-setup' ~/.bashrc; then
  cat >> ~/.bashrc <<'EOF'

# lab-setup
source /usr/share/bash-completion/bash_completion
source <(kubectl completion bash)
alias k=kubectl
complete -o default -F __start_kubectl k
EOF
fi
REMOTE
}

step "Waiting for VMs"
wait_for_vm "$CP_IP"
wait_for_vm "$WORKER_IP"

step "Setting up control plane ($CP_IP)"
setup_node "$CP_IP" k8scp.sh /etc/kubernetes/admin.conf
run "$CP_IP" 'kubectl get nodes >/dev/null' ||
  { echo "Control plane is not working, see k8scp.log on $CP_IP" >&2; exit 1; }

step "Setting up worker ($WORKER_IP)"
setup_node "$WORKER_IP" k8sWorker.sh /etc/kubernetes/kubelet.conf

step "Joining worker to the cluster"
if run "$WORKER_IP" 'test -f /etc/kubernetes/kubelet.conf'; then
  echo "Already joined, skipping"
else
  JOIN_CMD="$(run "$CP_IP" 'sudo kubeadm token create --print-join-command')"
  run "$WORKER_IP" "sudo $JOIN_CMD"
fi

step "Configuring vim, bash completion and the k alias"
shell_setup "$CP_IP"

step "Waiting for nodes to be Ready"
run "$CP_IP" 'kubectl wait --for=condition=Ready nodes --all --timeout=300s && kubectl get nodes -o wide'

step "Done"
echo "ssh -i $KEY $SSH_USER@$CP_IP       # control plane"
echo "ssh -i $KEY $SSH_USER@$WORKER_IP   # worker"
