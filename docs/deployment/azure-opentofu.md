# Deploying to Azure with OpenTofu (Development Guide)

## Overview

In this guide, you will deploy this repository's default **`development`** environment—web frontend, backend API, container registry, secret store, and Azure SQL database into Microsoft Azure (`canadacentral`, Toronto) using **OpenTofu** (an open-source Infrastructure-as-Code tool) and **GitHub Actions**. Along the way, you will learn three core Infrastructure-as-Code (IaC) fundamentals: **how state files track cloud resources**, **how variables, outputs, and secrets stay separated**, and **declarative vs. imperative infrastructure**. Plan for **25–30 minutes** on an **Azure for Students** account—the default stack is sized to stay live 24/7 for a **full 12 months** (~CA$88–$91/year including GitHub Actions CI/CD, leaving ~CA$50+ of headroom inside the ~CA$143 [US$100] yearly student credit).

> **Important:** Azure for Students is strictly for learning and personal projects—never host a paying client's application on it. See [Where to Go Next: Customer Production Profiles](#where-to-go-next-customer-production-profiles-cad) at the end when you are ready to deploy on a customer's own Azure subscription.

---

## Prerequisites

Before starting, make sure you have:

- **An Azure for Students subscription** (or Pay-As-You-Go Azure subscription) with `canadacentral` allowed.
- **A GitHub account** so you can fork this repository, enable **Actions**, and configure **Settings → Environments**.
- **An OIDC identity provider** configured for the demo app (such as a free Auth0 or Authentik tenant—see [testing-auth0-and-authentik.md](../testing-auth0-and-authentik.md)).
- **Local CLI tools:** `git`, `python3`, the [Azure CLI (`az`)](https://learn.microsoft.com/cli/azure/install-azure-cli), and the [GitHub CLI (`gh`)](https://cli.github.com/). *(You do not need to install OpenTofu locally—GitHub Actions runs it for you. Installing `gh` lets the bootstrap script automatically look up your fork's immutable GitHub IDs—even on private forks—and lets you configure your GitHub Environment from the terminal.)*

Run these commands to confirm your local tools are installed and sign into both GitHub and Azure:

```bash
git --version
python3 --version
az --version | head -n 1
gh --version | head -n 1

gh auth login
gh auth status

az login
az account show --query "{name:name, id:id, tenantId:tenantId}" -o table
```

The first four lines verify that your local CLI tools are installed. `gh auth login` signs the GitHub CLI into your personal GitHub account (choose **GitHub.com → HTTPS → Login with a web browser**), and `gh auth status` confirms the active account. `az login` opens a browser window to sign into Azure, and `az account show` prints the exact subscription you are about to modify—double-check that it says **Azure for Students** (not another work or school subscription).

---

## Deployment Steps

### Step 1: Fork the Repository and Enable GitHub Actions

Do **not** deploy directly from a clone of the upstream class repository. Because GitHub Actions deploys using **Environment** settings and passwordless **OIDC Federation**, you must work from your own fork:

- **Why a fork is required for Azure OIDC:** GitHub assigns every account/organization and every forked repository its own unique numeric IDs (`owner.id` and `repo.id`). When GitHub Actions requests an Azure login token, it sends an immutable subject claim in the form `repo:<OWNER>@<ORG_ID>/<REPO>@<REPO_ID>:environment:development`. Azure will only accept tokens matching **your fork's** exact IDs—never the upstream repository's IDs.
- **Why `gh repo set-default` matters:** `gh repo fork --clone` creates your fork as `origin` and sets the class repo as `upstream`, making `upstream` the default target for `gh` commands. Pointing `gh` back to your fork ensures later `gh` commands modify *your* repository.

Fork and clone the repository with the GitHub CLI, replacing `YOUR_GITHUB_USERNAME` with your GitHub username:

```bash
# Fork the repository into your account and clone it locally:
gh repo fork champlain-college-saint-lambert/cloud_deployment_north_star --clone
cd cloud_deployment_north_star

# Edit the placeholder so gh commands target your fork instead of upstream:
gh repo set-default YOUR_GITHUB_USERNAME/cloud_deployment_north_star
```

Next, confirm your fork's immutable GitHub owner ID and repository ID using `gh api` (replacing `YOUR_GITHUB_USERNAME/YOUR_REPO_NAME`):

```bash
gh api repos/YOUR_GITHUB_USERNAME/YOUR_REPO_NAME \
  --jq '{full_name: .full_name, org_id: .owner.id, repo_id: .id}'
```

Concrete filled-in example for a student whose GitHub username is `alice-dev`:

```bash
gh repo fork champlain-college-saint-lambert/cloud_deployment_north_star --clone
cd cloud_deployment_north_star
gh repo set-default alice-dev/cloud_deployment_north_star

gh api repos/alice-dev/cloud_deployment_north_star \
  --jq '{full_name: .full_name, org_id: .owner.id, repo_id: .id}'
```

This prints a small JSON object containing your fork's `full_name`, numeric `org_id`, and numeric `repo_id`—the same values `bootstrap-azure.sh` will automatically read in Step 2.

Finally, open your fork in a browser (`gh repo view --web`), click the **Actions** tab, and click **I understand my workflows, go ahead and enable them**. *(GitHub disables Actions workflows on new forks by default until you opt in.)*

---

### Step 2: Run the One-Time Azure Bootstrap

Before GitHub Actions can deploy anything, Azure needs three small setup items inside a **Resource Group** (a folder in Azure that groups related cloud resources): a Storage Account to hold OpenTofu's tracking file, a **Key Vault** (Azure's encrypted secret and key store) to encrypt that tracking file, and a **Managed Identity** (a passwordless Azure identity that lets GitHub Actions log into Azure via short-lived OIDC tokens instead of stored passwords).

