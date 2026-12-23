# Open Notes

A simple web application where users can anonymously post notes and delete their own. I built this project to practice Terraform, Docker, CI/CD, and cloud infrastructure on Google Cloud.

[Live demo](https://34.70.109.85)

## Tech Stack

Terraform | Google Cloud Compute Engine | Docker Compose | Node.js | PostgreSQL | Nginx | GitHub Actions

## How It Works

1. **Infrastructure:** Terraform creates the VPC, subnet, firewall rules, static IP, and virtual machine.
2. **Containers:** Docker Compose runs the application, PostgreSQL database, and Nginx reverse proxy.
3. **HTTPS:** Nginx secures the application with a Let's Encrypt certificate.
4. **CI/CD:** GitHub Actions tests the application and automatically deploys changes to the VM using Workload Identity Federation and IAP.
5. **Monitoring:** GitHub Actions checks the application's HTTPS health endpoint every hour.

The project demonstrates how I can provision, deploy, and monitor a cloud application without manually configuring everything on the server.
