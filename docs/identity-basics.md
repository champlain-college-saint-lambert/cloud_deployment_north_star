# Identity and access concepts

An identity provider authenticates users and issues tokens that applications can verify. The provider owns the sign-in experience, including options such as passkeys, multifactor authentication, and federation to another identity provider.

## OAuth 2.0 and OpenID Connect

OAuth 2.0 lets a client obtain an **access token** for a resource server. The resource server validates the token and decides what the request may do. A token can be opaque to the client. A JWT is one possible token format.

OpenID Connect (OIDC) adds authentication to OAuth 2.0. With the `openid` scope, the client receives an **ID token** that identifies the user to that client. Provider discovery declares the endpoints and signing keys. Applications can ask the provider's UserInfo endpoint for additional profile claims.

In the [authorization code flow with PKCE](architecture/uml/pkce.svg), the browser first receives a short-lived authorization code. The SPA exchanges the code for tokens and proves it started the request by supplying the verifier that matches the PKCE challenge sent with the authorization request. Request state ties the callback to the browser session. The nonce binds the ID token to that sign-in request.

## Single sign-on and permissions

A provider can use its existing sign-in session when the user opens another application that trusts it. Each application still obtains its own tokens and applies its own access rules.

A **scope** describes requested or granted access. A **role** groups application permissions. A **permission** lets the resource server decide whether a caller can perform a specific operation. Use the API Playground to compare the same request with and without a bearer token. [REST API](rest-api.md)

Adapted from teaching material by Dylan Brassard.