Run the bootstrap script from the root of **your cloned fork**, replacing `YOUR_GITHUB_USERNAME/YOUR_REPO_NAME` with **your fork's** path (not the upstream class repo) and choosing a short lowercase `YOUR_PROJECT_NAME` (3–10 letters/digits):

```bash
# Edit the placeholders before running:
./scripts/bootstrap-azure.sh \
  --env development \
  --repo YOUR_GITHUB_USERNAME/YOUR_REPO_NAME \
  --project YOUR_PROJECT_NAME
```

Here is a concrete filled-in example for `alice-dev/cloud_deployment_north_star`:

```bash
./scripts/bootstrap-azure.sh \
  --env development \
  --repo alice-dev/cloud_deployment_north_star \
  --project oidcdemo
```

Because you signed into `gh` in Prerequisites, this script automatically calls `gh api repos/<owner>/<repo>` to resolve your fork's numeric `org_id` and `repo_id` and binds Azure's Federated Identity Credential to the exact immutable subject `repo:<owner>@<org_id>/<repo>@<repo_id>:environment:development`. *(If you are on a private fork without `gh auth login`, pass `--org-id YOUR_ORG_ID --repo-id YOUR_REPO_ID` from Step 1.)* It also checks your Azure region policies, creates the state storage account, encryption key, and Managed Identity, and prints both a variable table and copy-paste `gh` commands for Step 3. It is safe to re-run if interrupted partway through.

> **How OpenTofu tracks cloud resources (State)**
>
> OpenTofu maintains a JSON **state file** mapping each resource block in your HCL configuration to its live Azure resource ID and current attributes. On every run, it diffs your code against that state to determine what must be created, updated in place, or destroyed.
>
> In this repository, [scripts/bootstrap-azure.sh](../../scripts/bootstrap-azure.sh) provisions a dedicated Azure Storage Account (`st<project>dev<hash>`) for `development.terraform.tfstate`, and [infra/environments/development/encryption.tf](../../infra/environments/development/encryption.tf) wraps both state files and saved plans with client-side AES-256-GCM encryption via Azure Key Vault (`key_provider "azure_vault"`). Storing encrypted state remotely keeps ephemeral GitHub Actions runners synchronized on existing infrastructure without exposing sensitive metadata in plain text.

