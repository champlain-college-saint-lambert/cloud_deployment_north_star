# Connect Auth0 or Authentik

Configure hosted sign-in with the authorization code flow and S256 PKCE, then verify how provider roles or groups grant API permissions. The same provider configuration works with any frontend and backend pair when the issuer meets the selected token contract.

- [1. Auth0](#1-auth0)
- [2. Authentik](#2-authentik)
- [3. Verify authentication and authorization](#3-verify-authentication-and-authorization)
- [4. Inspect the actual tokens](#4-inspect-the-actual-tokens)
- [5. Troubleshooting](#5-troubleshooting)
- [6. Test all six framework combinations](#6-test-all-six-framework-combinations)
- [7. Extending the token architecture](#7-extending-the-token-architecture-optional-reading)

You need Docker with Docker Compose and an Auth0 test tenant or Authentik installation. After sign-in, verify access-token issuance and API authorization before deploying the configuration.

Automated tests exercise both token contracts with local HTTPS and signed-token fixtures on both backends. Test each provider and framework pair you deploy against your own tenant. Check sign-in, authorized API requests, and rejection of ID tokens.

Use a test tenant/application and disposable test accounts. Never paste raw tokens, passwords, client secrets or private keys into tickets, online JWT decoders, repository files or chat. The examples use placeholders and fictional resource identifiers. Use loopback HTTP for local development and HTTPS for deployed applications.

## Configuration overview

| Environment variable      | Responsibility                                                      | Used by                                      |
| ------------------------- | ------------------------------------------------------------------- | -------------------------------------------- |
| `FRONTEND`                | Choose Angular, Vue or React                                        | Compose                                      |
| `BACKEND`                 | Choose Spring Boot or ASP.NET Core                                  | Compose                                      |
| `APP_PUBLIC_URL`          | Public SPA URL and callback/logout base                             | Frontend build                               |
| `OIDC_ISSUER`             | Exact trusted issuer from discovery                                 | SPA and API                                  |
| `OIDC_CLIENT_ID`          | Public SPA OAuth client identifier                                  | SPA and API configuration                    |
| `OIDC_AUDIENCE`           | Expected API identifier in the JWT's `aud` claim                    | SPA authorization request and API validation |
| `OIDC_SCOPES`             | OAuth scopes requested by the SPA                                   | SPA                                          |
| `OIDC_ACCESS_TOKEN_CHECK` | Explicit claim requirements for verifying token purpose             | API only                                     |
| `OIDC_ENDPOINT_ORIGINS`   | Additional exact HTTPS origins allowed by browser CSP `connect-src` | Frontend build                               |

`OIDC_ENDPOINT_ORIGINS` can be empty when all browser-accessed identity endpoints share the issuer origin. If discovery, token exchange, UserInfo or signing keys use additional hosts, add the necessary exact HTTPS origins separated by spaces, e.g. `OIDC_ENDPOINT_ORIGINS="https://login.example.invalid https://keys.example.invalid"`. The issuer origin is automatically included. This does not bypass CORS, permit backend requests, or define a provider's trust contract. Rebuild the SPA after modifying its build settings.

### Why token-purpose validation is separate

An ID token identifies the authenticated user to the OAuth client. An access token authorizes calls to the API. Both may be signed JWTs with valid signatures, issuer, audience, lifetime and subject. In the Auth0 configuration described here, the intended audiences differ. Authentik 2025.10.2 uses the SPA client ID for both token types in this shared-audience configuration, so audience validation alone cannot distinguish them.

The backend always validates the signature, allowed algorithm, trusted issuer, expected audience, mandatory expiration/lifetime and nonblank subject. It then requires every configured token-purpose condition before applying the native permission gates. A valid signature does not make every JWT a valid API access token. Frontend permissions and guards are for user experience, not a security boundary.

### Mandatory positive-only claim checks

The same configuration syntax and semantics apply to both backends. The backend parses the setting at startup. There is no fallback, provider profile or automatically selected rule.

| Example rule                      | Requirement                                                                                        |
| --------------------------------- | -------------------------------------------------------------------------------------------------- |
| `uid`                             | Present, nonblank JSON string (not an array)                                                       |
| `token_use=access`                | Exact case-sensitive string equality or membership in an array of strings                          |
| `aud=https://api.example.invalid` | The exact API identifier appears in the audience                                                   |
| `aud=api,aud=userinfo`            | Both exact audience values are present, in either order                                            |
| `roles=customer,roles=admin`      | Both exact values are present in the roles claim; this illustrates matching, not permission grants |
| `azp=client-id,uid,scope`         | All three requirements must pass                                                                   |
| `azp,azp=client-id,uid,scope`     | Same requirements, additionally requiring `azp` to be a scalar string                              |

Every rule must match. Equality means exact string equality for a scalar and exact element membership for a nonempty array of nonblank strings. It applies to every supported top-level claim, not only `aud`. A bare name requires a scalar string. Distinct rules on the same claim are allowed; identical duplicate rules are invalid. Missing claims, blank values, numbers, booleans, nulls, objects, empty arrays and mixed/nested arrays fail validation, even if a malformed array also contains a matching string. Ambiguous duplicate JSON members must be rejected. There is no substring matching, type coercion, regex, inequality, OR, nested path, variable substitution or header selector. Names are simple case-sensitive ASCII identifiers (letter or underscore first; then letters, digits, underscores or hyphens). Surrounding whitespace is trimmed; values cannot contain literal commas, extra equals signs or control characters. Use outer `.env` quotes, not embedded quoting or escaping in the rule grammar.

For example, `aud=api` matches `"aud": "api"` and `"aud": ["api", "userinfo"]`, but not `"aud": "api-other"`, `"aud": ["userinfo"]` or `"aud": ["api", 123]`. It also matches `["api", "spa-client"]`: **positive audience matching does not exclude mixed audiences**. The native audience check is always required. The explicit `aud=...` rule repeats that check intentionally to make the token-purpose contract visible to students. It is sufficient only when the issuer reserves the API audience for access tokens. If ID tokens can contain it, require an additional reliably access-only discriminator or use a different issuer contract. An exclusion of one SPA ID is not a universal discriminator either. Do not deploy a policy if mutually exclusive ID/access validation cannot be established.

A missing, empty or syntactically malformed `OIDC_ACCESS_TOKEN_CHECK` prevents backend startup. A token that fails a configured check receives HTTP 401 on protected routes. A valid token lacking an endpoint permission receives HTTP 403. Syntactic validity cannot establish the issuer’s contract. The deployer must verify the provider's issuance and resource-binding contract. Never use generic common claims like `sub` alone as proof of token purpose.

**Sources:** [RFC 7519 §4.1.3 — audience](https://www.rfc-editor.org/rfc/rfc7519.html#section-4.1.3), [RFC 8725 §3.9 and §3.12 — audience and mutually exclusive validation](https://www.rfc-editor.org/rfc/rfc8725.html#section-3.12). See the [complete rule grammar and implementation](adapting-identity-providers.md#4-keep-mutually-exclusive-api-token-validation) and [provider permission setup](configuring-provider-permissions.md).

## 1. Auth0

### 1.1. Create the SPA

Open the [Auth0 Dashboard](https://manage.auth0.com/). Navigate to **Applications → Applications → Create Application**.

| Setting               | Value                        |
| --------------------- | ---------------------------- |
| Name                  | OIDC Demo                    |
| Application type      | Single Page Web Applications |
| Client authentication | None (public client)         |

Open the application's **Settings** tab and configure:

| Setting                               | Value                            |
| ------------------------------------- | -------------------------------- |
| Allowed Callback URLs                 | `http://localhost:3000/callback` |
| Allowed Logout URLs                   | `http://localhost:3000/`         |
| Allowed Web Origins                   | `http://localhost:3000`          |
| Allowed Origins (CORS), if applicable | `http://localhost:3000`          |
| Signing algorithm                     | RS256                            |
| OIDC Conformant, if shown             | Enabled                          |
| Grant type                            | Authorization Code               |

Save. Use Authorization Code with S256 PKCE (handled by the SPA SDK); do not enable implicit or password grants for this demo. Copy the domain and the SPA Client ID. Do not use a client secret in the SPA. Ensure a database connection is enabled for this application, with sign-up enabled if you want to test self-registration.

After creating the API and its permissions, grant this SPA user-delegated access before testing sign-in. [Authorize the SPA](#131-authorize-the-spa-to-access-the-api-required)

### 1.2. Create the REST API

Navigate to **Applications → APIs → Create API**.

| Setting           | Value                         |
| ----------------- | ----------------------------- |
| Name              | OIDC Demo API                 |
| Identifier        | `https://api.example.invalid` |
| Signing algorithm | RS256                         |

The identifier is the API's audience; it need not resolve to a real website. For this Auth0 recipe it must be distinct from the SPA client ID and reserved by the issuer for API access tokens (not ID tokens). The application itself permits a shared audience when a different reliable token-purpose contract is configured.

Open the API's **Settings** and enable both:

- [ ] Enable RBAC
- [ ] Add Permissions in the Access Token

Save. The latter enables an authorization token dialect that includes effective permissions, separately from requested OAuth scopes. The repository does not require the RFC 9068 dialect.

#### Configure the API access policy

Still in **Applications → APIs → OIDC Demo API → Settings**, locate **Application Access Policy**. Set:

| Access type                                             | Policy                                                 |
| ------------------------------------------------------- | ------------------------------------------------------ |
| User-Delegated Access (Accès délégué par l’utilisateur) | Allow via client-grant (per-application authorization) |
| Client Access (Accès client)                            | Deny All                                               |
| Anonymous Access (Accès anonyme), if shown              | Deny All                                               |

Save the settings. The SPA uses the Authorization Code flow on behalf of a signed-in user, not the Client Credentials flow. The public REST endpoint is still public: denying anonymous token issuance at Auth0 does not prevent unauthenticated HTTP requests to that endpoint.

The user-delegated policy requires an explicit application grant. Create the permissions next, then grant access from the SPA's **API Access** tab in step 1.3.1. Do not confuse this policy with RBAC: both the application grant and the user's permissions matter.

References: [Enable RBAC for APIs](https://auth0.com/docs/get-started/apis/enable-role-based-access-control-for-apis) and [API access policies](https://auth0.com/blog/developers-guide-api-access-policies-auth0/).

### 1.3. Create permissions

Navigate to **Applications → APIs → OIDC Demo API → Permissions**. Use **Add Permission** for each entry:

| Permission            | Description                 |
| --------------------- | --------------------------- |
| `read:customer`       | Read customer messages      |
| `read:admin-messages` | Read administrator messages |

The values are case-sensitive. Save both.

#### 1.3.1. Authorize the SPA to access the API (required)

Return to **Applications → Applications → OIDC Demo → API Access (Accès à l’API)**. This is the application-side screen, not the API's Permissions tab.

1. Locate the **OIDC Demo API** row. Confirm that its identifier matches `https://api.example.invalid`.
2. Open the access editor for that API (click **Edit** or the user-delegated access entry in the row, depending on the dashboard version).
3. In the right-side panel, select **User-Delegated Access (Accès délégué par l’utilisateur)**.
4. If the application is not yet authorized, click **Grant Access (Accorder l’accès)** or select **Authorized**.
5. Select both `read:customer` and `read:admin-messages` individually.
6. Leave **Always grant all permissions (Accorder toujours toutes les autorisations)** unchecked. This prevents future API permissions from being granted to the SPA automatically.
7. Save or confirm the changes if prompted. Verify that the access status shows **2 / 2 permissions granted (2 / 2 autorisations accordées)** and that both permission chips are selected.
8. Leave the **Client Access (Accès client)** and **Anonymous Access (Accès anonyme)** tabs unauthorized for this API. The SPA does not need machine-to-machine credentials or anonymous token issuance.

The completed screen should show:

| API Access tab — OIDC Demo API | Expected state            |
| ------------------------------ | ------------------------- |
| User-Delegated Access          | 2 / 2 permissions granted |
| Client Access                  | 0 / 2 permissions granted |
| Anonymous Access (if shown)    | 0 / 2 permissions granted |
| Always grant all permissions   | Unchecked                 |

This creates the user-delegated client grant that allows the SPA to request an access token for the API. It does **not** grant both permissions to every user. Their RBAC role assignments still determine their individual entitlements. The application grant defines the permissions the SPA is allowed to request; it is not a substitute for user authorization.

If the grant is missing, Auth0 may reject the `/authorize` request with `invalid_request` and a message that the client is not authorized to access the resource server. This occurs before the authorization code or token exchange and requires no application code changes to resolve.

Reference: [Application access to APIs: client grants](https://auth0.com/docs/get-started/applications/application-access-to-apis-client-grants).

### 1.4. Create roles and associate permissions

Navigate to **User Management → Roles → Create Role**. Create each role separately:

| Name            | Description             |
| --------------- | ----------------------- |
| `Customer`      | Default customer access |
| `Administrator` | Administrative access   |

For **Customer**:

1. Open the role.
2. Select **Permissions**.
3. Click **Add Permissions**.
4. Select **OIDC Demo API**.
5. Select `read:customer`.
6. Confirm **Add Permissions**.

Repeat for **Administrator**, selecting only `read:admin-messages`.

| Role          | Effective permissions                  |
| ------------- | -------------------------------------- |
| Customer      | `read:customer`                        |
| Administrator | `read:admin-messages`                  |
| Both roles    | `read:customer`, `read:admin-messages` |

Administrator does not automatically inherit Customer. This is deliberate: the demo tests both grants independently. Roles group permissions, and the application checks the permissions in the access token, not the role names.

Open **Customer** again and copy its role ID (`rol_...`). You will need it for the Action below.

Reference: [Auth0 RBAC](https://auth0.com/docs/manage-users/access-control/rbac) · [SPA application settings](https://auth0.com/docs/get-started/applications/application-settings).

### 1.5. Automatically assign Customer on first login

This optional provisioning flow is implemented inside Auth0, not in any application backend. Use manual role assignment if you do not need it; no Action is required to run the demo. It assigns Customer on a new user's first tenant login through the demo SPA. The Action runs when the user signs in. Existing users, users who first logged into another application, and failed initial provisioning attempts may need manual assignment.

#### 1.5.1. Create the Machine-to-Machine application

1. Navigate to **Applications → Applications → Create Application**.
2. Name it `OIDC Demo - Role Provisioning`.
3. Select **Machine to Machine Applications**.
4. Select **Auth0 Management API** as the API to authorize.
5. Grant `update:users` (the Management API permission used to assign roles to users). Do not grant unrelated privileges. `update:users` is tenant-wide, so use a dedicated test tenant and restrict the Action to the intended SPA and connection.
6. Confirm authorization. Open the new application's **Settings** and copy its domain, client ID and client secret.

These credentials are separate from the public SPA's credentials. The M2M client is used solely by the Auth0 Action. Never put its client secret in `.env`, the SPA, repository, screenshots or logs.

#### 1.5.2. Create a Post Login Action

Navigate to **Actions → Library → Create Action → Create Custom Action** (dashboard wording may vary).

| Setting | Value                           |
| ------- | ------------------------------- |
| Name    | Assign Default Customer Role    |
| Trigger | Login / Post Login              |
| Runtime | A supported Node.js LTS runtime |

In the Action editor, add the `auth0` dependency, selecting a supported **5.x** version. The example below uses the v5 SDK interface; do not substitute a different major version without checking its API.

Under **Secrets**, add:

| Secret name                | Value                                                                    |
| -------------------------- | ------------------------------------------------------------------------ |
| `MANAGEMENT_DOMAIN`        | Auth0 tenant domain, without `https://`                                  |
| `MANAGEMENT_CLIENT_ID`     | Role Provisioning client ID                                              |
| `MANAGEMENT_CLIENT_SECRET` | Role Provisioning client secret                                          |
| `CUSTOMER_ROLE_ID`         | Customer role ID copied in step 1.4                                      |
| `DEMO_SPA_CLIENT_ID`       | Public OIDC Demo SPA client ID from step 1.1                             |
| `DEMO_CONNECTION`          | Exact name of the dedicated database connection enabled for the demo SPA |

#### 1.5.3. Add the Action code

```javascript
const { ManagementClient } = require("auth0");

exports.onExecutePostLogin = async (event, api) => {
  // Limit default provisioning to the demo SPA.
  if (
    event.client.client_id !== event.secrets.DEMO_SPA_CLIENT_ID ||
    event.connection.name !== event.secrets.DEMO_CONNECTION
  ) {
    return;
  }

  // Do not restore a role that an administrator later removes.
  if (event.stats.logins_count !== 1) {
    return;
  }

  // Preserve administrator-controlled test exceptions.
  if (event.user.app_metadata?.skip_default_customer === true) {
    return;
  }

  const management = new ManagementClient({
    domain: event.secrets.MANAGEMENT_DOMAIN,
    clientId: event.secrets.MANAGEMENT_CLIENT_ID,
    clientSecret: event.secrets.MANAGEMENT_CLIENT_SECRET,
  });

  try {
    await management.users.roles.assign(event.user.user_id, {
      roles: [event.secrets.CUSTOMER_ROLE_ID],
    });
  } catch (error) {
    // Do not log credentials or tokens. Inspect the Action logs on failure.
    console.log("Default Customer role assignment failed.");
    api.access.deny("Account provisioning failed. Contact an administrator.");
  }
};
```

The assignment adds the Customer role without replacing existing roles. `app_metadata` is administrator-controlled, unlike user-editable profile metadata. The first-login condition avoids regranting a deliberately removed role. If provisioning fails, investigate the Action logs and assign the missing role manually; the first-login condition can prevent later attempts.

Reference: [Auth0 — Using the Management API in Actions (SDK v5)](https://support.auth0.com/center/s/article/using-the-management-api-in-actions) and [Default role on first login](https://support.auth0.com/center/s/article/How-do-I-add-a-default-role-to-a-new-user-on-first-login).

#### 1.5.4. Deploy the Action and attach it to the flow

1. Click **Deploy** in the Action editor.
2. Open **Actions → Triggers → Post Login** (or **Flows → Login**).
3. Add **Assign Default Customer Role** between Start and Complete.
4. Click **Apply** or **Save**.

Deploying the Action alone does not activate it. The Action must be attached to the trigger.

#### 1.5.5. Create test accounts

Navigate to **User Management → Users → Create User**, select the database connection enabled for the SPA and create separate test users. Open each user to assign roles in the **Roles** tab and to edit `app_metadata` as needed.

| Test user     | Manually assigned roles | Exempt from default Action? | Expected roles after first login |
| ------------- | ----------------------- | --------------------------- | -------------------------------- |
| Regular       | None                    | Yes                         | None                             |
| Customer      | None                    | No                          | Customer                         |
| Administrator | Administrator           | Yes                         | Administrator                    |
| Both          | Administrator           | No                          | Customer, Administrator          |

Before the first login of the Regular and Administrator-only accounts, set this in their `app_metadata` (preserve any other existing keys):

```json
{
  "skip_default_customer": true
}
```

For Customer and Both, omit that property or set it to `false`. If you skip the Action altogether, assign the Customer role manually where appropriate.

#### 1.5.6. Verify the default assignment

After launching the application (step 1.7), register a new account or sign in as the unused Customer test user. Check **User Management → Users → [user] → Roles** for Customer. Then sign out and sign back in and inspect a freshly issued access token. The expected permission claim is:

```json
{
  "permissions": ["read:customer"]
}
```

The access token from the login that triggers role assignment may omit the new permission. Sign in again to verify the claim. The optional Action and its credentials run in Auth0.

### 1.6. Configure `.env`

From the repository root:

```sh
cp .env.example .env
```

Edit `.env`:

```dotenv
FRONTEND=angular
BACKEND=spring-boot
APP_PUBLIC_URL=http://localhost:3000
OIDC_ISSUER=https://YOUR-TENANT.auth0.com/
OIDC_CLIENT_ID=demo-spa
OIDC_AUDIENCE=https://api.example.invalid
OIDC_ACCESS_TOKEN_CHECK="aud=https://api.example.invalid"
OIDC_SCOPES="openid profile email"
OIDC_ENDPOINT_ORIGINS=
```

Replace the issuer, `demo-spa` client ID, and API identifier with the actual values. Use the exact issuer from discovery. Keep its trailing slash when present. `OIDC_CLIENT_ID` is the SPA ID, **not** the provisioning M2M client ID. The frontend sends the `audience` parameter in its authorization request. Set the positive `aud=...` check to the same exact API identifier. No source changes are needed for this token contract. No token-purpose default exists.

### 1.7. Start and test Auth0

```sh
docker compose up --build
```

Before signing in, confirm that step 1.3.1 shows both permissions granted under the SPA’s User-Delegated Access to OIDC Demo API.

Open <http://localhost:3000>. Sign in as Customer, verify the default role assignment and obtain a fresh token as described above. Open the [API Playground](http://localhost:3000/playground). Expect Public 200, Protected 200, Customer 200 and Administration 403. Test the other accounts using section 3.

## 2. Authentik

Use a dedicated application in an Authentik installation. Do not change the configuration of unrelated applications. This recipe targets the Authentik 2025.10.2 token format. Use a dedicated provider and issuer for this application/API only, and validate the contract after upgrades.

### 2.1. Create the application and provider

Navigate to **Applications → Applications → Create with Provider**. Select **OAuth2/OpenID Provider**.

| Application setting | Value                   |
| ------------------- | ----------------------- |
| Name                | OIDC Demo               |
| Slug                | `oidc-demo`             |
| Launch URL          | `http://localhost:3000` |

| Provider setting                   | Value                                                                                                            |
| ---------------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| Name                               | OIDC Demo Provider                                                                                               |
| Client type                        | Public                                                                                                           |
| Client ID                          | Keep generated value                                                                                             |
| Signing key                        | RSA signing certificate supporting RS256                                                                         |
| Encryption key                     | None for the signed-JWT demo                                                                                     |
| Redirect URI                       | `http://localhost:3000/callback`                                                                                 |
| Redirect matching                  | Strict                                                                                                           |
| Logout URI (notification endpoint) | Leave empty                                                                                                      |
| Logout Method                      | Leave default; unused when URI is empty                                                                          |
| Authorization flow                 | Default implicit-consent flow, if available                                                                      |
| Access token validity              | `minutes=10`                                                                                                     |
| Issuer mode                        | Each provider has a different issuer                                                                             |
| Configure Bindings                 | Leave empty for this test if no additional access policy is needed; do not bypass existing organization policies |

Do not enter `http://localhost:3000/` in Logout URI: it is a front-/back-channel notification endpoint, not a post-logout redirect. The SPA initiates logout and does not implement notification handlers. If the version offers a separate post-logout redirect setting, use `http://localhost:3000/`. Verify provider logout behavior separately. [Authentik logout documentation](https://docs.goauthentik.io/add-secure-apps/providers/oauth2/frontchannel_and_backchannel_logout/). Implicit consent refers to the consent screen; the SPA uses Authorization Code with PKCE, not the OAuth Implicit grant.

### 2.2. Create groups

Under **Directory → Groups**, create:

| Group                      | Permission bundle |
| -------------------------- | ----------------- |
| `oidc-demo-customers`      | Customer          |
| `oidc-demo-administrators` | Administrator     |

Do not grant Authentik superuser privileges to these application groups.

### 2.3. Create a permission scope mapping

Navigate to **Customization → Property Mappings → Create** and select **OAuth2 Scope Mapping**.

| Setting     | Value                               |
| ----------- | ----------------------------------- |
| Name        | OIDC Demo Permissions               |
| Scope name  | `oidc_demo`                         |
| Description | Effective OIDC Demo API permissions |

Use this Python expression:

```python
permissions = []
if ak_is_group_member(request.user, name="oidc-demo-customers"):
    permissions.append("read:customer")
if ak_is_group_member(request.user, name="oidc-demo-administrators"):
    permissions.append("read:admin-messages")
return {"permissions": permissions}
```

The mapping returns a string array of effective permissions. A user with both groups gets both values. A user with neither gets `[]`. Requesting `oidc_demo` alone does not grant permissions. The custom scope's name is arbitrary; it activates this mapping and is not a hardcoded API validation requirement. [Expression helpers](https://docs.goauthentik.io/add-secure-apps/providers/property-mappings/expression/).

### 2.4. Attach the mapping

Open **Applications → Providers → OIDC Demo Provider → Edit**. Under **Advanced protocol settings**, select the OpenID, Profile, Email and OIDC Demo Permissions scope mappings. Enable **Include claims in ID token**. Authentik documents that this setting controls whether scope mapping claims are included in both ID and access tokens. Verify with your installed version.

The API must never accept an ID token just because it contains `permissions`. Review all scope mappings and other claim sources. Do not add `azp`, `uid` or `scope` to ID tokens, or override trust claims such as `iss`, `aud`, `sub`, `exp`. The shared-audience contract relies on that provider-side guarantee. Restrict the provider to the intended application and user flows; do not enable unnecessary grants or share the provider with unrelated resources.

References: [OAuth2 provider](https://docs.goauthentik.io/add-secure-apps/providers/oauth2/) and [Provider property mappings](https://docs.goauthentik.io/add-secure-apps/providers/property-mappings/).

### 2.5. Assign test users

Use **Directory → Users** and assign direct group membership:

| User          | oidc-demo-customers | oidc-demo-administrators |
| ------------- | ------------------- | ------------------------ |
| Regular       | No                  | No                       |
| Customer      | Yes                 | No                       |
| Administrator | No                  | Yes                      |
| Both          | Yes                 | Yes                      |

Assign Authentik groups manually for this exercise.

### 2.6. Verify discovery

Open `https://YOUR-AUTHENTIK/application/o/oidc-demo/.well-known/openid-configuration` in your browser. Check `issuer`, `authorization_endpoint`, `token_endpoint`, `userinfo_endpoint`, `jwks_uri` and `end_session_endpoint` if available. Copy the exact issuer. The provider's metadata and signing-key endpoints must be HTTPS.

### 2.7. Change `.env` and rebuild

Create or edit `.env` at the repository root. If switching from another identity provider, sign out of that provider first:

```dotenv
FRONTEND=angular
BACKEND=spring-boot
APP_PUBLIC_URL=http://localhost:3000
OIDC_ISSUER=https://YOUR-AUTHENTIK/application/o/oidc-demo/
OIDC_CLIENT_ID=demo-spa
OIDC_AUDIENCE=demo-spa
OIDC_ACCESS_TOKEN_CHECK="azp,azp=demo-spa,uid,scope"
OIDC_SCOPES="openid profile email oidc_demo"
OIDC_ENDPOINT_ORIGINS=
```

Replace `demo-spa` with the same generated public client ID in `OIDC_CLIENT_ID`, `OIDC_AUDIENCE` and the `azp=...` requirement. These are literal values, not variable references interpreted by the validator. The API requires a matching `azp`, a nonblank string `uid` and a nonblank string `scope`. It does not require a particular scope value. To additionally enforce scalar shape for `azp`, use `OIDC_ACCESS_TOKEN_CHECK="azp,azp=YOUR_AUTHENTIK_CLIENT_ID,uid,scope"`. The frontend sends an `audience` parameter; verify that the installed provider accepts the authorization request. Add exact extra HTTPS protocol origins to `OIDC_ENDPOINT_ORIGINS` only if needed for browser CSP. No Java or C# method replacement is required for this token contract.

```sh
docker compose up --build --force-recreate
```

Sign in, open Profile, reload and use the API Playground. Inspect both tokens as described in section 4.

### 2.8. Verify API audience and token purpose

| Check                                                   | Auth0                                         | Authentik                                              |
| ------------------------------------------------------- | --------------------------------------------- | ------------------------------------------------------ |
| Configured API audience                                 | Dedicated API identifier                      | Same value as SPA client ID                            |
| Explicit purpose check                                  | `aud=https://api.example.invalid`             | `azp=YOUR_AUTHENTIK_CLIENT_ID,uid,scope`               |
| Why the ID token fails                                  | It must not contain the reserved API audience | It must not satisfy all access-only claim requirements |
| Signature, issuer, audience membership, expiry, subject | Required                                      | Required                                               |
| Permissions                                             | Strict top-level string array                 | Same                                                   |

In this shared-audience configuration, Authentik ID and access tokens can share issuer, audience, subject, timestamps, nonce and permissions. The [Authentik 2025.10.2 token serializer](https://github.com/goauthentik/authentik/blob/version/2025.10.2/authentik/providers/oauth2/id_token.py) adds `azp`, `uid` and `scope` when serializing access tokens. These are not universal access-only claims. The dedicated provider must represent this application's API boundary, and its issuance policies and controlled property mappings must guarantee that an ID token cannot satisfy the full discriminator. Do not override registered trust claims or introduce the discriminator into ID tokens. Keep grants limited to the intended use, check the issuer and actual token shapes, and revalidate after upgrades. Native audience validation requires the configured client ID in the audience, but the generic claim check does not require a singleton audience. Likewise `azp=value` supports valid string arrays; use the explicit scalar presence rule as shown in step 2.7 if the contract requires a string. Do not silently infer provider-specific constraints. Never disable audience or signature validation. If the resource or token-purpose guarantees cannot be established, do not deploy the configuration. See [RFC 8725 §3.12](https://www.rfc-editor.org/rfc/rfc8725.html#section-3.12).

### 2.9. Switching providers without code changes

1. Sign out and close any existing demo session. Use a fresh browser session if needed.
2. Set all provider-dependent values in `.env` together: issuer, client ID, audience, scopes, explicit token-purpose check and any additional endpoint origins. Do not mix values from two issuers.
3. Run the commands below from the repository root. The SPA's provider settings are build-time values; recreating only the backend is not sufficient when switching providers.

```sh
docker compose down
docker compose up --build --force-recreate -d
```

4. Sign in, inspect fresh tokens and run the access matrix and ID-token substitution checks in sections 3–4. For a purpose-rule-only change, recreate the backend with `docker compose up -d --force-recreate backend`.

The same Java and C# source code is used for both providers. The root `compose.yaml` supplies `OIDC_ACCESS_TOKEN_CHECK` to the backend only. [Spring JwtConfiguration.java](../backends/spring-boot/src/main/java/example/oidc/configuration/JwtConfiguration.java) parses the setting at startup and adds [AccessTokenCheck](../backends/spring-boot/src/main/java/example/oidc/configuration/AccessTokenCheck.java) to the native JWT validation chain. [ASP.NET Core Program.cs](../backends/aspnet-core/src/Program.cs) parses the same setting before startup, then [JwtPolicy.cs](../backends/aspnet-core/src/Configuration/JwtPolicy.cs) evaluates [AccessTokenCheck](../backends/aspnet-core/src/Configuration/AccessTokenCheck.cs) in JWT Bearer's `OnTokenValidated` event. Both checks inspect the original signed payload after native signature verification. Configure the token contract in `.env` instead of editing or swapping validators. The identity provider must satisfy the documented token and permission contracts.

## 3. Verify authentication and authorization

Use fresh tokens after any change to roles or groups. The following matrix assumes a valid access token satisfying the backend's token contract whenever the user is authenticated.

| User                     | Public | Protected | Customer | Administration |
| ------------------------ | -----: | --------: | -------: | -------------: |
| Anonymous                |    200 |       401 |      401 |            401 |
| Regular (no permissions) |    200 |       200 |      403 |            403 |
| Customer only            |    200 |       200 |      200 |            403 |
| Administrator only       |    200 |       200 |      403 |            200 |
| Both                     |    200 |       200 |      200 |            200 |

The Playground calls these real endpoints:

| Name           | Method and path                        |
| -------------- | -------------------------------------- |
| Public         | `GET /api/messages/public`             |
| Protected      | `GET /api/messages/protected`          |
| Customer       | `GET /api/messages/protected/customer` |
| Administration | `GET /api/messages/admin`              |

Enable deliberate bearer omission in the Playground while signed in. Protected endpoints must return 401. A missing permission on an otherwise valid token must return 403. Public endpoints do not require a bearer token. If an explicitly invalid bearer is sent to a public endpoint, authentication-handler behavior can differ between frameworks: Spring may return 401, while ASP.NET Core may serve the resource anonymously (200).

### Frontend routing and session checklist

- [ ] `/public` and `/playground` are accessible anonymously.
- [ ] `/protected` and `/profile` require login.
- [ ] `/customer` requires `read:customer`.
- [ ] `/admin` requires `read:admin-messages`.
- [ ] The Customer page displays its customer and public API results; only the protected request normally includes a bearer.
- [ ] Restricted navigation links are hidden for unauthorized users.
- [ ] Direct URL navigation is guarded, not just menu clicks.
- [ ] Reloading restores the authenticated session when valid.
- [ ] Logout clears the local session; verify provider logout separately.
- [ ] A fresh token reflects changes to role/group assignments.
- [ ] An expired or invalid token is rejected by protected API endpoints.
- [ ] Presenting an ID token instead of the API access token is rejected (401).

The API is the security boundary. Frontend guards and decoded permissions are only for UI behavior. Self-contained access tokens issued before a permission change may remain valid until expiration, depending on the deployment's revocation policy.

## 4. Inspect the actual tokens

In Firefox, open the SPA, press F12, open **Network / Réseau**, enable persistent logs, sign out and back in, filter for `token` and open the response of the token exchange POST. Identify `access_token` and `id_token` separately. Do not use another application's internal session JWT.

Run the following locally in a terminal. It decodes tokens locally and displays selected claims. Treat the output as sensitive because it can contain user or session identifiers.

```sh
python3 - <<'PY'
import base64
import json
from getpass import getpass


def decode(segment):
    segment += "=" * (-len(segment) % 4)
    return json.loads(base64.urlsafe_b64decode(segment))


for name in ("Access token", "ID token"):
    token = getpass(f"Paste {name}: ").strip()
    parts = token.split(".")
    if len(parts) != 3:
        print(f"{name}: not a three-part signed JWT; inspect the provider configuration.")
        continue
    header, payload, _ = parts
    h = decode(header)
    p = decode(payload)
    print(f"\n{name} header:")
    print(json.dumps({k: h[k] for k in ("alg", "typ") if k in h}, indent=2))
    print(f"{name} selected claims:")
    keys = ("iss", "aud", "permissions", "scope", "client_id", "azp", "uid", "nonce", "token_use", "iat", "exp")
    print(json.dumps({k: p[k] for k in keys if k in p}, indent=2))
    print()
PY
```

Decoding does not verify the signature. The backend's JWT library performs signature and token validation. Redact identifiers before sharing the selected output.

Illustrative Auth0 access-token claims (with API and UserInfo audiences):

```json
{
  "iss": "https://YOUR-TENANT.auth0.com/",
  "aud": [
    "https://api.example.invalid",
    "https://YOUR-TENANT.auth0.com/userinfo"
  ],
  "permissions": ["read:customer"]
}
```

Auth0 may instead emit `aud` as a single string. Both formats satisfy the positive `aud=https://api.example.invalid` rule. The ID token must not include this reserved API audience. A mixed SPA/API token would satisfy positive audience matching; use another reliable positive discriminator if your issuer cannot guarantee separation.

Illustrative Authentik access-token claims (shared-audience configuration):

```json
{
  "iss": "https://YOUR-AUTHENTIK/application/o/oidc-demo/",
  "aud": "YOUR_AUTHENTIK_CLIENT_ID",
  "azp": "YOUR_AUTHENTIK_CLIENT_ID",
  "uid": "example-token-identifier",
  "scope": "oidc_demo email openid profile",
  "permissions": ["read:customer"]
}
```

The Authentik example is intended for `OIDC_ACCESS_TOKEN_CHECK="azp=YOUR_AUTHENTIK_CLIENT_ID,uid,scope"`. Its ID token can contain the same audience, nonce and permissions but must lack the reserved access-token claim combination. The examples show selected claims from hypothetical tokens. Check actual issuance and API acceptance.

### Test ID-token substitution locally

With the demo running locally, use your own test account and copy the ID token from the token exchange response into the hidden prompt below. Do not paste it into a chat, URL, source file or shell command history. Run once with the ID token (expect 401), then with its valid access token (expect 200 on Protected). The Python script sends the request directly to loopback, disables redirects, and displays only the HTTP status.

```sh
python3 - <<'PY'
from getpass import getpass
from urllib.request import HTTPRedirectHandler, ProxyHandler, Request, build_opener
from urllib.error import HTTPError

class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None

token = getpass("Test token: ").strip()
request = Request("http://localhost:3000/api/messages/protected",
                  headers={"Authorization": "Bearer " + token})
try:
    with build_opener(ProxyHandler({}), NoRedirect()).open(request, timeout=10) as response:
        print("HTTP", response.status)
except HTTPError as error:
    print("HTTP", error.code)
PY
```

Use only your local test deployment; production traffic must use HTTPS. Repeat for both backends and both provider configurations.

## 5. Troubleshooting

| Symptom                                                                       | What to check                                                                                                                                                                                                                                                              |
| ----------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Backend will not start                                                        | Missing, blank, malformed or duplicate `OIDC_ACCESS_TOKEN_CHECK` requirements; check Compose interpolation and backend logs                                                                                                                                                |
| Login does not redirect                                                       | Issuer, discovery metadata, HTTPS                                                                                                                                                                                                                                          |
| Callback error                                                                | Exact registered callback and SPA origin; check Auth0 Monitoring → Logs for the provider error                                                                                                                                                                             |
| Auth0: client is not authorized to access resource server (`invalid_request`) | Verify the API identifier, API Application Access Policy, and the SPA’s **API Access → OIDC Demo API → User-Delegated Access** grant (step 1.3.1). Both permissions must be selected for the demo. Retry login; no Docker rebuild is needed for this provider-only change. |
| CSP error                                                                     | Exact HTTPS connection origins in `OIDC_ENDPOINT_ORIGINS`; rebuild                                                                                                                                                                                                         |
| CORS error                                                                    | Provider accepts the SPA origin                                                                                                                                                                                                                                            |
| Customer role not assigned                                                    | Action deployed and attached, correct SPA ID, first-login condition, app_metadata, M2M authorization, Action logs                                                                                                                                                          |
| Customer role assigned but permission missing                                 | Fresh login/token, API RBAC and permission inclusion, correct permission/role association                                                                                                                                                                                  |
| Login works but Protected returns 401                                         | Correct `OIDC_ACCESS_TOKEN_CHECK`, audience, issuer, signing key, token expiration and fresh backend container; for Authentik check matching `azp` and nonblank string `uid`/`scope`                                                                                       |
| Protected works but Customer returns 403                                      | Exact `permissions` array contains `read:customer`                                                                                                                                                                                                                         |
| Customer link missing                                                         | Frontend permission reader, access token contents, active session                                                                                                                                                                                                          |
| Old provider still in use                                                     | Sign out, rebuild/recreate containers and clear stale test session if needed                                                                                                                                                                                               |
| Authentik permissions missing                                                 | Mapping attached, requested `oidc_demo` scope, claims inclusion, group memberships                                                                                                                                                                                         |
| Auth0 access token has no API audience or is opaque                           | Dedicated API identifier, authorization request audience, application grant, signed JWT configuration                                                                                                                                                                      |
| ID token returns 200 on Protected                                             | Stop using the configuration; establish an access-only audience or other mutually exclusive discriminator before deployment                                                                                                                                                |
| Token has the right audience plus another audience                            | Membership matching is expected; verify issuer reserves the API identifier for access tokens, not ID tokens                                                                                                                                                                |

Check the logs:

```sh
docker compose logs --tail=100 backend
docker compose logs --tail=100 frontend
```

Verify public connectivity:

```sh
curl -i http://localhost:3000/api/health
curl -i http://localhost:3000/api/info
curl -i http://localhost:3000/api/messages/public
```

## 6. Test all six framework combinations

Once the provider's token contract is satisfied with Angular + Spring Boot, edit only `FRONTEND` and `BACKEND` to select another pair. Supported values are `angular`, `vue`, `react` and `spring-boot`, `aspnet-core`.

```dotenv
FRONTEND=vue
BACKEND=aspnet-core
```

Sign out before switching and rebuild:

```sh
docker compose up --build --force-recreate
```

Record results only after authentication, routing and all authorization checks pass.

| Combination            | Auth0 passed | Authentik passed |
| ---------------------- | ------------ | ---------------- |
| Angular + Spring Boot  | ☐            | ☐                |
| Angular + ASP.NET Core | ☐            | ☐                |
| Vue + Spring Boot      | ☐            | ☐                |
| Vue + ASP.NET Core     | ☐            | ☐                |
| React + Spring Boot    | ☐            | ☐                |
| React + ASP.NET Core   | ☐            | ☐                |

## 7. Extending the token architecture (optional reading)

The demo supports signed JWT access tokens with the documented permission representation and trusted issuer/resource contract. A provider that satisfies this contract can be configured without code changes. The grammar checks payload claims, not JOSE headers. [RFC 9068](https://www.rfc-editor.org/rfc/rfc9068.html) defines `typ: at+jwt` for its JWT access-token profile, but a header-only discriminator is not expressible by the current grammar. Using that standard as the discriminator requires a small validation adaptation. Do not claim the demo enforces every RFC 9068 requirement merely because it accepts a compatible token.

Opaque or reference access tokens and encrypted JWTs (JWE) require a different token-processing contract. The table describes possible adaptations outside the reference implementation.

| Change                                     | Opaque/reference access token                                                         | Signed-then-encrypted JWT                                             |
| ------------------------------------------ | ------------------------------------------------------------------------------------- | --------------------------------------------------------------------- |
| Token processing                           | Trusted introspection endpoint, active status and resource/purpose checks             | Decrypt with API-held key, validate inner signature and claims        |
| Spring Boot                                | Native opaque-token introspection support; adapt authority conversion                 | Nimbus processor configured for decryption and signature verification |
| ASP.NET Core                               | Suitable introspection handler/library instead of local JwtBearer validation          | IdentityModel decryption keys/algorithms; validate inner token        |
| Deployment                                 | Backend-only introspection credentials; bounded timeouts and fail closed              | Secure key storage, allowed encryption algorithms, rotation           |
| SPA                                        | Obtain effective permissions from an authenticated API endpoint, not token decoding   | Same                                                                  |
| Session expiry                             | Use SDK/token response expiration instead of reading an unreadable access-token `exp` | Same                                                                  |
| OAuth code + PKCE and bearer transport     | Generally unchanged                                                                   | Generally unchanged                                                   |
| API permission gates and business services | Retain where compatible                                                               | Retain where compatible                                               |

An authenticated session/permissions endpoint can return the user's effective permissions to the SPA; it must not replace server authorization. The Profile page should display only meaningful available diagnostics. Do not log credentials or tokens, and do not assume introspection `active=true` alone establishes API resource binding. Decryption alone also does not establish issuer authenticity. Treat these extensions as implementation work that requires explicit trust assumptions and end-to-end tests.

References: [RFC 7662 — token introspection](https://www.rfc-editor.org/rfc/rfc7662.html), [RFC 7516 — JWE](https://www.rfc-editor.org/rfc/rfc7516.html), [Spring Security opaque tokens](https://docs.spring.io/spring-security/reference/servlet/oauth2/resource-server/opaque-token.html), [NimbusJwtDecoder](https://docs.spring.io/spring-security/reference/api/java/org/springframework/security/oauth2/jwt/NimbusJwtDecoder.html), [Microsoft TokenDecryptionKey](https://learn.microsoft.com/en-us/dotnet/api/microsoft.identitymodel.tokens.tokenvalidationparameters.tokendecryptionkey).

## Final verification checklist

Before deploying the application, verify the actual issuer and token contract, complete the login and API authorization tests for each framework combination in use, and confirm that ID tokens are rejected. Repeat these checks after changing identity-provider settings or upgrading the provider. If the optional Auth0 Action is enabled, verify its role assignment and failure handling separately. Dashboard labels and provider behavior may vary by version; consult the linked official documentation when needed. Local signed-token tests complement, but do not replace, end-to-end tests against the configured identity provider.
