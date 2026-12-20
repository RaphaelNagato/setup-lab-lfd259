# Kubernetes lab on GCP

Terraform and a setup script for a disposable two-node Kubernetes cluster on Google Cloud, built for Linux Foundation lab work. Create it at the start of a study session and destroy it at the end.

> **Lab use only.** The firewall rule allows all traffic from the internet, and the nodes run without AppArmor or a host firewall. Destroy the cluster when you are not using it.

## What you get

| | |
|---|---|
| Nodes | `cp` (control plane) and `worker` |
| Machine type | `e2-standard-2` (2 vCPU, 8 GB) |
| Disks | 30 GB on `cp`, 20 GB on `worker` |
| OS | Ubuntu 24.04, swap off |
| Network | VPC `lfs259-vpc`, subnet `172.16.0.0/24` |
| Region and zone | `europe-west2`, `europe-west2-a` |
| Cluster | kubeadm with containerd and Cilium, versions set by the course scripts |

## Prerequisites

- Terraform 1.5 or later
- The [gcloud CLI](https://cloud.google.com/sdk/docs/install)
- `python3`, `ssh` and `scp`
- A GCP project with billing linked
- The course solution files (see below)

### Course scripts

The setup script runs two scripts from the course materials. They are not included in this repository. Download the solutions archive from the course and extract it so that these files exist:

```
terraform/LFD259/SOLUTIONS/s_02/k8scp.sh
terraform/LFD259/SOLUTIONS/s_02/k8sWorker.sh
```

## One-time setup

1. Sign in. Terraform uses Application Default Credentials, which are separate from the `gcloud` login.

   ```sh
   gcloud auth login
   gcloud auth application-default login
   ```

2. Enable the Compute Engine API.

   ```sh
   gcloud services enable compute.googleapis.com --project <project-id>
   ```

3. Create the SSH key.

   ```sh
   ssh-keygen -t ed25519 -f ~/.ssh/gcp_lfs259 -C student -N ""
   ```

4. Create `terraform/lab.auto.tfvars`. Git ignores this file.

   ```hcl
   project = "<project-id>"

   region = "europe-west2"
   zone   = "europe-west2-a"

   machine_type   = "e2-standard-2"
   cp_disk_gb     = 30
   worker_disk_gb = 20

   ssh_user        = "student"
   public_key_path = "~/.ssh/gcp_lfs259.pub"
   ```

## Each study session

### Start

```sh
cd terraform
./init.sh
```

Type `yes` when Terraform asks. The script then:

1. Creates the network and both VMs.
2. Sets up the control plane and the worker using the course scripts.
3. Joins the worker to the cluster.
4. Configures `vim`, bash completion, `kubectl` completion and the `k` alias on the control plane.
5. Waits for both nodes to be `Ready` and prints the SSH commands.

Run `kubectl` commands on `cp`.

If you use a different key or user, set `SSH_KEY` or `SSH_USER`:

```sh
SSH_KEY=~/.ssh/other_key ./init.sh
```

### Copy files to a node

```sh
scp -i ~/.ssh/gcp_lfs259 ./myfile student@<public-ip>:~/
```

Run `terraform output public_ips` in `terraform/` to get the IPs.

### Stop

```sh
cd terraform
terraform destroy
```

## Troubleshooting

| Problem | Fix |
|---|---|
| `No configuration files` | Run Terraform from `terraform/`. |
| `Compute Engine API has not been used` | Enable the API (step 2), then wait a few minutes. |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | A rebuilt VM reused an old IP. Run `ssh-keygen -R <public-ip>`. |
| `init.sh` says an earlier run failed part way | Run `terraform destroy`, then `./init.sh` again. |
| A node does not become `Ready` | Check `k8scp.log` or `k8sWorker.log` in the home directory on that node. |

## Files

| File | Purpose |
|---|---|
| `terraform/init.sh` | Builds the whole lab |
| `terraform/main.tf` | Network, subnet, firewall rule and VMs |
| `terraform/locals.tf` | Node names and disk sizes |
| `terraform/variables.tf` | Input variables |
| `terraform/settings.tf` | Terraform and provider versions |
| `terraform/outputs.tf` | Node IPs and SSH commands |
| `terraform/user_data.sh.tftpl` | VM startup script |

## Provider version

The Google provider is pinned to `8.12.0`, and `terraform/.terraform.lock.hcl` is committed. The pin was chosen in December 2026 after a reported compromise of HashiCorp's release pipeline. Check HashiCorp's security bulletins before you upgrade.