**Checkpoint (Bootstrap):** Wait until you see `Bootstrap complete for environment: development` followed by `OIDC Federated Subject : repo:<your-user>@<org-id>/<your-repo>@<repo-id>:environment:development` and the `Environment Variables` / `gh` commands block. Confirm the subject includes `@<org-id>` and `@<repo-id>` for **your fork**, and keep this terminal output open for Step 3.

---

### Step 3: Configure the `development` GitHub Environment

Next, give GitHub Actions the values printed in Step 2 plus your OIDC identity provider settings. You can configure them either with the **GitHub CLI (`gh`)** (fastest) or in the GitHub web UI.

#### Option A: Fast path with GitHub CLI (`gh`)

1. Copy and run the `gh api` + `gh variable set` block printed at the end of Step 2's `bootstrap-azure.sh` output. That creates the `development` environment on your fork and uploads all 12 Azure bootstrap variables automatically.
2. Then add your OIDC identity provider variables and secret (replacing the placeholders with values from your Auth0 / Authentik tenant):

```bash
# Edit the placeholders before running:
FORK="YOUR_GITHUB_USERNAME/YOUR_REPO_NAME"

gh variable set OIDC_ISSUER --repo "$FORK" --env development --body "YOUR_OIDC_ISSUER"
gh variable set OIDC_CLIENT_ID --repo "$FORK" --env development --body "YOUR_PUBLIC_SPA_CLIENT_ID"
gh variable set OIDC_AUDIENCE --repo "$FORK" --env development --body "YOUR_API_AUDIENCE"
gh variable set OIDC_SCOPES --repo "$FORK" --env development --body "openid profile email"

# Prompts securely without saving the secret to shell history:
gh secret set OIDC_ACCESS_TOKEN_CHECK --repo "$FORK" --env development
```

Concrete filled-in example for `alice-dev/cloud_deployment_north_star`:

```bash
FORK="alice-dev/cloud_deployment_north_star"

gh variable set OIDC_ISSUER --repo "$FORK" --env development --body "https://dev-alice123.us.auth0.com/"
gh variable set OIDC_CLIENT_ID --repo "$FORK" --env development --body "aBcDeFgHiJkLmNoPqRsTuVwXyZ012345"
gh variable set OIDC_AUDIENCE --repo "$FORK" --env development --body "https://api.oidcdemo.example"
gh variable set OIDC_SCOPES --repo "$FORK" --env development --body "openid profile email"
gh secret set OIDC_ACCESS_TOKEN_CHECK --repo "$FORK" --env development
# Paste e.g. aud=https://api.oidcdemo.example when prompted
```

These commands store non-sensitive settings as GitHub Environment variables and encrypt `OIDC_ACCESS_TOKEN_CHECK` locally before uploading it as a masked Environment secret. *(Recommended: open **Settings → Environments → development** in your fork afterward and check **Required reviewers** so GitHub pauses for your approval before deploying.)*

#### Option B: GitHub Web UI

1. In your fork on GitHub, go to **Settings → Environments → New environment**.
2. Name the environment exactly **`development`** (lowercase—the workflows match this exact name).
3. *(Recommended)* Check **Required reviewers** and add yourself so GitHub pauses for your approval before deploying changes.
4. Under **Environment variables** (non-sensitive configuration), add every variable printed by `bootstrap-azure.sh`, plus your public OIDC settings:

