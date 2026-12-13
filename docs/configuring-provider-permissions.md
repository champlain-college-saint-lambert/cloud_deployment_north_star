# Configure an identity provider to issue permissions

Define two actions for this API. Assign either, both or neither through your provider's existing administrative controls. This project never writes to the provider. Use its console or authorized configuration tooling for the steps below. For changes in the SPA or resource server, see [adapt an identity provider](adapting-identity-providers.md). If the client requires direct role checks, see [the optional role migration](using-role-based-authorization.md).

| Bundle assignment | Effective API access-token claim                        |
| ----------------- | ------------------------------------------------------- |
| None              | Claim omitted or `"permissions":[]`                     |
| Customer          | `"permissions":["read:customer"]`                       |
| Administrator     | `"permissions":["read:admin-messages"]`                 |
| Both              | `"permissions":["read:customer","read:admin-messages"]` |
| Manager only      | `"permissions":["read:admin-messages"]`                 |

Define the permissions once, then assign roles/groups to users. The effective list is the deduplicated union of those assignments. Administrator does not inherit Customer. Manager can reuse the Administrator bundle's existing action without an application release. Limit grants to this API and tenant. Audit default roles and broad group rules before testing. The target claim is a top-level JSON array of strings on the **API access token**. It is unnecessary in the ID token or UserInfo. Requesting an OAuth scope expresses delegated access and must never on its own create a user entitlement.

| Provider  | Catalog and bundle                                  | Assignment                         | Access-token issuance                   | Prerequisites                                                                                                                                     |
| --------- | --------------------------------------------------- | ---------------------------------- | --------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| Auth0     | Native API permissions and roles                    | User roles                         | Native API RBAC and permissions dialect | Custom API and enabled RBAC. Exact array supported.                                                                                               |
| Authentik | Explicit permission mapping from application groups | Group members                      | Python OAuth scope mapping              | Verify claim inclusion for the installed version. The shared-audience recipe requires a dedicated issuer and an access-token-only claim contract. |
| Keycloak  | API-client roles and composites                     | User or group role mappings        | Client-role mapper                      | API-specific client and audience mapper. Exact array supported.                                                                                   |
| Cognito   | App-specific groups and explicit Lambda mapping     | User pool group members            | Pre-token generation V2 trigger         | Essentials/Plus or eligible legacy pool. Exact array can be emitted. Verify resource-bound issuance and configure token-purpose rules.            |
| Entra ID  | App roles and security groups                       | Enterprise application assignments | Native `roles` claim                    | P1/P2 for group assignment. Requires claim rename and delegated-token checks.                                                                     |
| Okta      | API-specific group bundles                          | Group memberships                  | Custom authorization server group claim | API Access Management in production. Use application mapping unless your deployment issues the exact claim.                                       |
| Zitadel   | Project roles combined by assignments               | Project authorizations             | Project claim or token Action           | JWT access tokens and appropriate Actions support. Confirm resource and purpose separately.                                                       |
| Duende    | API resource and identity-store role claims         | Identity user roles                | Profile service                         | Version-compatible Identity/IdentityServer integration and applicable license. Verify exact array serialization.                                  |

The Auth0 and Authentik rule configurations have automated coverage using local signed fixtures. The recipes also describe adaptations for other providers. Verify token issuance and rejection of ID tokens against your deployment. [Connection guide](testing-auth0-and-authentik.md) Verify array shape separately from audience and token-purpose guarantees. Code samples in this guide belong to the IdP configuration, never to the deployed SPA or API.

## Auth0

