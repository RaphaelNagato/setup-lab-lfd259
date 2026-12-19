output "public_ips" {
  value = { for k, i in google_compute_instance.node : k => i.network_interface[0].access_config[0].nat_ip }
}

output "private_ips" {
  value = { for k, i in google_compute_instance.node : k => i.network_interface[0].network_ip }
}

output "ssh" {
  value = { for k, i in google_compute_instance.node : k => "ssh ${var.ssh_user}@${i.network_interface[0].access_config[0].nat_ip}" }
}
