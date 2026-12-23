terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.0"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
}

resource "google_compute_network" "open_notes" {
  name                    = "open-notes-vpc"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "open_notes" {
  name          = "open-notes-subnet"
  ip_cidr_range = "10.20.0.0/24"
  network       = google_compute_network.open_notes.id
  region        = var.region
}
resource "google_compute_firewall" "web" {
  name          = "open-notes-allow-web"
  network       = google_compute_network.open_notes.id
  direction     = "INGRESS"
  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["open-notes-server"]

  allow {
    protocol = "tcp"
    ports    = ["80", "443"]
  }
}

resource "google_compute_firewall" "ssh" {
  name          = "open-notes-allow-ssh"
  network       = google_compute_network.open_notes.id
  direction     = "INGRESS"
  source_ranges = ["35.235.240.0/20"]
  target_tags   = ["open-notes-server"]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

resource "google_compute_address" "open_notes" {
  name   = "open-notes-ip"
  region = var.region
}

resource "google_compute_instance" "open_notes" {
  name         = "open-notes-vm"
  machine_type = "e2-small"
  zone         = var.zone
  metadata = {
    startup-script         = file("${path.module}/startup.sh")
    block-project-ssh-keys = "TRUE"
  }
  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-12"
      size  = 20
      type  = "pd-standard"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.open_notes.id
    access_config { nat_ip = google_compute_address.open_notes.address }
  }

  tags = ["open-notes-server"]

}
locals {
  github_repository_id = "1508593631"
  github_owner_id      = "299886874"
}

resource "google_project_service" "github_auth" {
  for_each = toset([
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "sts.googleapis.com",
    "iap.googleapis.com"
  ])

  service            = each.value
  disable_on_destroy = false
}

resource "google_service_account" "github_deployer" {
  account_id   = "open-notes-deployer"
  display_name = "Open Notes GitHub Deployer"

  depends_on = [google_project_service.github_auth]
}

resource "google_iam_workload_identity_pool" "github" {
  workload_identity_pool_id = "open-notes-pool"
  display_name              = "Open Notes GitHub Pool"

  depends_on = [google_project_service.github_auth]
}

resource "google_iam_workload_identity_pool_provider" "github" {
  workload_identity_pool_id = google_iam_workload_identity_pool.github.workload_identity_pool_id

  workload_identity_pool_provider_id = "github"
  display_name                       = "GitHub Actions"

  attribute_mapping = {
    "google.subject"                = "assertion.sub"
    "attribute.repository_id"       = "assertion.repository_id"
    "attribute.repository_owner_id" = "assertion.repository_owner_id"
    "attribute.ref"                 = "assertion.ref"
    "attribute.event_name"          = "assertion.event_name"
  }

  attribute_condition = "assertion.repository_id == '${local.github_repository_id}' && assertion.repository_owner_id == '${local.github_owner_id}' && assertion.ref == 'refs/heads/main' && assertion.event_name == 'push'"

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

resource "google_service_account_iam_member" "github_wif" {
  service_account_id = google_service_account.github_deployer.name
  role               = "roles/iam.workloadIdentityUser"

  member = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository_id/${local.github_repository_id}"
}

resource "google_iap_tunnel_instance_iam_member" "github_ssh" {
  project  = var.project_id
  zone     = var.zone
  instance = google_compute_instance.open_notes.name

  role   = "roles/iap.tunnelResourceAccessor"
  member = "serviceAccount:${google_service_account.github_deployer.email}"

  condition {
    title      = "SSH only"
    expression = "destination.port == 22"
  }
}

output "github_wif_provider" {
  value = google_iam_workload_identity_pool_provider.github.name
}

output "github_deploy_service_account" {
  value = google_service_account.github_deployer.email
}
resource "google_project_iam_member" "deployer_read" {
  project = var.project_id
  role    = "roles/compute.viewer"
  member  = "serviceAccount:${google_service_account.github_deployer.email}"
}

resource "google_project_iam_custom_role" "deployer_ssh" {
  role_id     = "openNotesSSH"
  title       = "Open Notes SSH Access"
  permissions = ["compute.instances.setMetadata"]
}

resource "google_compute_instance_iam_member" "deployer_ssh" {
  instance_name = google_compute_instance.open_notes.name
  zone          = var.zone
  role          = google_project_iam_custom_role.deployer_ssh.name
  member        = "serviceAccount:${google_service_account.github_deployer.email}"
}