1. In **Applications → APIs**, register a custom API with identifier `https://api.example.com` and signing algorithm RS256. Open its **Permissions** tab and add `read:customer` and `read:admin-messages`.
2. In the API **Settings**, enable RBAC and **Add Permissions in the Access Token**. This selects an authorization JWT dialect, for example `access_token_authz` or `rfc9068_profile_authz`. Confirm the dialect actually includes `permissions`. RBAC intersects requested scopes with a user's grants for the `scope` claim. The permissions inclusion setting emits effective API permissions separately. [Auth0 RBAC and token dialects](https://auth0.com/docs/get-started/apis/enable-role-based-access-control-for-apis)
3. In **User Management → Roles**, create Customer and Administrator. On each role's **Permissions** tab, add the corresponding permission from the custom API. In **User Management → Users**, assign one ordinary user neither role, assign separate users one role each, and assign a fourth user both. [Auth0 roles](https://auth0.com/docs/manage-users/access-control/rbac)
4. Register a public SPA and allow the exact callback `http://localhost:3000/callback`, web origin and post-logout URL `http://localhost:3000/`. Set the tenant issuer, public client identifier and API Identifier in `.env`. The [Auth0 application recipe](adapting-identity-providers.md#auth0) already sends `audience`. Use the ordinary OIDC scopes. Follow the [connection guide](testing-auth0-and-authentik.md#131-authorize-the-spa-to-access-the-api-required) to configure the user-delegated client grant for both permissions. [SPA quickstart](https://auth0.com/docs/quickstart/spa)
5. For the Administrator account expect `{"permissions":["read:admin-messages"]}`. Check audience and issuer in the **access token**, then verify Customer access is forbidden for the Administrator-only account and ID-token substitution receives 401.

## Authentik

1. Create a dedicated **OAuth2/OpenID Provider** and attach it to an application. Set public client, exact redirects and an RSA signing key. Use the application's per-provider discovery issuer.
2. Under **Directory → Groups**, create `oidc-demo-customers` and `oidc-demo-administrators`. Create ordinary, Customer, Administrator and dual-grant test users using direct memberships. Define the two permission values in an **OAuth2 Scope Mapping** under **Customization → Property Mappings**. Name its scope `oidc_demo`. [OAuth provider](https://docs.goauthentik.io/add-secure-apps/providers/oauth2/) · [Property mappings](https://docs.goauthentik.io/add-secure-apps/providers/property-mappings/)

```python
grants = {
    "oidc-demo-customers": "read:customer",
    "oidc-demo-administrators": "read:admin-messages",
}

return {"permissions": sorted({permission for group, permission in grants.items()
                               if ak_is_group_member(request.user, name=group)})}
```

3. Add the mapping to the provider's scopes and request `openid profile email oidc_demo`. Current property mapping documentation describes **Include claims in ID token** as controlling inclusion in both JWTs. Confirm the exact semantics in the deployed release. Token preview and UserInfo are insufficient evidence. [Application-side Authentik recipe](adapting-identity-providers.md#authentik)
4. Inspect a real code-exchange access token for `{"permissions":["read:customer"]}`. Also inspect its ID token and all audiences. A stock shared-client-audience contract does not establish dedicated API binding. Use the [shared-audience rules](testing-auth0-and-authentik.md#2-authentik) only after establishing the dedicated issuer, API trust boundary and exclusive access-token claim guarantees. Verify 401 with a signed ID token using the same audience.

## Keycloak

1. Create a separate API client `demo-api` and a public SPA client with standard code flow and exact redirect origins. Under the API client's **Roles**, define two client roles with the exact permission values.
2. Create composite roles Customer and Administrator and associate the respective API client roles through **Associated roles**. Assign composites under **Users → Role mapping**, directly or through application-specific groups. Give ordinary users no matching role, each single-grant user one composite and a dual-grant user both.
3. In the SPA's dedicated **Client scopes** or an assigned client scope, add a **User Client Role** protocol mapper limited to the API client. Use token claim name `permissions`, JSON type String, **Multivalued** enabled, and **Add to access token** enabled. Disable its ID-token output. Check the scope permits the intended effective API roles, without mapping realm admin roles or other clients. Add an **Audience** mapper on the same access token, using a dedicated custom API URI where appropriate. Do not add that audience mapper to ID tokens. [Keycloak server administration, role and audience mappers](https://www.keycloak.org/docs/latest/server_admin/)
4. If the scope is assigned by default, remove the Auth0 audience parameter. If optional, add its name to `OIDC_SCOPES`. Set `OIDC_AUDIENCE` to the mapper's value. [Application-side Keycloak recipe](adapting-identity-providers.md#keycloak)
5. Expect `{"permissions":["read:customer","read:admin-messages"]}` for a dual-grant user. Verify composite expansion, unrelated role exclusion, and the API audience's absence in the ID token. If using the default nested `resource_access` claim instead, apply the explicit application mapping.

## Amazon Cognito

1. In the user pool, configure managed login, a public app client for the code flow, and an OAuth **Resource server** with identifier `https://api.example.com`. Define and allow any required API scopes, for example `https://api.example.com/demo.access`. Those scopes constrain delegated API access and do not choose a user's permission bundle. [Cognito resource servers and binding](https://docs.aws.amazon.com/cognito/latest/developerguide/cognito-user-pools-define-resource-servers.html)
2. Under pool **Groups**, create `demo-customers` and `demo-administrators`. Assign test users neither, each group separately, and both. Use the group-to-permission table below in a **Pre token generation** Lambda. Select event `V2_0` for user access-token customization. Essentials and Plus support it. Check AWS's eligible legacy Lite exception and your account settings. V1 cannot issue this claim in the access token. [Pre-token generation event versions](https://docs.aws.amazon.com/cognito/latest/developerguide/user-pool-lambda-pre-token-generation.html)

```js
export const handler = async (event) => {
  if (event.callerContext.clientId !== "example-public-client") return event;
  const groups = new Set(
    event.request.groupConfiguration?.groupsToOverride ?? [],
  );
  const permissions = [];
  if (groups.has("demo-customers")) permissions.push("read:customer");
  if (groups.has("demo-administrators"))
    permissions.push("read:admin-messages");
  event.response.claimsAndScopeOverrideDetails = {
    accessTokenGeneration: { claimsToAddOrOverride: { permissions } },
  };
  return event;
};
```

3. Request the dedicated resource URI through `resource`, plus the intended scopes. Add the hosted HTTPS origin to the browser CSP via `OIDC_ENDPOINT_ORIGINS` and configure hosted logout as in the [Cognito code recipe](adapting-identity-providers.md#amazon-cognito).
4. Expect `{"token_use":"access","aud":"https://api.example.com","permissions":["read:customer"]}` for Customer. Verify the client ID and resource binding separately. Test failure when the resource indicator is absent or the token purpose is ID. If the feature is unavailable, use the documented `cognito:groups` array with the explicit mapping and supported token-purpose validation in the code recipe.

## Microsoft Entra ID

1. Under **App registrations**, create a separate API registration and a public SPA registration. On the API select **Expose an API**, configure `api://API-ID` and add the delegated `demo.access` scope. In **API permissions** for the SPA, select that delegated permission and obtain the required consent. Configure the API for v2 tokens and use only the intended tenant.
2. Under the API's **App roles**, create roles with permitted member type **Users/Groups** and values `read:customer` and `read:admin-messages`. Define two application-specific security groups as bundles. In **Enterprise applications → [API application] → Users and groups**, assign each group its corresponding app role, or assign direct users if group assignments are unavailable. Check group assignment licensing and use direct group membership. Add a test user to neither, each, and both groups. If assignment is required for sign-in, use a separate grantless role or adjust the test app's access assignment policy so the ordinary user can obtain a token without a read grant. [Entra app roles](https://learn.microsoft.com/en-us/entra/identity-platform/howto-add-app-roles-in-apps) · [Group assignment](https://learn.microsoft.com/en-us/entra/identity/enterprise-apps/assign-user-or-group-access-portal)
3. Use a tenant-specific issuer, API application ID for the v2 token audience and the delegated scope in `.env`. Remove the Auth0 request option and follow the [Entra delegated-token adaptation](adapting-identity-providers.md#microsoft-entra-id).
4. Expect `{"scp":"demo.access","roles":["read:customer"]}`. The native role values already express the permission catalog. Use the narrow claim rename instead of assuming a custom permissions claim exists in your edition. Check the API rejects app-only and ID tokens. The delegated scope permits client delegation and does not grant the Customer action.

## Okta

1. Under **Security → API → Authorization Servers**, create or select a **custom** server for this API, set its dedicated audience, configure appropriate access policy/rules for the SPA, and add the API scope if used. Use the custom issuer `https://identity.example.com/oauth2/demo`. The org authorization server issues tokens for Okta APIs. API Access Management is required for custom servers in production. [Okta authorization servers](https://developer.okta.com/docs/concepts/auth-servers/)
2. Under **Directory → Groups**, create `demo-customers` and `demo-administrators` as the two application bundles and assign sample users neither, each or both. Define their action associations explicitly in the application mapping. Avoid unfiltered groups or group rules that include every authenticated user.
3. Under the custom server's **Claims**, add claim `groups`, include in **Access Token**, choose group filtering and an anchored match for exactly the two demo groups, such as `^demo-(customers|administrators)$`. This emits group names, and the checked application mapping produces effective permissions. Scope-specific claim inclusion requires that the client requests that scope. An OAuth access policy controls token issuance, independently of membership. [Okta group claims and filtering](https://developer.okta.com/docs/guides/customize-tokens-groups-claim/main/)
4. Remove the Auth0 request option if the server selects its fixed resource without it. Request the configured scope as needed. Expect `{"groups":["demo-administrators"]}`, then verify the [explicit mapping](adapting-identity-providers.md#okta), discard unrelated groups, and reject tokens from the org issuer.

## Zitadel

1. Create a project for the intended API, configure the SPA for Authorization Code + PKCE, and choose JWT access tokens. Under the project's **Roles**, define `demo-customers` and `demo-administrators`. Their effective permission values are the two explicit mappings below.
2. Under **Authorizations**, grant the intended human users access to that project with either role, both roles, or neither role where the project's access settings permit login without grants. Choose the intended organization. Treat a multiple-role assignment as a bundle for this exercise. It requires no claim of native composite roles.
3. On deployments supporting legacy **Actions v1**, add this Action in the **Complement Token** flow and attach it to **Pre Access Token Creation**. Verify these flow/trigger and grant APIs on the installed release. Actions v2 uses a different execution model. This example is for v1 only. [Zitadel role and Action examples](https://zitadel.com/docs/guides/integrate/retrieve-user-roles) · [Actions v1 grant properties](https://zitadel.com/docs/apis/actions/objects#user-grant-list)

```js
function demoPermissions(ctx, api) {
  const grants = ctx.v1.user.grants;
  const permissions = new Set();
  for (const grant of grants?.grants ?? []) {
    if (
      grant.state !== 1 ||
      grant.projectId !== "123" ||
      grant.userGrantResourceOwner !== "456"
    )
      continue;
    if (grant.roles.includes("demo-customers"))
      permissions.add("read:customer");
    if (grant.roles.includes("demo-administrators"))
      permissions.add("read:admin-messages");
  }
  api.v1.claims.setClaim("permissions", Array.from(permissions));
}
```

4. Request the project audience and relevant application role scope using the [Zitadel code recipe](adapting-identity-providers.md#zitadel). If the deployed API cannot emit the exact unprefixed claim, or the v1 grant context does not expose the verified organization ID, use the documented project role claim and the explicit project/organization mapping in that recipe. For example `{"urn:zitadel:iam:org:project:123:roles":{"demo-customers":{"456":"org.example"}}}`.
5. Inspect actual access and ID tokens. Reject wrong organization/project and stop if the issuer's tokens fail the mutually exclusive audience and purpose rules.

## Duende IdentityServer

1. In the authorization server configuration register an `ApiScope("demo.access")` and an `ApiResource("https://api.example.com")` with that scope. Add the required user claim type to the resource. Register the public SPA for code flow, PKCE, no client secret, and the required identity/API scopes. Select JWT access tokens. [Duende API resources](https://docs.duendesoftware.com/identityserver/fundamentals/resources/api-resources/)
2. With ASP.NET Core Identity, seed Customer and Administrator through `RoleManager`. Add a `permissions` role claim to each role with its corresponding value. Assign users through `UserManager.AddToRoleAsync` to neither role, one role each, and both. Use the authorization server's normal administrative tools. The framework does not prescribe an admin console.
3. In a supported `IProfileService.GetProfileDataAsync(ProfileDataRequestContext context)` implementation, read only the effective permission grants from your trusted identity store. For example, in a service already injected with `UserManager<IdentityUser> users` and `RoleManager<IdentityRole> roles`, use this block for API claim issuance. Keep the framework's existing subject checks, `IsActiveAsync` and standard identity-claim issuance. Register the implementation via `AddProfileService<T>()`. Check the appropriate Duende license for production. [Duende profile service](https://docs.duendesoftware.com/identityserver/reference/v8/services/profile-service/) · [License](https://docs.duendesoftware.com/identityserver/)

```csharp
if (context.Caller == IdentityServerConstants.ProfileDataCallers.ClaimsProviderAccessToken &&
    context.RequestedClaimTypes.Contains("permissions"))
{
    var user = await users.GetUserAsync(context.Subject);
    if (user is not null)
    {
        var permissions = new HashSet<string>(StringComparer.Ordinal);
        foreach (var name in await users.GetRolesAsync(user))
        {
            var role = await roles.FindByNameAsync(name);
            if (role is null) continue;
            foreach (var claim in await roles.GetClaimsAsync(role))
                if (claim.Type == "permissions" &&
                    claim.Value is "read:customer" or "read:admin-messages")
                    permissions.Add(claim.Value);
        }
        context.IssuedClaims.Add(new Claim("permissions",
            System.Text.Json.JsonSerializer.Serialize(permissions), "JSON_ARRAY"));
    }
}
```

4. Set the issuer, client and dedicated resource URI. Use `demo.access` and the standard resource indicator if required by the server. [Duende application recipe](adapting-identity-providers.md#duende-identityserver)
5. Check the serialized JWT for one permission as well as two. Repeated claims can serialize differently for single values. Confirm `{"permissions":["read:customer"]}` and that the claim is issued in the intended access token. Verify ID token and wrong resource return 401.

## Verify a configuration

Obtain newly issued tokens and [inspect them locally](adapting-identity-providers.md#1-select-the-deployment-and-inspect-what-it-issues). Check the issuer, permission array, expiration, resource and mutually exclusive token-purpose policy. Test ordinary, each single-grant user, both, and a user with unrelated groups. Confirm an anonymous call gets 401 on protected routes, a valid token without grants gets 403 on permission-protected routes, and correct permissions get 200. Test a wrong resource and the ID token against a protected API. Both must receive 401. Repeat in the API Playground and by opening direct frontend routes. Backend enforcement is authoritative.

After revoking or reassigning a role, reauthenticate or obtain a fresh access token and confirm the new claim. A self-contained JWT issued before the change can remain valid until expiry unless the deployment applies revocation. Use short token lifetimes and test both the old and new token under your deployment's policy.
