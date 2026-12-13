# Deployment and configuration

> **Deploying to Azure?** See the full [Azure + OpenTofu & GitHub Actions Deployment Guide](./azure-opentofu.md) covering the **Development** stack (sized to survive 12 months on Azure for Students), two realistic **Customer Production** profiles (`small-shop` and `security-premium`), client-side encrypted remote state, passwordless Entra ID RBAC, and private ACR CI/CD.

Use Docker Engine with BuildKit and Docker Compose. Copy the root [environment template](../../.env.example), fill the provider settings and required access-token check from the [connection guide](../testing-auth0-and-authentik.md), and start the selected pair.

```sh
cp .env.example .env
# Edit .env before starting the application.
docker compose up --build
```

| Setting                   | Purpose                                                                                                                                                                                                                                 |
| ------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `FRONTEND`                | `angular` (default), `vue`, or `react`.                                                                                                                                                                                                 |
| `BACKEND`                 | `spring-boot` (default) or `aspnet-core`.                                                                                                                                                                                               |
| `APP_PUBLIC_URL`          | Exact SPA origin. Defaults to `http://localhost:3000`. Use HTTPS outside loopback development.                                                                                                                                          |
| `OIDC_ISSUER`             | Exact trusted HTTPS discovery issuer. Keep the issuer's trailing slash if present.                                                                                                                                                      |
| `OIDC_ENDPOINT_ORIGINS`   | Optional space-separated exact HTTPS origins for provider endpoints hosted away from the issuer. Used by the build to generate browser CSP.                                                                                             |
| `OIDC_CLIENT_ID`          | Public SPA client identifier.                                                                                                                                                                                                           |
| `OIDC_AUDIENCE`           | Expected API audience. Equal client and audience values are allowed when supported by a verified issuer contract.                                                                                                                       |
| `OIDC_ACCESS_TOKEN_CHECK` | Required backend-only positive rules for the issuer’s access-token contract. Missing, blank, or malformed rules prevent startup. [Grammar and limits](../adapting-identity-providers.md#4-keep-mutually-exclusive-api-token-validation) |
| `OIDC_SCOPES`             | Space-separated scopes including `openid`. Default is `openid profile email`.                                                                                                                                                           |

Invalid component selections fail image resolution or Dockerfile/context loading. The Compose file passes public frontend values at build time. Issuer, client and audience go to backend containers at runtime, along with the backend-only check. The additional origins configure CSP only. The backend and Nginx share the Compose project network. Only Nginx publishes a port on the host. Compose publishes Nginx port 8080 as host port 3000 on all interfaces. Nginx handles SPA fallback and forwards `/api/` separately. When switching providers, sign out, update `.env` and run `docker compose up --build --force-recreate`. If only the backend purpose check changes, run `docker compose up -d --force-recreate backend`.

## Native development

Use Node.js 24 for the SPA, Java 21 and the Gradle wrapper for Spring, or the pinned .NET SDK. From the repository root, export the values from your trusted, shell-compatible `.env`.

```sh
set -a
. ./.env
set +a
```

Start one backend on port 8080. For Spring Boot, run:

```sh
(cd backends/spring-boot && ./gradlew bootRun)
```

For ASP.NET Core, run:

```sh
(cd backends/aspnet-core && ASPNETCORE_URLS=http://localhost:8080 dotnet run --project src)
```

Run `npm ci && npm run dev` in one frontend directory. The development server proxies API requests to port 8080. The public configuration is validated during the frontend build. The small [build helper](../../frontends/build-config.mjs) supplies the Angular CLI environment file or Vite public variables and validates the issuer and optional endpoint origins before writing Nginx CSP configuration. No client secret belongs in frontend configuration.

## Production HTTPS

Use an existing HTTPS ingress, load balancer, or host reverse proxy. Set `APP_PUBLIC_URL` to the public HTTPS origin and register its exact callback and logout return URLs. Route the entire origin to the Nginx frontend while preserving its CSP and cache-control. For a host proxy, bind port 3000 to loopback by setting the Compose mapping to `127.0.0.1:3000:8080`. For remote ingress, use a private path to the frontend and restrict access to port 3000 to the trusted termination service. Preserve the private backend network.

Verify a deep link, `/api/health`, `/api/info`, login, logout and protected API responses. Use `docker compose ps` and `docker compose logs` for troubleshooting. The SPA stores tokens in session storage for tab-scoped restoration. JavaScript running on that origin can access them. Keep dependencies trusted and token lifetimes short. [Browser OAuth security considerations](https://www.rfc-editor.org/rfc/rfc10017.html#section-5)
