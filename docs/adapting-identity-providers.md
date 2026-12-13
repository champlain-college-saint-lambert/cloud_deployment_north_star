# Adapt the applications to an identity provider

The connection examples cover an Auth0 custom API and a dedicated Authentik provider. Local signed fixtures exercise both token contracts against the same backend builds. Confirm the signed token and permission contract in your deployment using the [Auth0 and Authentik connection guide](testing-auth0-and-authentik.md). Standard OIDC discovery and sign-in can work even when the provider's access-token format, API audience, permission claims, or logout require changes. RFC 9068 is optional. This API accepts signed JWTs, so opaque tokens and introspection are outside the example.

A **role** groups users or capabilities. A **permission** grants an application action, such as `read:customer`. An **OAuth scope** describes delegated access requested by a client and granted by an authorization server. A client asking for a scope does not automatically give a user an application permission. Keep the existing permission checks when switching providers. See [provider-side setup](configuring-provider-permissions.md) to issue the expected claim or [direct role checks](using-role-based-authorization.md) if the client's policy requires them.

## 1. Select the deployment and inspect what it issues

Sign out of the old provider. Choose the applications, then copy the root template and set the new public values. The issuer must match discovery exactly, including any trailing slash. Verify the API resource binding and set an explicit access-token check for the chosen issuer. Equal client and audience values are allowed when the issuer guarantees the shared identifier represents this application/API boundary.

```dotenv
FRONTEND=angular
BACKEND=spring-boot
APP_PUBLIC_URL=http://localhost:3000
OIDC_ISSUER=https://identity.example.com/
OIDC_CLIENT_ID=example-spa
OIDC_AUDIENCE=https://api.example.com
OIDC_SCOPES="openid profile email"
OIDC_ACCESS_TOKEN_CHECK="aud=https://api.example.com"
```

Use the provider's documented discovery URL and check `issuer`, `authorization_endpoint`, `token_endpoint`, `jwks_uri`, `userinfo_endpoint` when used, and `end_session_endpoint` when available. Inspect the authorization code exchange locally in the browser's Network panel. Its `access_token` goes to the REST API as a bearer. Its `id_token` establishes the SPA session. An application session identifier is a separate credential. Keep all bearer tokens private, including in browser export files, shell history, screenshots, and logs.

For local inspection only, save this short script outside the repository. It reads input without echo and performs no verification.

```python
import base64
import getpass
import json

header, payload, signature = getpass.getpass("JWT: ").strip().split(".")
for segment in (header, payload):
    padded = segment + "=" * (-len(segment) % 4)
    print(json.dumps(json.loads(base64.urlsafe_b64decode(padded)), indent=2))
```

Fictional access-token fragments:

```json
{ "alg": "RS256", "typ": "JWT", "kid": "example-key" }
```

```json
{
  "iss": "https://identity.example.com/",
  "sub": "user-123",
  "aud": "https://api.example.com",
  "iat": 1780000000,
  "exp": 1780003600,
  "permissions": ["read:customer"]
}
```

An ID token would ordinarily have `"aud":"example-spa"` and a nonce. Compare both actual tokens. Inspect `alg`, optional `typ`, `iss`, all `aud` values, `exp`, applicable `nbf`, `sub`, scopes, permissions, and any client or purpose claims required by the provider. A decoded claim or a successful sign-in proves neither authenticity nor an issuer guarantee. The SPA validates the ID token with its OIDC integration and reads the decoded access-token permissions for navigation. The API independently validates the access token.

If the provider already meets the contract, the configured HTTPS endpoint policy, the authorization request and standard logout behavior, edit only `.env`, rebuild and recreate the containers. Otherwise apply the relevant edits below. Keep the SDKs, controllers, and business services.

## 2. Request the resource using one mechanism

**What and when.** Change the request only when provider documentation or the token shows the current request selects the wrong resource. The reference clients send the API identifier in the `audience` parameter used by the Auth0 configuration. A server that supports RFC 8707 may use `resource`; Entra v2 uses an API-specific delegated scope.

