# Azure URL Monitor (Automated, IaC + CI/CD)

A production-style Azure project that **provisions infrastructure automatically** and **deploys a serverless monitoring app** on every push.

This project checks a configurable list of URLs on a schedule and sends an alert if any endpoint is **down** or **too slow**.

---

## What this demonstrates (DevOps portfolio ready)

- **Infrastructure as Code**
  - Bicep (recommended) *and* Terraform (alternative)
- **CI/CD with GitHub Actions**
  - OIDC login (no long-lived credentials)
  - Infra deployment workflow
  - App deployment workflow (zip deploy)
- **Azure serverless + observability**
  - Azure Functions (Python)
  - Application Insights telemetry/logging
  - Key Vault secret handling (webhook stored securely)
- **Operational design**
  - Config-driven checks (URLs, thresholds)
  - Alerting and failure reporting

---

## Architecture

- **Azure Function (Timer Trigger)** runs every 5 minutes
- Reads:
  - `URL_LIST` (comma-separated URLs)
  - `LATENCY_THRESHOLD_MS`
- Sends alert via a webhook stored in **Key Vault**
- Logs results to **Application Insights**

---

## Quick start (Bicep)

### Prerequisites
- Azure subscription
- Azure CLI
- A webhook URL (Teams/Slack/Logic App)

### Deploy infra
1. Edit `infra-bicep/main.parameters.dev.json` and replace:
   - `alertWebhookUrl` (or set it via GitHub Actions secret)

2. Deploy (subscription-scope):
```bash
az login
az account set --subscription <SUBSCRIPTION_ID>

az deployment sub create \
  --name url-monitor-dev \
  --location eastus \
  --template-file infra-bicep/main.bicep \
  --parameters @infra-bicep/main.parameters.dev.json

