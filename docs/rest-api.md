# REST API

The SPA calls the API on its own origin. Endpoints require authentication by default. Public messages, framework information and health checks explicitly allow anonymous requests. Framework routing determines 404 and 405. Spring Security can return 401 before routing an unauthenticated request to an unknown or unsupported protected route. Successful responses with a body use `application/json`. Error responses use Problem Details JSON. Use an OAuth access token in the `Authorization: Bearer <access-token>` header for protected operations. The API validates the token and enforces the permissions below.

| Method | Path                               | Requirement           | Successful response                                                      |
| ------ | ---------------------------------- | --------------------- | ------------------------------------------------------------------------ |
| GET    | `/api/messages/public`             | Anonymous             | `{"text":"This is a public message."}`                                   |
| GET    | `/api/messages/protected`          | Valid access token    | `{"text":"This is a protected message."}`                                |
| GET    | `/api/messages/protected/customer` | `read:customer`       | `{"text":"This is a customer message for user-123."}`                    |
| GET    | `/api/messages/admin`              | `read:admin-messages` | `{"text":"This is an admin message."}`                                   |
| GET    | `/api/info`                        | Anonymous             | `{"framework":"Spring Boot","provider":"https://identity.example.com/"}` |
| GET    | `/api/health`                      | Anonymous             | `{"status":"up"}`                                                        |

Use the route spellings shown in the table. Framework routing can handle capitalization and trailing slashes differently. Each GET route also supports HEAD with the same authorization requirements and status, without a response body. ASP.NET Core reports its own framework name. The `provider` field contains the trusted issuer URI. Health reports that the HTTP process is running. Discovery and key retrieval occur during token validation as needed, so an anonymous health check can succeed while the identity provider is unavailable.

Public GET and HEAD requests return 200 without a bearer or with a valid bearer. Both backends attempt to authenticate a supplied bearer. For an invalid bearer, Spring Security responds with 401 and ASP.NET Core still permits the public request as anonymous. On protected endpoints, missing or invalid credentials produce 401 and an authenticated identity without the required permission receives 403.

The API always validates its configured resource audience and requires the explicit backend `OIDC_ACCESS_TOKEN_CHECK` to pass. Missing or malformed configuration prevents startup. A failed rule produces 401 on protected endpoints. Equal client and audience values are allowed. Additional audiences are permitted by an audience membership rule, so the issuer must ensure ID tokens cannot satisfy the chosen contract. [Provider connection and token-purpose checks](testing-auth0-and-authentik.md)

Errors use `application/problem+json` and the fields `type`, `title`, and `status`. Authentication failures also include `WWW-Authenticate: Bearer`.

```json
{ "type": "about:blank", "title": "Forbidden", "status": 403 }
```

| Code | Meaning                                  |
| ---- | ---------------------------------------- |
| 200  | Operation succeeded                      |
| 401  | Access token missing or invalid          |
| 403  | Required permission missing              |
| 404  | Route not found                          |
| 405  | Method unsupported                       |
| 406  | Requested response format is unavailable |
| 500  | Unexpected server error                  |