**Where and how.** In `oidcSettings`, replace the relevant property. Use `customParamsCodeRequest` only if the server requires the resource again in the code exchange. Leave the callback URI, PKCE, state and nonce handling intact. [Angular settings](../frontends/angular/src/app/core/auth/oidc.ts) · [Vue settings](../frontends/vue/src/auth/oidc.ts) · [React settings](../frontends/react/src/auth/oidc.ts) · [RFC 8707](https://www.rfc-editor.org/rfc/rfc8707.html)

```ts
// Angular 22.0.3, inside the returned OpenIdConfiguration
customParamsAuthRequest: { audience: config.audience }, // current
customParamsAuthRequest: { resource: config.audience }, // alternative

// Vue and React, inside the returned UserManagerSettings (oidc-client-ts 3.5.0)
extraQueryParams: { audience: config.audience }, // current
resource: config.audience, // alternative; remove extraQueryParams above
```

For a scope-only provider, remove the resource-request property and put the documented API scope in `OIDC_SCOPES`. The expected `OIDC_AUDIENCE` comes from the resource registration and provider contract, not from the token request parameter name or the SPA registration. **Verify** that the API token has the intended audience and that a token for another API receives 401.

## 3. Read the permissions the provider actually issues

**What and when.** Keep the default claim when the issuer already emits the expected top-level string array. Rename it only when the values already mean the same permissions. For groups or roles, explicitly translate grants belonging to this application and tenant. Unknown values must confer no permissions.

**Where and how.** Change the claim in `can` in [Angular](../frontends/angular/src/app/core/auth/token.ts), [Vue](../frontends/vue/src/auth/token.ts), and [React](../frontends/react/src/auth/token.ts). Change the guarded converter in Spring's [SecurityConfig](../backends/spring-boot/src/main/java/example/oidc/configuration/SecurityConfig.java) and change both the [JWT shape check](../backends/aspnet-core/src/Configuration/JwtPolicy.cs) and [native policies](../backends/aspnet-core/src/Program.cs) in .NET. Keep the routes, requested authorities, and REST endpoints.

For an issuer that puts permissions under the literal key `https://app.example.com/permissions`, use that key in the frontend predicate:

```ts
return claimStrings(
  decodeSelected(bearer(user))["https://app.example.com/permissions"],
).includes(permission);
```

In Spring, use the same literal key in the authority converter and the claim-shape check. Keep the empty authority prefix and the route policies.

```java
permissions.setAuthoritiesClaimName("https://app.example.com/permissions");
```

In ASP.NET Core, use the same literal key throughout the permission-shape and claim cleanup logic in `JwtPolicy.Events` and in both policies registered in `Program.cs`.

```csharp
options.AddPolicy("ReadCustomer", p =>
    p.RequireClaim("https://app.example.com/permissions", "read:customer"));
options.AddPolicy("ReadAdminMessages", p =>
    p.RequireClaim("https://app.example.com/permissions", "read:admin-messages"));
```

If the issuer emits `{"groups":["demo-customers","unrelated-admin"]}`, use an explicit mapping instead of a rename. In a TypeScript `can`, replace the permission expression with:

```ts
const groups = claimStrings(decodeSelected(bearer(user)).groups);
return (
  (permission === "read:customer" && groups.includes("demo-customers")) ||
  (permission === "read:admin-messages" &&
    groups.includes("demo-administrators"))
);
```

In Spring replace the `setJwtGrantedAuthoritiesConverter` lambda. Native signature and standard claims validation still precede this converter. Import `java.util.ArrayList`, `org.springframework.security.core.GrantedAuthority`, and `org.springframework.security.core.authority.SimpleGrantedAuthority`.

```java
jwtAuthentication.setJwtGrantedAuthoritiesConverter(jwt -> {
  List<GrantedAuthority> granted = new ArrayList<>();
  if (!(jwt.getClaims().get("groups") instanceof Collection<?> groups)
      || !groups.stream().allMatch(String.class::isInstance)) return granted;
  if (groups.contains("demo-customers")) granted.add(new SimpleGrantedAuthority("read:customer"));
  if (groups.contains("demo-administrators")) granted.add(new SimpleGrantedAuthority("read:admin-messages"));
  return granted;
});
```

In .NET keep the native `RequireClaim` policies and substitute this for the permissions shape block in `OnTokenValidated`, using the existing parsed `payload`. Add `using System.Security.Claims;`. Remove all incoming permission claims before adding derived claims, including case variants matched by native claim policy lookup.

```csharp
var principal = context.Principal!;
foreach (var currentIdentity in principal.Identities)
    foreach (var claim in currentIdentity.Claims.Where(candidate =>
        string.Equals(candidate.Type, "permissions", StringComparison.OrdinalIgnoreCase)).ToArray())
        currentIdentity.RemoveClaim(claim);

var identity = (ClaimsIdentity)principal.Identity!;
if (payload.RootElement.TryGetProperty("groups", out var groups) &&
    groups.ValueKind == JsonValueKind.Array &&
    groups.EnumerateArray().All(group => group.ValueKind == JsonValueKind.String))
{
    var names = groups.EnumerateArray().Select(group => group.GetString()).ToHashSet(StringComparer.Ordinal);
    if (names.Contains("demo-customers")) identity.AddClaim(new Claim("permissions", "read:customer"));
    if (names.Contains("demo-administrators")) identity.AddClaim(new Claim("permissions", "read:admin-messages"));
}
```

**Verify.** Test both groups separately, both combined, unrelated groups, mixed arrays, wrong case, scalars and missing claims. Where the SPA remains on `permissions` because the issuer can emit them natively, keep its existing extractor. Use the access token for the UI as well as the API, never an ID-token group claim.

## 4. Keep mutually exclusive API token validation

Set `OIDC_ACCESS_TOKEN_CHECK` to explicit requirements the trusted issuer guarantees only this API's access tokens can satisfy. Both backends require the setting at startup for distinct and shared audiences. Equal values are accepted at configuration time and do not select a policy. The rules apply after native JWT authentication and before permission checks. An unmet rule or ambiguous payload produces 401 on protected routes. The rules never grant permissions.

### Rule format

Use a comma-separated list of positive requirements. Every entry must match. Surrounding whitespace is trimmed from entries, names, and configured values. Claim strings in tokens are compared as issued. Compose handles the outer quotes in `.env`.

| Entry                  | Required JSON shape and value                                                                                                                               |
| ---------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `name`                 | One present, nonblank JSON string. An array fails, even when it contains one nonblank string.                                                               |
| `name=value`           | A nonblank string equal to the literal, or a nonempty array entirely of nonblank strings with the literal as one element. This applies to every claim name. |
| `name,name=value`      | The scalar string must equal the literal.                                                                                                                   |
| `aud=api,aud=userinfo` | Both values must be present, in either order. A single scalar cannot satisfy both. The same holds for `roles=customer,roles=admin`.                         |

Names are case-sensitive top-level keys matching `[A-Za-z_][A-Za-z0-9_-]*`. Literal values use ordinal, case-sensitive comparison. For example, `aud=api` accepts `"aud":"api"` and `"aud":["api","userinfo"]`. It rejects `"aud":"other-api"`, `"aud":[]`, and `"aud":["api",null]`. Missing claims, blank strings, objects, numbers, booleans, nulls, and arrays containing a blank, null, nested array, or nonstring fail the check. Duplicate JSON members are rejected before evaluation. Duplicate rules such as `aud=api, aud = api` are invalid after trimming.

Empty entries and values, controls such as tabs and line breaks, extra equals signs, and malformed operators are configuration errors. Inequality, negation, OR, parentheses, internal quoting, escaping, glob or regex expressions, and nested lookups are outside the grammar. Values can contain ordinary URI punctuation such as `:/#-._%`. The characters `! < > ( ) ' " \ | * ?`, the sequence `&&`, and the delimiters `, =` are reserved. The evaluator performs no interpolation or whitespace splitting on a claim. Enter the actual client or resource value rather than `$CLIENT_ID`.

### Choose the rule from the issuer's guarantees

- **Dedicated resource.** `aud=https://api.example.com` intentionally repeats the native audience membership check. Choose it only if the issuer reserves that API audience for access tokens. An ID token with the SPA audience alone fails. API plus UserInfo succeeds. An otherwise valid signed JWT with both SPA and API audiences also passes an audience-only rule, even if it is an ID token. The fixture demonstrates that synthetic case, independently of what the issuer actually issues. An exclusion for the SPA would still say nothing about ID tokens for another client. If the provider can include the API audience in ID tokens, require another reliable positive access-only discriminator or do not deploy this contract. [Auth0 ID tokens](https://auth0.com/docs/secure/tokens/id-tokens) · [Auth0 access-token validation](https://auth0.com/docs/secure/tokens/access-tokens/validate-access-tokens)
- **Shared client and resource identifier.** The shared audience alone cannot distinguish access and ID tokens or establish a resource boundary. Use a dedicated per-provider issuer and an issuer-guaranteed access-only contract, as in the [tested fixture configurations](testing-auth0-and-authentik.md). A valid signature, issuer, audience, and lifetime can still describe a JWT intended for a different use.
- **Documented access-only claim.** A provider may support a rule such as `token_use=access`. Use it only with independently verified native resource binding and a documented purpose guarantee. Nonce, scope, subject, or claims such as `azp` and `uid` are not universal purpose markers. Do not use a policy that ID tokens can satisfy. [RFC 8725 §§3.9 and 3.12](https://www.rfc-editor.org/rfc/rfc8725.html#section-3.9)

### Implementation

Spring reads `OIDC_ACCESS_TOKEN_CHECK` in [JwtConfiguration.java](../backends/spring-boot/src/main/java/example/oidc/configuration/JwtConfiguration.java), parses it eagerly, and adds [AccessTokenCheck](../backends/spring-boot/src/main/java/example/oidc/configuration/AccessTokenCheck.java) to the native JWT validator chain. Nimbus still verifies signatures and resolves keys through the existing HTTPS discovery guard. Discovery stays lazy. The validator inspects the verified compact JWT payload because normalized claims can lose original JSON types. ASP.NET Core constructs [AccessTokenCheck](../backends/aspnet-core/src/Configuration/AccessTokenCheck.cs) in [Program.cs](../backends/aspnet-core/src/Program.cs). [JwtPolicy](../backends/aspnet-core/src/Configuration/JwtPolicy.cs) evaluates it in `OnTokenValidated` using the same parsed payload it uses for permission shape checks. ASP.NET Core uses JWT Bearer’s built-in `JwtSecurityTokenHandler` path. IdentityModel’s default `JsonWebTokenHandler` rejects array-valued `azp` before the generic rule can check its shape. Native signature, issuer, audience, lifetime and JOSE validation still run. [IdentityModel 8.19.2 payload reader](https://github.com/AzureAD/azure-activedirectory-identitymodel-extensions-for-dotnet/blob/8.19.2/src/Microsoft.IdentityModel.JsonWebTokens/Json/JsonWebToken.PayloadClaimSet.cs)

Both frameworks retain trusted signing algorithms, exact issuer, native audience membership, expiration, applicable `nbf`, a nonblank subject, and 30 seconds of lifetime tolerance. They accept absent `typ`, `JWT`, `at+jwt`, and `application/at+jwt`. Spring Security uses `JwtTypeValidator` and compares the names case-insensitively. Nimbus represents a JSON null type as absent. ASP.NET Core requires exact spelling for a present type and rejects explicit null. Both reject blank strings and other unsupported type values. RFC 9068 is optional. Its explicit JOSE type is a useful discriminator in a matching resource server, but these payload-only rules cannot require any header value. The sample does not implement the full RFC 9068 profile. [Spring Security JWT type validation](https://docs.spring.io/spring-security/reference/7.2/migration/servlet/oauth2.html) · [RFC 9068](https://www.rfc-editor.org/rfc/rfc9068.html)

When the trusted JWKS entry includes `x5c`, both backends check the leaf signing certificate's validity dates with 30 seconds of tolerance at either boundary. Keys published without certificates can still verify tokens. Trust comes from the configured issuer's HTTPS discovery and JWKS. The lifetime check does not validate a certificate chain against a CA store. Renew certificates before expiry and account for the normal JWKS refresh interval, especially when a renewal reuses the same key and `kid`. [IdentityModel signing-key validation](https://github.com/AzureAD/azure-activedirectory-identitymodel-extensions-for-dotnet/blob/8.19.2/src/Microsoft.IdentityModel.Tokens/Validators.cs)

### Adapting to opaque or encrypted access tokens

The demo's SPAs decode signed JWT access tokens for permission-aware UI and selected Profile claims. Angular also reads the access token's `exp`. Authorization Code with PKCE and bearer transport can remain when access tokens become opaque or encrypted. Adapt all three SPAs to read permissions from a backend-authenticated session or permissions endpoint and use the token response's `expires_in` or SDK-managed expiry. Backend authorization stays authoritative.

- **Opaque or reference tokens.** Use a trusted introspection endpoint with backend-only credentials and bounded timeouts. Fail closed on errors or inactive responses. Validate resource binding, token purpose and permissions from the response. Spring Security has native opaque-token introspection. ASP.NET Core requires a suitable introspection handler or library in place of JWT Bearer for these tokens. [RFC 7662](https://www.rfc-editor.org/rfc/rfc7662.html) · [Spring Security opaque tokens](https://docs.spring.io/spring-security/reference/servlet/oauth2/resource-server/opaque-token.html)
- **Signed-then-encrypted JWTs (JWE).** Configure API-side decryption keys and trusted encryption algorithms, then validate the decrypted inner signature and claims. Store and rotate decryption keys securely. Spring's Nimbus decoder can use a suitable JWT processor. .NET IdentityModel supports token decryption keys. Evaluate the verified inner payload for purpose and permission shape. [RFC 7516](https://www.rfc-editor.org/rfc/rfc7516.html) · [NimbusJwtDecoder](https://docs.spring.io/spring-security/reference/api/java/org/springframework/security/oauth2/jwt/NimbusJwtDecoder.html) · [.NET token decryption keys](https://learn.microsoft.com/en-us/dotnet/api/microsoft.identitymodel.tokens.tokenvalidationparameters.tokendecryptionkey)

These are authentication-layer and SPA adaptations. The sample implements signed JWT access tokens with compatible issuer, resource, algorithm, subject, lifetime, and permission semantics. Its controllers, business services, and native permission gates can stay where compatible. Providers that cannot establish a reliable token-purpose and resource contract are outside the sample.

## 5. Adapt trusted endpoints, algorithms, and logout

**Where and when.** Check `trustedEndpoint` in [Angular](../frontends/angular/src/app/core/auth/endpoint-policy.ts), [Vue](../frontends/vue/src/auth/endpoint-policy.ts), and [React](../frontends/react/src/auth/endpoint-policy.ts) for the HTTPS requirement. On the server, [Spring’s JWT configuration](../backends/spring-boot/src/main/java/example/oidc/configuration/JwtConfiguration.java) checks the discovery issuer and the initial JWKS URL. [.NET JWT Bearer](../backends/aspnet-core/src/Program.cs) requires HTTPS metadata and HTTPS signing-key requests. Its [discovery check](../backends/aspnet-core/src/Configuration/DiscoveryIssuerCheck.cs) verifies the exact metadata issuer before the document can select keys.

**How.** The configured issuer supplies trusted HTTPS endpoint URLs through discovery, including endpoints hosted elsewhere. For split origins, add the provider's browser connection destinations to `OIDC_ENDPOINT_ORIGINS`. The [build helper](../frontends/build-config.mjs) uses this setting only for Nginx and Vite development `connect-src`. The setting is neither shipped in SPA JavaScript nor passed to the backends.

```dotenv
OIDC_ENDPOINT_ORIGINS="https://login.example.com https://keys.example.com"
```

Rebuild the SPA and recreate the API after a provider change. CSP constrains browser connections. It does not constrain top-level redirects or server egress. This model relies on the issuer and its authenticated discovery document. HTTPS redirects within native backend transports can reach other HTTPS origins. Keep token and UserInfo endpoints configured to answer directly, and approve only trusted origins in the browser CSP. Angular blocks redirects for its credential-bearing OIDC POSTs. Vue/React retain the SDK's Fetch behavior under CSP, and native JOSE refuses remote JWKS redirects. In production, deploy network egress restrictions, explicit endpoint configuration or per-hop redirect controls if the environment must defend against a compromised issuer or redirected public metadata requests.

If the provider publishes a stable, deployment-controlled HTTPS key URL, Spring Boot also supports `spring.security.oauth2.resourceserver.jwt.jwk-set-uri` alongside `issuer-uri` and `audiences`. To make that source adaptation here, bind the key URI in [application.yml](../backends/spring-boot/src/main/resources/application.yml), read it via `jwt.getJwkSetUri()` in `JwtConfiguration.decoder`, and validate it with the existing HTTPS check before passing it to `NimbusJwtDecoder.withJwkSetUri`. Remove the discovery fetch and keep the decoder's issuer, audience, algorithm, lifetime and application validators. Nimbus still refreshes keys at the configured URI. Verify TLS and downgrade behavior with the test fixture, and update the configured URL if the provider changes it. [Spring Security resource server configuration](https://docs.spring.io/spring-security/reference/7.2/servlet/oauth2/resource-server/jwt.html#oauth2resourceserver-jwt-jwkseturi)

**Verify.** Test an HTTPS split host with a valid issuer, a discovery issuer mismatch, and a plaintext JWKS URL or redirect. Remove a split browser origin from the CSP and confirm connections to that host fail. Confirm a token-supplied key URL cannot determine where the API obtains keys.

Change RS256 only for a documented, supported asymmetric signing algorithm. Edit `spring.security.oauth2.resourceserver.jwt.jws-algorithms` in Spring, `ValidAlgorithms` in .NET, the header check in [Angular's protocol extension](../frontends/angular/src/app/core/auth/oidc-protocol-interceptor.ts), and the `jwtVerify` algorithms in [Vue](../frontends/vue/src/auth/oidc.ts) and [React](../frontends/react/src/auth/oidc.ts). Adjust the ID and access token lists independently when the provider uses different signing policies. Verify acceptance of the new approved signature and rejection of an unapproved algorithm, including unsigned JWTs.

Standard logout uses Angular's [getEndSessionUrl/logoffLocal](../frontends/angular/src/app/core/auth/auth.ts) and `signoutRedirect` after local `removeUser()` in Vue and React. If an endpoint is unavailable, local session removal can still succeed. Check the browser actually reaches the trusted endpoint and the next fresh authorization request behaves as expected. An upstream federated session may survive. The reference reads UserInfo from discovery. If a provider supplies the needed profile only in the ID token, use `autoUserInfo: false` in the Angular configuration and `loadUserInfo: false` in Vue and React. Keep new ID-token validation and verify the displayed subject and profile on a fresh session. Cognito needs the localized URL change below.

## 6. Rebuild and verify

Use `docker compose up --build --force-recreate` at the root with the new `.env`. Open the configured public URL. The local default is `http://localhost:3000`. Sign in from a direct protected URL, check the return route and profile, reload, run the Playground with and without the bearer, and sign out. A build is necessary because the SPA embeds the public settings. If you already switched without signing out, clear the old application's site session in the browser.

| Caller                        | Public | Protected | Customer | Administration |
| ----------------------------- | -----: | --------: | -------: | -------------: |
| Anonymous                     |    200 |       401 |      401 |            401 |
| Authenticated, no permissions |    200 |       200 |      403 |            403 |
| Customer only                 |    200 |       200 |      200 |            403 |
| Administration only           |    200 |       200 |      403 |            200 |
| Both permissions              |    200 |       200 |      200 |            200 |

Both APIs authenticate a supplied bearer on public routes. An invalid bearer yields 401 in Spring Security. ASP.NET Core can still serve the route anonymously. See the [REST API reference](rest-api.md).

Also test the corresponding direct routes and navigation links. Use a controlled fixture to verify 401 for ID-token substitution under the chosen issuer contract, a wrong issuer or resource, missing or expired expiry, an invalid signature, an unsigned JWT, and an unapproved algorithm. Also verify the documented acceptance of additional audiences under the positive rule. Confirm malformed and unknown grants cannot pass a permission policy. See [verification commands](testing.md).

| Symptom                             | Check                                                                                                                        |
| ----------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| Sign-in fails before redirect       | Exact issuer and discovery, authorization endpoint origin, client registration                                               |
| Blocked browser request             | Provider CORS for the SPA and Nginx CSP for the exact HTTPS identity origins                                                 |
| Callback mismatch or exchange fails | Registered callback including scheme/port, PKCE S256, state, public-client token exchange and one resource request mechanism |
| Protected API returns 401           | Bearer present, actual access token, dedicated audience, issuer, signature, type and time                                    |
| API returns 403                     | Exact claim spelling, all-string array, exact permission values and current assignment                                       |
| Logout appears ineffective          | Local session cleared, discovered end-session endpoint and redirect registration, upstream federation                        |

To add a permission-protected feature, follow the explicit customer and admin guards in [Angular app.routes](../frontends/angular/src/app/app.routes.ts), the `requiresAuth` and `permission` metadata in [Vue Router](../frontends/vue/src/router.ts), or the `RequireAccess` prop in [React App](../frontends/react/src/App.tsx). Add the API operation to its registry and call it from the feature. Keep route and navigation policy separate from HTTP operations. Add a controller method and its `hasAuthority` rule in Spring or a named `RequireClaim` policy and `[Authorize(Policy = "...")]` in .NET.

## Provider recipes

The Auth0 and Authentik examples have local signed-fixture coverage. The other recipes describe provider-specific adaptations. Verify each against the target provider and apply only the changes that its token contract requires.

### Auth0

| Unchanged                                  | .env                                         | SPA source      | API source                               | Prerequisites                                        |
| ------------------------------------------ | -------------------------------------------- | --------------- | ---------------------------------------- | ---------------------------------------------------- |
| Entire baseline for native API permissions | Tenant issuer, public client, API Identifier | Keep `audience` | Set the positive dedicated-audience rule | Enable RBAC and include permissions in the API token |

`customParamsAuthRequest: { audience: config.audience }` and `extraQueryParams: { audience: config.audience }` are already the required settings. If adapting from an RFC 8707 deployment, replace `{ resource: ... }` or `resource: ...` with those existing properties. `{"permissions":["read:customer"]}` works unchanged. Use the namespaced example in step 3 if the tenant sends a literal URL claim instead. Configure `OIDC_ACCESS_TOKEN_CHECK="aud=https://api.example.com"` with your actual API identifier. Auth0 JWT dialects, including RFC 9068, can satisfy the rule when the API audience is reserved for access tokens. Check RS256 and the registered RP return URL, then verify the full matrix and actual logout. [Auth0 RBAC](https://auth0.com/docs/get-started/apis/enable-role-based-access-control-for-apis) · [Auth0 RP logout](https://auth0.com/docs/authenticate/login/logout/log-users-out-of-auth0)

### Authentik

| Unchanged                                             | .env                                                                                                                                                                      | SPA source                                                               | Backend source                     |
| ----------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------ | ---------------------------------- |
| PKCE, native JWT validation, strict permissions array | Dedicated issuer, public client ID as audience, scopes `openid profile email oidc_demo`, and `OIDC_ACCESS_TOKEN_CHECK="azp=demo-spa,uid,scope"` with the actual client ID | Keep the current audience parameter and permission reader for this setup | Keep the configured rule evaluator |

In Authentik 2025.10.2, the access-token serializer adds `azp`, `uid`, and `scope`. Nonce and mapped permissions can be shared by both token kinds. Use the [connection guide](testing-auth0-and-authentik.md#2-authentik) to verify exact values, JSON types, and ID-token rejection. Apply only to a dedicated issuer with controlled grants and mappings that reserve the complete discriminator for access tokens. For scalar `azp` enforcement, configure `azp,azp=demo-spa,uid,scope`. A shared audience alone cannot establish purpose. [Authentik 2025.10.2 token serializer](https://github.com/goauthentik/authentik/blob/version/2025.10.2/authentik/providers/oauth2/id_token.py)

### Amazon Cognito

| Unchanged                                          | .env                                                          | SPA source                                     | API source                                                                      | Prerequisites                                   |
| -------------------------------------------------- | ------------------------------------------------------------- | ---------------------------------------------- | ------------------------------------------------------------------------------- | ----------------------------------------------- |
| Read policies and signature/issuer/lifetime checks | User-pool issuer, public client, resource URI, allowed scopes | `resource`, exact hosted origin, hosted logout | Require `token_use=access` and expected `client_id` in addition to the resource | Managed login with resource-bound access tokens |

Use `OIDC_ISSUER=https://cognito-idp.us-east-1.amazonaws.com/us-east-1_EXAMPLE` and `OIDC_AUDIENCE=https://api.example.com`. Request the required public API scopes by their full identifiers. Apply steps 2 and 5 for the documented hosted domain. `{"token_use":"access","client_id":"example-spa","aud":"https://api.example.com","cognito:groups":["demo-customers"]}` illustrates the distinction between client and resource. Keep `permissions` if the provider-side trigger emits it. Otherwise replace `groups` with `cognito:groups` in step 3, including the corresponding Java and C# claim lookup.

If the provider guarantees a scalar `token_use` and `client_id` and independently binds the JWT to the API, configure `OIDC_ACCESS_TOKEN_CHECK="token_use,token_use=access,client_id,client_id=example-spa"` with the actual client ID. The bare requirements enforce JSON scalar shape. Native audience membership still applies. An access JWT that has the correct `client_id` but lacks the intended API audience is out of scope for this example.

Use a fixed hosted logout URL in place of the standard end-session lookup. In Angular set `destination = url.href` inside the existing `try` and keep its `finally` cleanup. In Vue/React replace the discovery/signout block after `await manager.removeUser()` with the same URL construction and `location.assign(url.href)`. Use `this.config` for the client ID and logout URL in the Angular service.

```ts
const url = trustedEndpoint(
  "https://demo.auth.us-east-1.amazoncognito.com/logout",
);
url.searchParams.set("client_id", config.clientId);
url.searchParams.set("logout_uri", config.logoutUrl);
```

Verify an absent/wrong resource, wrong client and wrong `token_use` each return 401, a correctly bound token without grants returns 403, and hosted logout returns to the registered page. [Resource binding](https://docs.aws.amazon.com/cognito/latest/developerguide/cognito-user-pools-define-resource-servers.html#cognito-user-pools-resource-binding) · [Access token](https://docs.aws.amazon.com/cognito/latest/developerguide/amazon-cognito-user-pools-using-the-access-token.html) · [Logout](https://docs.aws.amazon.com/cognito/latest/developerguide/logout-endpoint.html)

### Keycloak

| Unchanged           | .env                                          | SPA source                                                                                 | API source                                                   | Prerequisites                             |
| ------------------- | --------------------------------------------- | ------------------------------------------------------------------------------------------ | ------------------------------------------------------------ | ----------------------------------------- |
| Permission policies | Realm issuer, public SPA, API mapper audience | Remove Auth0 request parameter with default client scope, or request optional mapper scope | Prefer flat permissions, otherwise map only API client roles | API audience mapper only on access tokens |

Use the [provider-side mapper](configuring-provider-permissions.md#keycloak) for a flat array. For `{"resource_access":{"demo-api":{"roles":["demo-customers"]}}}`, use step 3's same mapping but get the array from the intended API client only. Use the following object guard to read nested claims in TypeScript. Angular's token module includes `asClaims`. Add it to the Vue or React token module if you use this recipe.

```ts
function asClaims(value: unknown): Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : {};
}

const claims = decodeSelected(bearer(user));
const groups = claimStrings(
  asClaims(asClaims(claims.resource_access)["demo-api"]).roles,
);
```

In Spring import `java.util.Map` and replace the initial groups lookup with the following. Keep the two exact mappings and the array gate.

```java
Object roles = jwt.getClaims().get("resource_access") instanceof Map<?, ?> clients
        && clients.get("demo-api") instanceof Map<?, ?> api ? api.get("roles") : null;
if (!(roles instanceof Collection<?> groups)
    || !groups.stream().allMatch(String.class::isInstance)) return granted;
```

In .NET replace the initial lookup in the step 3 transformation. Keep its cleanup and permission additions. The value of `groups` in the conditional body is the API-specific role array.

```csharp
if (payload.RootElement.TryGetProperty("resource_access", out var clients) &&
    clients.ValueKind == JsonValueKind.Object &&
    clients.TryGetProperty("demo-api", out var api) &&
    api.ValueKind == JsonValueKind.Object &&
    api.TryGetProperty("roles", out var groups) &&
    groups.ValueKind == JsonValueKind.Array &&
    groups.EnumerateArray().All(item => item.ValueKind == JsonValueKind.String))
{
    var names = groups.EnumerateArray().Select(item => item.GetString()).ToHashSet(StringComparer.Ordinal);
    if (names.Contains("demo-customers")) identity.AddClaim(new Claim("permissions", "read:customer"));
    if (names.Contains("demo-administrators")) identity.AddClaim(new Claim("permissions", "read:admin-messages"));
}
```

Keep the token validator when the issuer contract and supported header types match. A payload bearer marker does not replace the signed resource audience. Test a role under another client and a realm administrator role independently. [Keycloak token and audience mappers](https://www.keycloak.org/docs/latest/server_admin/)

### Microsoft Entra ID

| Unchanged                                | .env                                                                                    | SPA source                    | API source                                                                     | Prerequisites                                          |
| ---------------------------------------- | --------------------------------------------------------------------------------------- | ----------------------------- | ------------------------------------------------------------------------------ | ------------------------------------------------------ |
| Public client flow and endpoint policies | Tenant-specific v2 issuer, distinct API app ID as aud, scope `api://API-ID/demo.access` | Remove Auth0 request property | Rename flat `roles` when values match and require the approved delegated scope | Dedicated API registration issuing v2 delegated tokens |

A delegated token may have `{"scp":"demo.access","roles":["read:customer"]}`. The app role values are user entitlements in this configuration. If the issuer guarantees the exact single delegated scope string for this API, configure `OIDC_ACCESS_TOKEN_CHECK="scp,scp=demo.access"`. It requires a scalar claim equal to that literal. A token containing multiple space-delimited scopes does not satisfy this rule. For such a deployment, use another issuer-guaranteed discriminator or a separately reviewed authentication-layer extension. Keep the tenant issuer and API registration independent of the SPA and reject tokens for Microsoft Graph. If discovery has split origins, apply step 5. Test app-only and ID JWTs and a missing scope. [Entra access-token claims](https://learn.microsoft.com/en-us/entra/identity-platform/access-token-claims-reference) · [Delegated and application permissions](https://learn.microsoft.com/en-us/troubleshoot/entra/entra-id/app-integration/application-delegated-permission-access-tokens-identity-platform)

### Okta

| Unchanged                                    | .env                                                   | SPA source                                                                                 | API source                                        | Prerequisites                            |
| -------------------------------------------- | ------------------------------------------------------ | ------------------------------------------------------------------------------------------ | ------------------------------------------------- | ---------------------------------------- |
| JWT and API policy when the contract matches | Custom server issuer, API audience and approved scopes | Remove Auth0 parameter if resource is fixed by server; request any conditional claim scope | Use flat permissions or the scoped groups example | Custom authorization server for your API |

Use `https://identity.example.com/oauth2/demo` rather than the org issuer for a custom API. A token with `{"groups":["demo-administrators"]}` requires step 3's explicit mapping on both tiers. With issuer-emitted `permissions`, keep the original converter. Check native token type and real audience and verify both a token for an Okta API and an ID token receive 401. [Okta authorization servers](https://developer.okta.com/docs/concepts/auth-servers/) · [Access token validation](https://developer.okta.com/docs/guides/validate-access-tokens/main/)

### Zitadel

| Unchanged                            | .env                                                                    | SPA source                      | API source                                                                              | Prerequisites                                               |
| ------------------------------------ | ----------------------------------------------------------------------- | ------------------------------- | --------------------------------------------------------------------------------------- | ----------------------------------------------------------- |
| OIDC and action-specific permissions | Set project resource audience, request project audience and role scopes | Remove Auth0 audience parameter | Prefer a flat mapped claim; otherwise restrict nested roles by project and organization | JWT access tokens and dedicated project resource guarantees |

A request can include `urn:zitadel:iam:org:project:id:123:aud` and `urn:zitadel:iam:org:projects:roles`. For a claim such as `{"urn:zitadel:iam:org:project:123:roles":{"demo-customers":{"456":"org.example"}}}`, check the literal claim, role key, and intended organization ID. Use the object guard from the Keycloak example and apply the predicates at the mapping points in step 3. Replace the two role-membership decisions with the corresponding predicate calls. Continue to remove direct permission claims before issuing mapped claims in .NET.

```ts
const claims = decodeSelected(bearer(user));
const project = asClaims(claims["urn:zitadel:iam:org:project:123:roles"]);
const hasGrant = (role: string) =>
  typeof asClaims(project[role])["456"] === "string";
return (
  (permission === "read:customer" && hasGrant("demo-customers")) ||
  (permission === "read:admin-messages" && hasGrant("demo-administrators"))
);
```

In the Spring authority converter from step 3, import `java.util.Map` and `java.util.function.Predicate`.

```java
Object project = jwt.getClaims().get("urn:zitadel:iam:org:project:123:roles");
Predicate<String> hasGrant = role -> project instanceof Map<?, ?> roles
    && roles.get(role) instanceof Map<?, ?> organizations
    && organizations.get("456") instanceof String;
if (hasGrant.test("demo-customers")) granted.add(new SimpleGrantedAuthority("read:customer"));
if (hasGrant.test("demo-administrators")) granted.add(new SimpleGrantedAuthority("read:admin-messages"));
```

```csharp
bool HasGrant(string role) =>
    payload.RootElement.TryGetProperty("urn:zitadel:iam:org:project:123:roles", out var project) &&
    project.ValueKind == JsonValueKind.Object &&
    project.TryGetProperty(role, out var organizations) &&
    organizations.ValueKind == JsonValueKind.Object &&
    organizations.TryGetProperty("456", out var domain) && domain.ValueKind == JsonValueKind.String;
if (HasGrant("demo-customers")) identity.AddClaim(new Claim("permissions", "read:customer"));
if (HasGrant("demo-administrators")) identity.AddClaim(new Claim("permissions", "read:admin-messages"));
```

Keep strict type checking in the application-side map. If ID tokens also contain the requested project audience and can satisfy the API checks, obtain a documented mutually exclusive access-token policy or stop. Test cross-organization roles and all audiences from both actual tokens. [Zitadel roles and project audience](https://zitadel.com/docs/guides/integrate/retrieve-user-roles)

### Duende IdentityServer

| Unchanged                                               | .env                                              | SPA source                                           | API source                                             | Prerequisites                                                    |
| ------------------------------------------------------- | ------------------------------------------------- | ---------------------------------------------------- | ------------------------------------------------------ | ---------------------------------------------------------------- |
| Entire build when the deployed contract already matches | Server issuer, resource, public client, API scope | When using standard resource indicators apply step 2 | Same permission and JWT policy unless issuance differs | JWT access token, dedicated API resource and appropriate license |

If the server accepts the existing `audience` request and emits the same access-token claims, no source changes are needed. For a conventional resource-indicator configuration change Angular to `customParamsAuthRequest: { resource: config.audience }` and Vue/React to `resource: config.audience`, and include the API scope in `OIDC_SCOPES`. A single permission must still serialize as `{"permissions":["read:customer"]}`, not as a scalar. Test the one-permission case and an ID token issued to the SPA. [Duende resource indicators](https://docs.duendesoftware.com/identityserver/fundamentals/resources/isolation/) · [Duende claims](https://docs.duendesoftware.com/identityserver/fundamentals/claims/)
