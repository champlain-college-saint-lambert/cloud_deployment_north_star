# Verification

```sh
for app in angular vue react; do
  (cd "frontends/$app" && npm ci && npm run format:check && npm run lint && npm run typecheck && npm run build && npm test) || exit
done
node --test frontends/build-config.test.mjs
(cd backends/spring-boot && ./gradlew build --warning-mode all)
(
  cd backends/aspnet-core &&
    dotnet restore tests --locked-mode &&
    dotnet format src --verify-no-changes --no-restore &&
    dotnet format tests --verify-no-changes --no-restore &&
    dotnet test tests --no-restore -c Release
)

python3 -m venv /tmp/oidc-reference-test
/tmp/oidc-reference-test/bin/pip install -r tests/integration/requirements.txt
/tmp/oidc-reference-test/bin/python tests/integration/rest_matrix.py
```

The signed REST fixture uses real TLS discovery endpoints and JWT signatures against the compiled backends. It exercises split HTTPS JWKS origins without backend allowlisting, exact discovery issuer, valid HTTPS redirects, and issuer binding after a metadata redirect. An HTTP listener confirms that plaintext JWKS URLs and HTTPS-to-HTTP redirects for discovery or JWKS receive no request. Malformed discovery and unavailable keys leave anonymous health checks available and give protected callers 401. JWT header URLs are ignored. It tests ordinary JWTs without RFC 9068 fields, accepted RFC 9068-shaped tokens, malformed JOSE type headers, missing and expired expiry, wrong issuer/audience/signature, unsigned and unapproved algorithms, ID-token substitution, rule shape and duplicates, malformed permission arrays, and independent permission grants. The Auth0-style positive audience rule deliberately accepts an otherwise valid synthetic token with both SPA and API audiences.

Both backends also exercise valid, expired, and not-yet-valid signing certificates from the trusted JWKS. The fixture checks the 30-second tolerance, plain JWKs, and invalid signatures. It renews an expired certificate under the same key and `kid` and verifies that the normal signing-key refresh picks up the replacement.

Public GET and HEAD requests are exercised with no bearer, a valid bearer, and an invalid bearer. The invalid bearer produces 401 in Spring Security and permits anonymous access in ASP.NET Core. See the [REST contract](rest-api.md).

Install native Nginx and Chromium to run the browser suite against all six compiled pairs. The fixture checks request binding using S256, callback parameters and ID-token rejection, API behavior with or without a bearer, direct route entry, permission navigation, restoration and logout. Browser trust is pinned to the fixture certificate. The issuer and protocol endpoints run on separate HTTPS origins listed in the browser CSP. A third TLS origin checks that the browser does not forward a token-exchange POST after an unapproved redirect.

```sh
(cd tests/integration/browser && npm ci && npx playwright install --with-deps chromium)
/tmp/oidc-reference-test/bin/python tests/integration/browser_matrix.py
```

The browser suite also verifies the bearer and HTTP response for both Customer requests, and checks an open page at access-token expiry. Angular redirects even from a public page. Vue and React keep the public page available.

Both Python suites run the Auth0-style and Authentik-style fixtures against the same builds. They supply `OIDC_ACCESS_TOKEN_CHECK` explicitly for each test backend and require no source edits or real provider credentials. The browser suite covers 12 pairings. The REST suite also runs with no rule, a malformed rule, an alternate valid fixture rule and the stricter scalar-plus-equality check. See the [connection guide](testing-auth0-and-authentik.md) for the real issuer requirements.

Use `NGINX_BIN` and `NGINX_MIME_TYPES` if Nginx is installed outside the standard paths. To verify Compose configuration only, append `--config-only` to each invocation below. Full mode builds and runs the two containers and checks the SPA and REST proxy.

```sh
for frontend in angular vue react; do
  for backend in spring-boot aspnet-core; do
    tests/integration/compose-smoke.sh "$frontend" "$backend" || exit
  done
done
```

For live verification, configure a test tenant, verify its token claims, and work through the access matrix. Check endpoint origins, token purpose, audience binding, and logout behavior for each provider configuration you plan to deploy. [Connection guide](testing-auth0-and-authentik.md) · [Access matrix](adapting-identity-providers.md#6-rebuild-and-verify)
