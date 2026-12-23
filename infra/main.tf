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
  startup-script = file("${path.module}/startup.sh")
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