# Open Notes

A small anonymous notes application built as a hands-on Cloud and DevOps project.

[Live demo](https://34.70.109.85) · [CI/CD runs](https://github.com/muradpetrosyancloud/open-notes/actions)

## Architecture

```text
Browser → HTTPS :443 → Nginx → Node.js :3000 → PostgreSQL :5432
                         GCP Compute Engine / Docker Compose
GitHub Actions → WIF → Google Cloud IAM → IAP SSH → deployment
```

## Infrastructure and operations

- Terraform provisions a custom VPC, regional subnet, firewall rules, reserved external IP and Debian Compute Engine VM.
- A startup script installs Docker; Compose manages Nginx, Node.js and PostgreSQL.
- PostgreSQL uses a persistent named volume. Application and database ports are not published publicly.
- Nginx terminates TLS using a Let's Encrypt IP certificate; Certbot renewal is scheduled through cron.
- SSH is restricted to Google's IAP range. GitHub Actions uses Workload Identity Federation and temporary SSH keys rather than a stored service account key.
- CI builds and starts the stack, checks the health endpoint and cleans up the disposable test database. CD deploys the tested commit and checks production HTTPS.

## Local development

Prerequisites: Docker with Compose and Git.

```bash
git clone https://github.com/muradpetrosyancloud/open-notes.git
cd open-notes
```

Create a local `.env` containing `POSTGRES_PASSWORD=your_random_password`, then:

```bash
docker compose up -d --build
curl http://localhost:8080/api/health
```

Open http://localhost:8080. Stop with `docker compose down`; adding `-v` deletes the database volume.

## Infrastructure

The `infra/` directory contains Terraform configuration. Supply your own project ID, region and zone in a local tfvars file, authenticate using Application Default Credentials, and review `terraform plan` before applying. The GitHub identity restrictions must be adapted for your own repository.

## Monitoring

The application exposes `/api/health`; CI and CD use this endpoint for smoke checks. A separate GitHub Actions uptime workflow checks the public HTTPS health endpoint hourly and supports manual runs. Failures appear in Actions; notification delivery depends on GitHub notification settings. Scheduled runs can be delayed and are not a substitute for dedicated production monitoring.

## Limitations

This is a learning deployment on a single VM, not a highly available production service. Deployment rebuilds on the VM and may briefly interrupt service. Database backups, comprehensive tests and abuse protection are future improvements. Never commit credentials, Terraform state or TLS private keys.
