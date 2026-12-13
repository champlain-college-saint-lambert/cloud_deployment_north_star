# Optional migration to direct role checks

The reference application enforces permissions. This guide describes how to adapt it for direct role checks. Validate the adapted policy and token format in your project before deployment. For token issuance see [configure provider permissions](configuring-provider-permissions.md). For provider-specific claims, audiences and token purpose see [adapt an identity provider](adapting-identity-providers.md).

A role groups capabilities or users, a permission authorizes an action, and an OAuth scope expresses delegated access. For this example, Customer grants `read:customer` and Administrator grants `read:admin-messages`. The grants are independent and a user may have both. Grouping permissions into provider roles and enforcing permissions in the application is a normal RBAC design. Direct role checks are a different enforcement choice within that design.

Permission checks let new roles reuse an existing action without an application release and support least privilege. Consider direct role checks when the client requires them, the provider can only supply suitable role or group claims, or a small project has stable, coarse roles. A provider change alone rarely requires migrating. Check whether the provider can emit the effective permissions, or whether a small explicit mapping preserves a better action model. Direct checks tie the endpoints to role names. Adding a role with existing capabilities may require an application change. Verify which tenant and application owns each role and its meaning. A broad group or an OAuth scope does not inherently grant an application role.

## 1. Verify the access-token role contract

