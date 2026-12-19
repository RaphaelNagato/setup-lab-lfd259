resource "google_compute_network" "vpc" {
  name                    = "lfs259-vpc"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "subnet" {
  name          = "lfs259-subnet"
  network       = google_compute_network.vpc.id
  region        = var.region
  ip_cidr_range = "172.16.0.0/24"
}

# Lab setup: allow all traffic (not for production)
resource "google_compute_firewall" "allow_all" {
  name          = "lfs259-allow-all"
  network       = google_compute_network.vpc.name
  source_ranges = ["0.0.0.0/0"]

  allow {
    protocol = "all"
  }
}

resource "google_compute_instance" "node" {
  for_each = local.nodes

  name           = each.key
  machine_type   = var.machine_type
  zone           = var.zone
  can_ip_forward = true

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2404-lts-amd64"
      size  = each.value
      type  = "pd-balanced"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.subnet.id
    access_config {}
  }

  metadata = {
    ssh-keys       = "${var.ssh_user}:${trimspace(file(pathexpand(var.public_key_path)))}"
    startup-script = templatefile("${path.module}/user_data.sh.tftpl", { hostname = each.key })
  }
}