| GitHub Environment Variable | What to paste | Concrete example |
| --- | --- | --- |
| `AZURE_CLIENT_ID` | Printed by `bootstrap-azure.sh` | `11111111-2222-3333-4444-555555555555` |
| `AZURE_TENANT_ID` | Printed by `bootstrap-azure.sh` | `aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee` |
| `AZURE_SUBSCRIPTION_ID` | Printed by `bootstrap-azure.sh` | `99999999-8888-7777-6666-555555555555` |
| `PROJECT_NAME` | Same value used in `--project` | `oidcdemo` |
| `TFSTATE_RESOURCE_GROUP` | Printed by `bootstrap-azure.sh` | `rg-oidcdemo-tfstate-dev` |
| `TFSTATE_STORAGE_ACCOUNT` | Printed by `bootstrap-azure.sh` | `stoidcdemodev4f9a1b` |
| `TFSTATE_CONTAINER` | Printed by `bootstrap-azure.sh` | `tfstate` |
| `STATE_ENCRYPTION_KV_URI` | Printed by `bootstrap-azure.sh` | `https://kv-oidcdemo-st-4f9a1b.vault.azure.net/` |
| `STATE_ENCRYPTION_KEY_NAME` | Printed by `bootstrap-azure.sh` | `tofu-state-development` |
| `ENTRA_SQL_ADMIN_LOGIN` | Printed by `bootstrap-azure.sh` | `id-oidcdemo-gh-dev` |
| `ENTRA_SQL_ADMIN_OBJECT_ID` | Printed by `bootstrap-azure.sh` | `77777777-6666-5555-4444-333333333333` |
| `RUNNER_LABEL` | Keep as `ubuntu-latest` | `ubuntu-latest` |
| `OIDC_ISSUER` | `YOUR_OIDC_ISSUER` (keep trailing `/` if your provider uses one) | `https://dev-alice123.us.auth0.com/` |
| `OIDC_CLIENT_ID` | `YOUR_PUBLIC_SPA_CLIENT_ID` | `aBcDeFgHiJkLmNoPqRsTuVwXyZ012345` |
| `OIDC_AUDIENCE` | `YOUR_API_AUDIENCE` | `https://api.oidcdemo.example` |
| `OIDC_SCOPES` | Space-separated scopes (must include `openid`) | `openid profile email` |

5. Under **Environment secrets** (masked values that never appear in logs), add one secret:

| GitHub Environment Secret | What to paste | Concrete example |
| --- | --- | --- |
| `OIDC_ACCESS_TOKEN_CHECK` | `YOUR_BACKEND_TOKEN_RULE` (from [testing-auth0-and-authentik.md](../testing-auth0-and-authentik.md)) | `aud=https://api.oidcdemo.example` |

> **Variables, outputs, and secret separation**
>
> **Variables** parameterize infrastructure definitions so the same modules deploy cleanly across accounts and environments, while **outputs** expose values Azure generates at provision time (such as FQDNs and Managed Identity IDs). Sensitive values belong in a masked secret store rather than in Git or plain build logs.
>
> Here, [infra/environments/development/variables.tf](../../infra/environments/development/variables.tf) defines the environment inputs (marking `oidc_access_token_check` as `sensitive = true`), [infra/environments/development/outputs.tf](../../infra/environments/development/outputs.tf) exports the resulting endpoints and identities, and [.github/workflows/infra-deploy.yaml](../../.github/workflows/infra-deploy.yaml) injects public settings from GitHub `vars.*` and secrets from `secrets.*` through `TF_VAR_*` environment variables. Keeping configuration, secrets, and generated outputs distinct lets the same repository be reused across teams without leaking credentials or hardcoding environment-specific URLs.

---

### Step 4: Preview (`plan`) and Deploy (`apply`) Your Azure Infrastructure

Now you will let OpenTofu create your `development` cloud stack in `canadacentral`: a **Virtual Network (VNet)** (an isolated private network inside Azure), an **Azure Container Registry (ACR)** (private Docker image storage), a **Key Vault**, a free-tier **Azure SQL Database** (passwordless Microsoft Entra ID authentication—no SQL passwords), and an **Azure Container Apps** environment hosting your frontend and internal-only backend.

#### 4a. Preview changes first (`plan`)

1. On GitHub (in **your fork**), open **Actions → Infrastructure Plan & Deploy (OpenTofu) → Run workflow**.
2. Select:
   - **Target Azure environment:** `development`
   - **Production cost/security profile:** *(leave default; ignored for `development`)*
   - **OpenTofu operation:** `plan`
   - **Enable `/healthz` & `/api/health` HTTP probes:** `false` *(leave unchecked for the first deploy)*
3. Click **Run workflow** (and approve the run if you enabled Required reviewers).

**Checkpoint (Init & Plan):** Open the workflow run logs. Under **OpenTofu Init**, you should see `OpenTofu has been successfully initialized!`. Under **OpenTofu Plan**, you should see a green summary near the bottom similar to `Plan: 21 to add, 0 to change, 0 to destroy.` with no red `Error:` lines. Nothing has been created in Azure yet.