**What and when.** Use a top-level, case-sensitive string array of application roles only when the provider can establish its provenance. The existing signed access token might carry `{"permissions":["read:customer"]}`. The alternative carries `{"roles":["Customer"]}`, or `{"roles":["Customer","Administrator"]}` for both. An issuer may choose a different claim name. Rename only a flat claim with equivalent trusted values. For a nested claim, use the [application-scoped extraction examples](adapting-identity-providers.md#3-read-the-permissions-the-provider-actually-issues) and translate only the two trusted app roles into the two role names. Never grant Administrator because of a global group.

**Verify.** Inspect real access tokens for each assignment, then verify ID token substitution still returns 401. The steps below change authorization only. Keep audience, issuer, signing, lifetime, supported types, the configured `OIDC_ACCESS_TOKEN_CHECK`, trusted endpoint origins, PKCE, SDKs and JOSE as configured. Keep existing endpoint paths, HTTP clients, controllers' business calls and deployment.

## 2. Update the frontends

**What and why.** Read exact role names for route and navigation usability. A missing, scalar or mixed claim grants zero roles. SDK-based sign-in, return-path checks and session restoration continue as before. Make these edits when the API also enforces the corresponding role policy.

**Where and how.** Replace the current `can(user, permission)` extractor with the following in [Angular token.ts](../frontends/angular/src/app/core/auth/token.ts), [Vue token.ts](../frontends/vue/src/auth/token.ts), and [React token.ts](../frontends/react/src/auth/token.ts). Use `SessionUser` in the Angular signature and the existing SDK `User` type in Vue and React.

```ts
export type AppRole = "Customer" | "Administrator";
export function hasRole(user: User | null | undefined, role: AppRole): boolean {
  return claimStrings(decodeSelected(bearer(user)).roles).includes(role);
}
```

Replace the `Permission` object in each SPA's auth-layer `permissions.ts` with an application role vocabulary, or use the `AppRole` union above. Replace the profile's `permissions` projection with the exact known roles checked by `hasRole`, update its label and keep its other SDK profile data. Remove the permission import once unused. In each `api/endpoints.ts` change only the explanatory Playground field from `permission` to `role`; update consumers that display the field. Keep it independent from UI routing.

### Angular

In [AuthService](../frontends/angular/src/app/core/auth/auth.ts), replace `hasPermission` with a role query, and update `checkAccess` to accept the role. Import the `AppRole` and `hasRole` from the extractor above. Keep the service's restoration and expiry behavior.

```ts
hasRole(role: AppRole) {
  return hasRole(this.user(), role);
}

checkAccess(role?: AppRole): AccessDecision {
  if (!this.getAccessToken()) return "signin";
  return role && !this.hasRole(role) ? "forbidden" : "allowed";
}
```

In [access-guard.ts](../frontends/angular/src/app/core/auth/access-guard.ts), change the parameter to `role?: AppRole` and call `auth.checkAccess(role)`. Keep the existing redirect cases. In [app.routes.ts](../frontends/angular/src/app/app.routes.ts), change the two guard calls and retain each component loader.

```ts
// Customer route
canActivate: [requireAccess("Customer")],
// Administrator route
canActivate: [requireAccess("Administrator")],
```

In [shell.ts](../frontends/angular/src/app/layout/shell/shell.ts), use `this.auth.hasRole(requirement)`. Replace the two menu permission values in [navigation.ts](../frontends/angular/src/app/core/navigation.ts) with `"Customer"` and `"Administrator"`. Keep the external templates and the shell's expiry handling.

### Vue

In [session.ts](../frontends/vue/src/auth/session.ts), replace `hasPermission` with `hasRole: (role: AppRole) => hasRole(user.value, role)`. In [router.ts](../frontends/vue/src/router.ts) change `RouteMeta.permission?: Permission` to `role?: AppRole`. Update the session's `checkAccess(role?: AppRole)` to call the role reader. Keep the pre-navigation check and use `session.checkAccess(to.meta.role)`. Retain the feature loaders.

```ts
{
  path: "/customer",
  component: () => import("./features/CustomerPage.vue"),
  meta: { requiresAuth: true, role: "Customer" },
},
{
  path: "/admin",
  component: () => import("./features/AdminPage.vue"),
  meta: { requiresAuth: true, role: "Administrator" },
},
```

In [App.vue](../frontends/vue/src/App.vue), use `session.hasRole` in the menu filter and call `session.checkAccess(route.meta.role)` in the active-route watcher. Change the corresponding entries in [navigation.ts](../frontends/vue/src/navigation.ts).

### React

In [RequireAccess.tsx](../frontends/react/src/auth/RequireAccess.tsx), change `permission?: Permission` to `role?: AppRole`, use `role && !hasRole(user, role)` after the native `useAuth()` checks, and display the required role in the forbidden message. Keep loading, safe sign-in and reactive session handling.

```tsx
<Route path="customer" element={
  <RequireAccess role="Customer"><CustomerPage /></RequireAccess>
} />
<Route path="admin" element={
  <RequireAccess role="Administrator"><AdminPage /></RequireAccess>
} />
```

In [App.tsx](../frontends/react/src/App.tsx), change the two route elements and use `hasRole(user, requirement)` in the header filter. Update [navigation.ts](../frontends/react/src/navigation.ts) to the role names. The feature pages keep their own requests.

**Verify all three.** Open each direct URL while signed out and while the session restores. Check that the return path survives sign-in, and check links and forbidden states for both single-role accounts and the dual-role account. Send the same requests from Playground to ensure the API makes its own decision.

## 3. Update the backends

**What and why.** Replace the two permission policies with role checks. Keep authenticated-only and anonymous rules and the exact same JWT validation. Apply this edit only after confirming that the access-token issuer provides these case-sensitive app roles.

### Spring Boot

In [SecurityConfig.java](../backends/spring-boot/src/main/java/example/oidc/configuration/SecurityConfig.java), change the converter, strict shape gate, and route rules together.

```java
JwtGrantedAuthoritiesConverter roles = new JwtGrantedAuthoritiesConverter();
roles.setAuthoritiesClaimName("roles");
roles.setAuthorityPrefix("ROLE_");
jwtAuthentication.setJwtGrantedAuthoritiesConverter(jwt ->
    jwt.getClaims().get("roles") instanceof Collection<?> values
        && values.stream().allMatch(String.class::isInstance)
            ? roles.convert(jwt) : List.of());

// In authorizeHttpRequests, replace the two hasAuthority calls.
.requestMatchers("/api/messages/protected/customer").hasRole("Customer")
.requestMatchers("/api/messages/admin").hasRole("Administrator")
```

Use `java.util.List` if not already imported. `hasRole("Customer")` expects authority `ROLE_Customer`. Set the prefix in the converter only and use unprefixed provider values. Remove the permission constants class if no longer referenced. Keep [JwtConfiguration](../backends/spring-boot/src/main/java/example/oidc/configuration/JwtConfiguration.java) and its native-backed validators.

### ASP.NET Core

In [Program.cs](../backends/aspnet-core/src/Program.cs), keep `MapInboundClaims = false` and set `RoleClaimType = "roles"` inside the existing `TokenValidationParameters`. Remove just the two named permission policies and leave `builder.Services.AddAuthorization()` and retain the default enforced by `MapControllers().RequireAuthorization()`. In [JwtPolicy.cs](../backends/aspnet-core/src/Configuration/JwtPolicy.cs), use the same raw array shape check and cleanup for `roles` instead of `permissions`. This removes malformed role claims and case aliases before authorization. Native role matching then checks case-sensitive role values.

```csharp
// Customer action
[Authorize(Roles = "Customer")]
// Administrator action
[Authorize(Roles = "Administrator")]
```

Apply each attribute to its respective endpoint in [MessagesController.cs](../backends/aspnet-core/src/PresentationLayer/MessagesController.cs). Keep `[Authorize]` for authenticated-only and `[AllowAnonymous]` for public methods.

## 4. Verify and maintain the new policy

| Session                 | Protected page/API | Customer page/API | Administrator page/API |
| ----------------------- | ------------------ | ----------------- | ---------------------- |
| Anonymous               | Sign in / 401      | Sign in / 401     | Sign in / 401          |
| Authenticated, no roles | Allowed / 200      | Forbidden / 403   | Forbidden / 403        |
| Customer only           | Allowed / 200      | Allowed / 200     | Forbidden / 403        |
| Administrator only      | Allowed / 200      | Forbidden / 403   | Allowed / 200          |
| Both                    | Allowed / 200      | Allowed / 200     | Allowed / 200          |

Public routes remain available for every row. Update the signed and browser tests to cover these roles, wrong case, unknown roles, malformed and missing arrays, and URL navigation during restoration. Keep negative JWT tests including ID-token substitution, wrong resource, expiry, disallowed algorithm and bad signature. A valid token with insufficient authorization gets 403. An absent or invalid bearer receives 401 on a protected endpoint.

For another protected page call the adapted `requireAccess(role)` guard in Angular, a `requiresAuth/role` route in Vue or a `RequireAccess role` in React and decide its navigation visibility. Add a controller method and a matching `hasRole` rule in Spring or an `[Authorize(Roles = "...")]` attribute in .NET. Add test users with and without that grant. The browser does not enforce API security. Reissue tokens after assignment changes and confirm the new claims. Self-contained JWTs issued before an assignment change may remain valid until expiry.