#### 4b. Create the resources (`apply`)

1. Run **Actions → Infrastructure Plan & Deploy (OpenTofu) → Run workflow** again with the exact same settings, except change **OpenTofu operation** to **`apply`**.
2. Wait 4–8 minutes for Azure to provision the VNet, SQL Server, ACR, Key Vault, and Container Apps.

> **Declarative vs. imperative infrastructure**
>
> **Imperative** tooling executes an explicit sequence of commands step by step (for example, creating a resource group, then a storage account, then a role assignment). **Declarative** Infrastructure as Code instead specifies the target architecture, and the engine resolves resource dependencies and API calls automatically to converge on that state.
>
> In this workflow, [scripts/bootstrap-azure.sh](../../scripts/bootstrap-azure.sh) is imperative because it runs once to establish prerequisites, while [infra/environments/development/main.tf](../../infra/environments/development/main.tf) is declarative—composing reusable modules under `infra/modules/` that OpenTofu evaluates during `tofu plan` and reconciles during `tofu apply`. This makes changes idempotent and reviewable: repeated applies do not duplicate resources, and every modification produces an explicit diff before touching Azure.

**Checkpoint (Apply):** When the workflow finishes, click the workflow run and read the **Summary** tab. You should see **OpenTofu Deployment Summary (development)** listing:
- **Resource Group** (`rg-oidcdemo-dev-...`)
- **ACR Login Server** (`acroidcdemodev....azurecr.io`)
- **Frontend URL** (`https://ca-oidcdemo-dev-...azurecontainerapps.io`)
- **Backend Internal FQDN** (`ca-oidcdemo-dev-...internal...azurecontainerapps.io`)

*(Note: If you visit the Frontend URL right now, you will temporarily see a Microsoft ASP.NET sample page. OpenTofu already configures the frontend Container App's 12-Factor runtime environment variables (`APP_PUBLIC_URL`, `API_UPSTREAM_HOST`, and `OIDC_*`) and boots with that lightweight placeholder image until Step 5 pushes your real SPA image to ACR.)*

---

### Step 5: Register Callback URLs and Deploy the Application

Your OIDC provider needs to trust the live **Frontend URL** produced in Step 4 before users can sign in.

1. In your OIDC provider (Auth0 / Authentik), add these two exact URLs using the **Frontend URL** from Step 4's Job Summary (replace `YOUR_FRONTEND_URL` with your actual `https://...azurecontainerapps.io` URL):
   - **Allowed Callback URL:** `YOUR_FRONTEND_URL/callback`
   - **Allowed Logout URL / Web Origin:** `YOUR_FRONTEND_URL/` (and `YOUR_FRONTEND_URL` for Web Origin / CORS if your provider asks for it)
   - *Concrete example:* `https://ca-oidcdemo-dev-4f9a1b-frontend.gentlepond-12ab34cd.canadacentral.azurecontainerapps.io/callback`
2. On GitHub, open **Actions → Application Build & Deploy (Azure Container Apps) → Run workflow**.
3. Select:
   - **Target Azure environment:** `development`
   - **Frontend SPA implementation:** `angular` (or `vue` / `react`)
   - **Backend API implementation:** `spring-boot` (or `aspnet-core`)
4. Click **Run workflow**.

This workflow builds immutable, environment-agnostic Docker images tagged with the Git commit SHA (zero build-time config args), pushes them to ACR using passwordless OIDC (`az acr login`), updates the backend and frontend Container Apps with their runtime environment variables (`APP_PUBLIC_URL`, `API_UPSTREAM_*`, `NGINX_RESOLVER=auto`, and `OIDC_*`), and runs an automated smoke check across `/healthz`, `/config.json`, and `/api/health`.

**Checkpoint (App Deploy):** In the final workflow step (**Smoke-check live HTTPS endpoints**), you should see `Smoke check PASSED!`. Open your **Frontend URL** in a browser and confirm you can load the SPA, click **Sign in**, complete OIDC login, and see `/api/info` respond.

---

### Step 6: (Optional) Enable Health Probes and Prepare SQL Access

Two quick polish steps once your app is running:

1. **Turn on HTTP health probes:** Re-run **Infrastructure Plan & Deploy (OpenTofu)** with `environment: development`, `action: apply`, and **Enable `/healthz` & `/api/health` HTTP probes** checked (`true`). Azure will now automatically monitor your live Nginx `/healthz` and backend `/api/health` endpoints and restart unhealthy containers.
2. **When you add SQL queries to the backend:** The demo backends are currently stateless, while OpenTofu already provisions an Azure SQL Database and passes `AZURE_SQL_SERVER`, `AZURE_SQL_DATABASE`, and `AZURE_CLIENT_ID` into the backend container. Because SQL passwords are disabled (`azuread_authentication_only = true`), the Entra ID SQL Admin set in Step 3 is the server administrator who grants least-privilege `db_datareader` / `db_datawriter` access to your backend container's Managed Identity. Generate the exact SQL statement with:

```bash
# Replace placeholders with values from your Azure Resource Group or `tofu output`:
./scripts/grant-sql-mi-access.sh \
  --server YOUR_SQL_SERVER_FQDN \
  --database YOUR_SQL_DATABASE_NAME \
  --identity-name YOUR_BACKEND_IDENTITY_NAME \
  --client-id YOUR_BACKEND_IDENTITY_CLIENT_ID
```

Concrete filled-in example:

```bash
./scripts/grant-sql-mi-access.sh \
  --server sql-oidcdemo-dev-4f9a1b.database.windows.net \
  --database oidcdemodb \
  --identity-name id-oidcdemo-dev-4f9a1b-backend \
  --client-id 22222222-3333-4444-5555-666666666666
```

This prints an idempotent `CREATE USER [...] WITH SID = 0x..., TYPE = E;` script (converting the Managed Identity's Client ID into Azure SQL's binary SID format so it works even on locked-down college student accounts).

---

## 12-Month Azure for Students Budget (CAD, Including GitHub Actions)

The default `development` environment is sized so you can leave it live 24/7 for a full 12 months inside the ~CA$143 (US$100) Azure for Students credit—including CI/CD runs:

| Component | Default `development` Setting | Est. Monthly (CAD) | Est. 12-Month Total (CAD) |
| --- | --- | --- | --- |
| **Azure Container Registry** | `Basic` (10 GiB included) | ~CA$7.15 | ~CA$87 |
| **Azure Container Apps** | Consumption, `min = 0`, `max = 1` (180k vCPU-s & 360k GiB-s/mo free grant) | CA$0.00 | CA$0 |
| **Azure SQL Database** | Free Offer (`GP_S_Gen5_2`, `AutoPause` on limit) | CA$0.00 | CA$0 |
| **VNet, NSGs & Service Endpoints** | `Microsoft.Sql` & `Microsoft.KeyVault` | CA$0.00 | CA$0 |
| **Key Vault & State Storage** | Standard Key Vault + LRS encrypted state blob | <CA$0.10 | <CA$1 |
| **Log Analytics Workspace** | Disabled by default (live console streaming via `az containerapp logs show` is free) | CA$0.00 | CA$0 |
| **GitHub Actions CI/CD** | `ubuntu-latest` hosted runners (unlimited free on public repos; 2,000 free min/mo on private repos; ~CA$0.011/min only if exceeded). Optional scale-to-zero ACA Job runner shares the 180k vCPU-s free grant (~CA$0–$3/yr). | CA$0.00 | CA$0–$3 |
| **Total (24/7 for 1 Year)** | | **~CA$7.30/mo** | **~CA$88–$91/yr** *(~CA$50+ cushion under ~CA$143 credit)* |

---

## Cleanup / Teardown

Because the `development` stack stays within the 12-month Azure for Students credit, you can leave it running all year as a live reference deployment. Whenever you want to stop the ~CA$7.15/month ACR charge or clean up after a term, tear it down in one workflow run:

1. On GitHub, open **Actions → Infrastructure Teardown (OpenTofu Destroy) → Run workflow**.
2. Select:
   - **Target environment to destroy:** `development`
   - **Confirmation string:** type **`DESTROY-DEVELOPMENT`**
3. Click **Run workflow** (and approve if Required reviewers is enabled).

**Checkpoint (Teardown):** The workflow finishes with `Destroy complete! Resources: ... destroyed.` All billable app infrastructure (ACR, SQL, Container Apps, VNet, Key Vault) is removed. Your lightweight bootstrap Resource Group (`rg-oidcdemo-tfstate-dev`) stays intact (~CA$0.05/month for a few KB of encrypted state) so you can redeploy with a single `apply` later. If you want to delete *everything* permanently, remove that bootstrap Resource Group in the Azure Portal or with `az group delete --name rg-oidcdemo-tfstate-dev`.

---

## Common Pitfalls

| Symptom | Cause | Fix |
| --- | --- | --- |
| Workflows do not appear or cannot run in your forked repo | GitHub disables Actions workflows on new forks by default. | Open your fork's **Actions** tab and click **I understand my workflows, go ahead and enable them**. |
| `Authenticate to Azure via OIDC` fails with `AADSTS700213: No matching federated identity record found` | `bootstrap-azure.sh` was run against the upstream repo instead of your fork, or it could not fetch your private fork's numeric `org_id`/`repo_id` because `gh` wasn't signed in. | Run `gh auth login`, confirm your fork's IDs with `gh api repos/YOUR_GITHUB_USERNAME/YOUR_REPO_NAME --jq '{org_id: .owner.id, repo_id: .id}'`, and re-run `./scripts/bootstrap-azure.sh --env development --repo YOUR_GITHUB_USERNAME/YOUR_REPO_NAME --org-id <ORG_ID> --repo-id <REPO_ID> --project YOUR_PROJECT_NAME`. |
| `bootstrap-azure.sh` fails with `Resource region 'canadacentral' is NOT in your subscription's Allowed locations policy` | Microsoft assigns each Azure for Students account a fixed subset of ~5 allowed regions, and `main` defaults to `canadacentral`. | Check the allowed regions printed by `bootstrap-azure.sh`. You will need either a subscription that allows `canadacentral` or instructor guidance if your subscription restricts all Canadian regions. |
| `OpenTofu Apply` fails on `module.sql.azurerm_mssql_server.this` with `ProvisioningDisabled: Provisioning is restricted in this region` or `403 RequestDisallowedByPolicy` | Microsoft frequently restricts Azure SQL capacity in `canadacentral` on Azure for Students subscriptions, and a college management group policy may block European/other US regions where SQL still has free capacity. | Re-run `bootstrap-azure.sh` (it intersects all `Allowed locations` policies and checks SQL capacity): if another policy-allowed region reports `Available`, set `AZURE_SQL_LOCATION` (`gh variable set AZURE_SQL_LOCATION --repo YOUR_FORK --env development --body "<available-region>"`); if zero overlapping regions support SQL, remove `AZURE_SQL_LOCATION` (`gh variable delete AZURE_SQL_LOCATION --repo YOUR_FORK --env development`) and set `ENABLE_SQL=false` (`gh variable set ENABLE_SQL --repo YOUR_FORK --env development --body "false"`). The stateless demo frontend and backend deploy cleanly in `canadacentral` without SQL until a quota exception is granted or you deploy on a Pay-As-You-Go subscription. *(Production always deploys Azure SQL in `canadacentral`.)* |
| `Infrastructure Plan & Deploy` fails with `Missing GitHub Environment variable '...'` | A variable from `bootstrap-azure.sh` was added as a *Repository* variable instead of inside the **`development`** *Environment*, or the environment name has a typo/uppercase letter. | Open **Settings → Environments → development** (or re-run the `gh variable set --env development` block from Step 2) and verify every variable name matches Step 3 exactly. |
| `Application Build & Deploy` fails during `docker build` with `Invalid frontend build setting: OIDC_ISSUER` | `OIDC_ISSUER`, `OIDC_CLIENT_ID`, or `OIDC_AUDIENCE` was left blank in the `development` GitHub Environment. | Set all required OIDC variables in **Settings → Environments → development** (making sure `OIDC_ISSUER` starts with `https://`) and re-run the workflow. |
| Browser shows an OIDC "Callback URL mismatch" error after Step 5 | The live `https://...azurecontainerapps.io/callback` URL from Step 4 was not registered in Auth0 / Authentik (or still points to `http://localhost:3000/callback`). | Copy the exact **Frontend URL** from Step 4's Job Summary and add `<FRONTEND_URL>/callback` and `<FRONTEND_URL>/` in your OIDC provider. |
| Running `tofu plan` locally fails with `No configuration files` or `Backend initialization required` | Commands were run from the repository root instead of `infra/environments/development/`, or without `-backend-config=backend.hcl`. | Run `cd infra/environments/development` and `tofu init -backend-config=backend.hcl` (using the `backend.hcl` snippet printed at the end of `bootstrap-azure.sh`), or use the GitHub Actions workflow instead. |

---

## Where to Go Next: Customer Production Profiles (CAD)

When you build an application for a real customer, deploy to the **customer's own** Pay-As-You-Go Azure subscription using `infra/environments/production/` (selecting `environment: production` in the workflows). It reuses the exact same modules as `development`, parameterized into two practical `canadacentral` client profiles under [infra/environments/production/profiles/](../../infra/environments/production/profiles/):

| Profile (`profiles/*.tfvars`) | Est. Monthly Cost (CAD)* | Target Client & Key Differences vs. Development |
| --- | --- | --- |
| **Development** (`infra/environments/development`) | **~CA$7.30/mo** (~CA$88–$91/yr) | Survives 12 months on Azure for Students with ~CA$50+ cushion (including GitHub Actions): `min=0`/`max=1`, ACR Basic, SQL Free Offer, Log Analytics off (streaming logs free), free VNet Service Endpoints, Budgets off (`MS-AZR-0170P` unsupported). |
| **Small Shop** (`small-shop.tfvars`) | **~CA$35–$65/mo** | Smaller businesses needing compliant commercial hosting on a tight budget: ACR Basic + free VNet Service Endpoints, SQL `S0` (~CA$22/mo flat, 7-day PITR; or `Basic` ~CA$7/mo), `min=0` overnight scale-to-zero (bump to `1` for ~CA$20–$35/mo if zero cold starts are preferred), Key Vault purge protection, App Insights, **Budgets as Code (CA$85/mo)**. |
| **Security Premium** (`security-premium.tfvars`, default) | **~CA$185–$275/mo** | Businesses with stricter security & audit requirements (clinics, accounting/legal firms, B2B SaaS): **Private Endpoints + Private DNS** on ACR Premium (~CA$72/mo, zone-redundant, export disabled), Key Vault, and SQL (`public_network_access_enabled = false`), Zone-Redundant ACA (`min=1`, zero cold starts), SQL `S1` (~CA$43/mo) with **35-day PITR, 5-year LTR, in-Canada Geo-Redundant backups (`canadaeast`), and SQL Security Auditing**, 90-day audit diagnostics, optional scale-to-zero VNet GitHub Runner (~CA$0–$5/mo) for pushing to Private ACR, **Budgets as Code (CA$325/mo)**. |

\* Estimates in Canadian dollars (`CA$`) for `canadacentral` at ~1.43 CAD/USD. Confirm exact client pricing with the [Azure Pricing Calculator (Canada)](https://azure.microsoft.com/en-ca/pricing/calculator/).

> **Production Data Safety Note (`prevent_destroy` & TFLint):** In this shared teaching repository, the TFLint rule `azurerm_resources_missing_prevent_destroy` is disabled in [infra/.tflint.hcl](../../infra/.tflint.hcl) only so `development` labs can run `tofu destroy` cleanly (`lifecycle { prevent_destroy = true }` cannot be toggled with a variable in HCL). Before hosting real customer production data, **re-enable `azurerm_resources_missing_prevent_destroy`** (or maintain a dedicated production `.tflint.hcl`) and add `lifecycle { prevent_destroy = true }` to stateful resources (`azurerm_key_vault`, `azurerm_mssql_server`, and `azurerm_mssql_database`).
