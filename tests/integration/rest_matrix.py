"""Run the same HTTP assertions against both backends and both explicit token-purpose contracts.

The HTTPS fixture is only a test dependency. Each application starts with its normal
resource-server configuration and verifies discovery, JWKS and signed tokens over TLS.
"""
from __future__ import annotations

import contextlib
from base64 import b64encode
import http.client
import json
import os
import socket
import ssl
import subprocess
import tempfile
import threading
import time
import unittest
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import jwt
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec, rsa

ROOT = Path(__file__).resolve().parents[2]
SPA = "fixture-spa"
KEY = rsa.generate_private_key(public_exponent=65537, key_size=2048)
OTHER_KEY = rsa.generate_private_key(public_exponent=65537, key_size=2048)
SIGNING_KEYS = {
    **dict.fromkeys(("RS256", "RS384", "RS512", "PS256", "PS384", "PS512"), KEY),
    "ES256": ec.generate_private_key(ec.SECP256R1()),
    "ES384": ec.generate_private_key(ec.SECP384R1()),
}
JWKS = {"keys": [
    dict(jwt.get_algorithm_by_name(name).to_jwk(key.public_key(), as_dict=True),
         kid=f"fixture-{name}", use="sig", alg=name)
    for name, key in SIGNING_KEYS.items()
]}


@dataclass(frozen=True)
class Provider:
    name: str
    issuer_path: str
    audience: str
    purpose_rules: str

AUTH0 = Provider("Auth0-style fixture", "/", "https://oidc-demo-api", "aud=https://oidc-demo-api")
AUTHENTIK = Provider("Authentik-style fixture", "/application/o/demo/", SPA, f"azp={SPA},uid,scope")
PROVIDERS = (AUTH0, AUTHENTIK)

class IdentityFixture(BaseHTTPRequestHandler):
    def log_message(self, *_args):
        pass

    @property
    def origin(self):
        return f"https://localhost:{self.server.server_port}"

    def send_json(self, status, body):
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps(body).encode())

    def do_GET(self):
        if self.path == "/malicious":
            self.server.token_key_url_requested = True
            return self.send_json(200, JWKS)
        if self.path == "/jwks":
            self.server.jwks_requested = True
            if getattr(self.server, "redirect_jwks", False):
                self.send_response(302)
                self.send_header("Location", self.server.redirect_jwks)
                self.end_headers()
                return
            return self.send_json(200, getattr(self.server, "jwks", JWKS))
        if self.path == "/good-jwks":
            self.server.redirect_received = True
            return self.send_json(200, JWKS)
        for provider in PROVIDERS:
            discovery = provider.issuer_path.rstrip("/") + "/.well-known/openid-configuration"
            if self.path in (discovery, "/redirected-discovery"):
                redirect = getattr(self.server, "redirect_discovery", None)
                if self.path == discovery and redirect:
                    self.send_response(302)
                    self.send_header("Location", redirect)
                    self.end_headers()
                    return
                if getattr(self.server, "bad_discovery", False):
                    return self.send_json(200, [])
                return self.send_json(200, {
                    "issuer": getattr(self.server, "discovery_issuer", self.origin + provider.issuer_path),
                    "jwks_uri": getattr(self.server, "jwks_origin", self.origin) + "/jwks",
                    "token_endpoint": self.origin + "/token",
                    "authorization_endpoint": self.origin + "/authorize",
                    "response_types_supported": ["code"],
                    "subject_types_supported": ["public"],
                    "id_token_signing_alg_values_supported": list(SIGNING_KEYS),
                    "token_endpoint_auth_methods_supported": ["none"],
                    "code_challenge_methods_supported": ["S256"],
                })
        self.send_json(404, {})

    def read_body(self):
        if self.headers.get("Transfer-Encoding") != "chunked":
            return self.rfile.read(int(self.headers.get("Content-Length", "0"))).decode()
        chunks = []
        while size := int(self.rfile.readline().split(b";", 1)[0], 16):
            chunks.append(self.rfile.read(size))
            self.rfile.readline()
        self.rfile.readline()
        return b"".join(chunks).decode()


def checked(*args):
    subprocess.run(args, check=True, capture_output=True)


@contextlib.contextmanager
def identity(handler=IdentityFixture):
    with tempfile.TemporaryDirectory(prefix="oidc-fixture-") as temp:
        directory = Path(temp)
        certificate, key, trust_store = (directory / name for name in ("tls.crt", "tls.key", "trust.p12"))
        checked("openssl", "req", "-x509", "-nodes", "-newkey", "rsa:2048", "-days", "1",
                "-subj", "/CN=localhost", "-addext", "subjectAltName=DNS:localhost",
                "-keyout", str(key), "-out", str(certificate))
        checked("keytool", "-importcert", "-noprompt", "-alias", "fixture", "-file", str(certificate),
                "-keystore", str(trust_store), "-storetype", "PKCS12", "-storepass", "changeit")
        tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        tls.load_cert_chain(certificate, key)
        with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
            server.socket = tls.wrap_socket(server.socket, server_side=True)
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                yield server, certificate, trust_store
            finally:
                server.shutdown()
                thread.join()


@contextlib.contextmanager
def companion(fixture, handler, *, https=True):
    with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
        if https:
            server.socket = fixture.socket.context.wrap_socket(server.socket, server_side=True)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield server
        finally:
            server.shutdown()
            thread.join()


def available_port():
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


def call(port, path, token=None, *, verb="GET",
         accept="application/json, application/problem+json"):
    headers = {"Accept": accept}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    with contextlib.closing(http.client.HTTPConnection("127.0.0.1", port, timeout=10)) as client:
        client.request(verb, "/api/" + path, headers=headers)
        response = client.getresponse()
        content = response.read()
        return response.status, json.loads(content) if content else None, dict(response.headers)


@contextlib.contextmanager
def backend(framework, provider, server, cert, trust, *, invalid=None, **settings):
    port = available_port()
    origin = f"https://localhost:{server.server_port}"
    env = dict(os.environ, SERVER_PORT=str(port), ASPNETCORE_URLS=f"http://127.0.0.1:{port}",
               SSL_CERT_FILE=str(cert), Logging__LogLevel__Default="Warning", OIDC_ISSUER=origin + provider.issuer_path,
               OIDC_AUDIENCE=provider.audience, OIDC_CLIENT_ID=SPA,
               OIDC_ACCESS_TOKEN_CHECK=provider.purpose_rules)
    for key, value in settings.items():
        if value is None:
            env.pop(key, None)
        else:
            env[key] = value
    working_directory = ROOT
    if framework == "Spring Boot":
        command = ["java", f"-Djavax.net.ssl.trustStore={trust}", "-Djavax.net.ssl.trustStorePassword=changeit",
                   "-jar", str(ROOT / "backends/spring-boot/build/libs/oidc-demo-1.0.0.jar")]
    else:
        working_directory = ROOT / "backends/aspnet-core/src/bin/Release/net10.0"
        command = ["dotnet", "OidcDemo.dll"]
    with tempfile.TemporaryFile() as logs, subprocess.Popen(command, cwd=working_directory, env=env, stdout=logs, stderr=subprocess.STDOUT) as app:
        try:
            if invalid:
                if app.wait(timeout=15) == 0:
                    raise AssertionError("Backend accepted invalid settings.")
                logs.seek(0)
                if invalid not in logs.read().decode(errors="replace"):
                    raise AssertionError("Backend failed for a different reason.")
                yield
                return
            for _ in range(150):
                if app.poll() is not None:
                    raise RuntimeError("Backend exited during startup.")
                try:
                    if call(port, "health")[0] == 200:
                        break
                except OSError:
                    time.sleep(0.1)
            else:
                raise RuntimeError("Backend did not become healthy.")
            yield port, origin
        except BaseException:
            logs.seek(0)
            print(logs.read().decode(errors="replace"))
            raise
        finally:
            if app.poll() is None:
                app.terminate()
                try:
                    app.wait(timeout=12)
                except subprocess.TimeoutExpired:
                    app.kill()


def token(origin, provider, permissions=(), kind="access", signer=None, algorithm="RS256", key_url=None, duplicate=None, kid=None, **overrides):
    now = int(time.time())
    claims = {
        "iss": origin + provider.issuer_path, "aud": provider.audience, "sub": "demo-subject",
        "iat": now, "exp": now + 300,
    }
    if permissions is not None:
        claims["permissions"] = list(permissions) if isinstance(permissions, tuple) else permissions
    typ = overrides.pop("typ", "JWT")
    header = {"kid": kid or f"fixture-{algorithm}", "typ": typ}
    if key_url:
        header.update(jku=key_url, x5u=key_url)
    if kind == "id":
        claims["aud"] = SPA
    elif provider is AUTHENTIK:
        claims.update(azp=SPA, uid="access-fixture", scope="openid custom_permissions")
    claims.update({key: value for key, value in overrides.items() if value is not None})
    for key, value in overrides.items():
        if value is None:
            claims.pop(key, None)
    key = signer or SIGNING_KEYS.get(algorithm) or ""
    if duplicate:
        name, value = duplicate
        payload = json.dumps(claims)[:-1] + ", " + json.dumps(name) + ": " + json.dumps(value) + "}"
        return jwt.api_jws.encode(payload.encode(), key, algorithm=algorithm, headers=header)
    return jwt.encode(claims, key, algorithm=algorithm, headers=header)


def with_jwt_type(credential, value):
    # PyJWT's encoder omits falsey typ values. Keep the exact header JSON for parser tests.
    header, payload, _ = credential.split(".")
    fields = json.loads(jwt.utils.base64url_decode(header))
    fields["typ"] = value
    signed = jwt.utils.base64url_encode(json.dumps(fields).encode()) + b"." + payload.encode()
    algorithm = jwt.algorithms.get_default_algorithms()["RS256"]
    key = algorithm.prepare_key(SIGNING_KEYS["RS256"])
    return (signed + b"." + jwt.utils.base64url_encode(algorithm.sign(signed, key))).decode()


class RestMatrix(unittest.TestCase):
    def assert_response(self, response, status, expected=None):
        code, body, headers = response
        self.assertEqual(code, status, response)
        headers = {name.lower(): value for name, value in headers.items()}
        if expected is not None:
            self.assertEqual(body, expected)
        if status >= 400:
            self.assertIn("application/problem+json", headers.get("content-type", ""))
            self.assertEqual(set(body), {"type", "title", "status"})
            self.assertEqual(body["status"], status)
            self.assertEqual(body["type"], "about:blank")
        if status == 401:
            self.assertEqual(headers.get("www-authenticate"), "Bearer")

    def test_both_backends_and_access_contract(self):
        with identity() as (fixture, certificate, trust):
            for framework in ("Spring Boot", "ASP.NET Core"):
                for provider in PROVIDERS:
                    with self.subTest(framework=framework, provider=provider.name):
                        fixture.jwks_requested = False
                        with backend(framework, provider, fixture, certificate, trust) as (port, origin):
                            self.assert_response(call(port, "messages/public"), 200)
                            self.assertFalse(fixture.jwks_requested)
                            self.assert_response(call(port, "messages/public", token(origin, provider)), 200)
                            self.assertTrue(fixture.jwks_requested)
                            self.exercise(port, origin, framework, provider)
                            print(f"PASS {framework} / {provider.name}", flush=True)

    def test_signing_certificate_lifetime_and_renewal(self):
        def signing_jwk(kid, key=KEY, validity=None):
            jwk = dict(jwt.get_algorithm_by_name("RS256").to_jwk(key.public_key(), as_dict=True),
                       kid=kid, use="sig", alg="RS256")
            if validity is not None:
                now = datetime.now(timezone.utc)
                subject = x509.Name([x509.NameAttribute(x509.NameOID.COMMON_NAME, kid)])
                certificate = (x509.CertificateBuilder()
                               .subject_name(subject).issuer_name(subject).public_key(key.public_key())
                               .serial_number(x509.random_serial_number())
                               .not_valid_before(now + timedelta(seconds=validity[0]))
                               .not_valid_after(now + timedelta(seconds=validity[1]))
                               .sign(key, hashes.SHA256()))
                jwk["x5c"] = [b64encode(certificate.public_bytes(serialization.Encoding.DER)).decode()]
            return jwk

        with identity() as (fixture, certificate, trust):
            for framework in ("Spring Boot", "ASP.NET Core"):
                with self.subTest(framework=framework), backend(
                    framework, AUTH0, fixture, certificate, trust
                ) as (port, origin):
                    cases = (
                        ("valid", (-300, 300), 200),
                        ("expired-within-skew", (-300, -5), 200),
                        ("future-within-skew", (20, 300), 200),
                        ("expired", (-300, -60), 401),
                        ("future", (60, 300), 401),
                        ("plain", None, 200),
                    )
                    fixture.jwks = {"keys": [signing_jwk(kid, validity=dates) for kid, dates, _ in cases]}
                    path = "messages/protected"
                    for kid, _, status in cases:
                        with self.subTest(kid=kid):
                            self.assert_response(call(port, path, token(origin, AUTH0, kid=kid)), status)
                    self.assert_response(call(port, path, token(origin, AUTH0, signer=OTHER_KEY, kid="valid")), 401)

                    # Publish a new certificate with the same key and kid, then trigger the normal refresh
                    # with a different signing key. IdentityModel may complete that refresh asynchronously.
                    fixture.jwks = {"keys": [signing_jwk("expired", validity=(-300, 300)),
                                             signing_jwk("rotation-trigger", OTHER_KEY)]}
                    rotated = token(origin, AUTH0, signer=OTHER_KEY, kid="rotation-trigger")
                    for _ in range(20):
                        response = call(port, path, rotated)
                        if response[0] == 200:
                            break
                        self.assert_response(response, 401)
                        time.sleep(0.25)
                    self.assert_response(response, 200)
                    self.assert_response(call(port, path, token(origin, AUTH0, kid="expired")), 200)

    def test_shared_audience_purpose_claims(self):
        with identity() as (fixture, certificate, trust):
            for framework in ("Spring Boot", "ASP.NET Core"):
                with self.subTest(framework=framework), backend(
                    framework, AUTHENTIK, fixture, certificate, trust
                ) as (port, origin):
                    path = "messages/protected/customer"
                    grants = ["read:customer"]
                    for overrides in (
                        {"scope": "arbitrary"},
                        {"azp": [SPA, "additional"]},
                        {"aud": [SPA, "additional"]},
                    ):
                        self.assert_response(call(port, path, token(origin, AUTHENTIK, grants, **overrides)), 200)
                    self.assert_response(
                        call(port, path, token(origin, AUTHENTIK, grants, kind="id", nonce="fixture")),
                        401,
                    )
                    for claim, invalid_values in (
                        ("azp", (None, "", "different-client", ["other"], [SPA, 1], [SPA, " "], 1, True)),
                        ("uid", (None, "", " \t", ["valid"], 1, {})),
                        ("scope", (None, "", " \t", ["openid"], 1, {})),
                    ):
                        for value in invalid_values:
                            with self.subTest(claim=claim, value=value):
                                credential = token(origin, AUTHENTIK, grants, **{claim: value})
                                self.assert_response(call(port, path, credential), 401)
                    for claim, value in (("azp", SPA), ("uid", "other-id"), ("scope", "other-scope")):
                        credential = token(origin, AUTHENTIK, grants, duplicate=(claim, value))
                        self.assert_response(call(port, path, credential), 401)

                strict = f"azp,azp={SPA},uid,scope"
                with self.subTest(framework=framework, policy=strict), backend(
                    framework, AUTHENTIK, fixture, certificate, trust, OIDC_ACCESS_TOKEN_CHECK=strict
                ) as (port, origin):
                    for party, status in ((SPA, 200), ([SPA], 401)):
                        self.assert_response(call(port, path, token(origin, AUTHENTIK, grants, azp=party)), status)

    def test_only_explicit_purpose_contract_applies(self):
        # The fixture stands for an issuer that reserves the marker for API access tokens.
        rule = f"token_kind=api-access,aud={AUTH0.audience},aud=userinfo,roles=customer,roles=admin"
        with identity() as (fixture, certificate, trust):
            for framework in ("Spring Boot", "ASP.NET Core"):
                with self.subTest(framework=framework), backend(
                    framework, AUTH0, fixture, certificate, trust, OIDC_ACCESS_TOKEN_CHECK=rule
                ) as (port, origin):
                    path = "messages/protected"
                    claims = {"token_kind": "api-access",
                              "aud": ["userinfo", AUTH0.audience, SPA], "roles": ["admin", "customer"]}
                    self.assert_response(call(port, path, token(origin, AUTH0, **claims)), 200)
                    for key, value in (
                        ("token_kind", "api"), ("token_kind", None),
                        ("aud", AUTH0.audience), ("aud", ["userinfo"]),
                        ("aud", [AUTH0.audience, "userinfo", 1]),
                        ("roles", "admin"), ("roles", ["admin"]),
                        ("roles", ["customer", ["admin"]]),
                    ):
                        credential = token(origin, AUTH0, **(claims | {key: value}))
                        self.assert_response(call(port, path, credential), 401)
                    self.assert_response(
                        call(port, path, token(origin, AUTH0, **claims, duplicate=("token_kind", "api-access"))),
                        401,
                    )

    def test_discovery_origin_and_issuer(self):
        with identity() as (fixture, certificate, trust), companion(fixture, IdentityFixture) as keys, \
                companion(fixture, IdentityFixture, https=False) as insecure:
            issuer = f"https://localhost:{fixture.server_port}"
            key_origin = f"https://localhost:{keys.server_port}"
            fixture.jwks_origin = key_origin
            for framework in ("Spring Boot", "ASP.NET Core"):
                with backend(framework, AUTH0, fixture, certificate, trust) as (port, origin):
                    self.assert_response(call(port, "messages/protected", token(origin, AUTH0)), 200)
                    self.assert_response(call(port, "messages/protected",
                                              token(origin, AUTH0, key_url=key_origin + "/malicious")), 200)
                    self.assert_response(call(port, "messages/protected",
                                              token(origin, AUTH0, signer=OTHER_KEY,
                                                    key_url=key_origin + "/malicious")), 401)
                self.assertFalse(getattr(keys, "token_key_url_requested", False))
                fixture.jwks_origin = f"http://localhost:{insecure.server_port}"
                with backend(framework, AUTH0, fixture, certificate, trust) as (port, origin):
                    self.assert_response(call(port, "messages/protected", token(origin, AUTH0)), 401)
                self.assertFalse(getattr(insecure, "jwks_requested", False))
                fixture.jwks_origin = issuer
                fixture.discovery_issuer = issuer + "/other/"
                try:
                    with backend(framework, AUTH0, fixture, certificate, trust) as (port, origin):
                        self.assert_response(call(port, "messages/protected", token(origin, AUTH0)), 401)
                finally:
                    del fixture.discovery_issuer
                    fixture.jwks_origin = key_origin

    def test_jwks_redirects_require_https(self):
        with identity() as (fixture, certificate, trust), \
                companion(fixture, IdentityFixture, https=False) as insecure:
            for framework in ("Spring Boot", "ASP.NET Core"):
                fixture.redirect_jwks = f"https://localhost:{fixture.server_port}/good-jwks"
                with backend(framework, AUTH0, fixture, certificate, trust) as (port, origin):
                    self.assert_response(call(port, "messages/protected", token(origin, AUTH0)), 200)
                fixture.redirect_jwks = f"http://localhost:{insecure.server_port}/good-jwks"
                with backend(framework, AUTH0, fixture, certificate, trust) as (port, origin):
                    self.assert_response(call(port, "messages/protected", token(origin, AUTH0)), 401)
                self.assertFalse(getattr(insecure, "redirect_received", False))

    def test_discovery_redirect_cannot_downgrade_to_http(self):
        with identity() as (fixture, certificate, trust), \
                companion(fixture, IdentityFixture, https=False) as insecure:
            fixture.redirect_discovery = f"http://localhost:{insecure.server_port}/good-jwks"
            for framework in ("Spring Boot", "ASP.NET Core"):
                with backend(framework, AUTH0, fixture, certificate, trust) as (port, origin):
                    self.assert_response(call(port, "messages/protected", token(origin, AUTH0)), 401)
                self.assertFalse(getattr(insecure, "redirect_received", False))

    def test_redirected_discovery_must_bind_the_issuer(self):
        with identity() as (fixture, certificate, trust):
            issuer = f"https://localhost:{fixture.server_port}"
            fixture.redirect_discovery = issuer + "/redirected-discovery"
            for framework in ("Spring Boot", "ASP.NET Core"):
                fixture.discovery_issuer = issuer + "/"
                with backend(framework, AUTH0, fixture, certificate, trust) as (port, origin):
                    self.assert_response(call(port, "messages/protected", token(origin, AUTH0)), 200)
                fixture.discovery_issuer = issuer + "/wrong"
                with backend(framework, AUTH0, fixture, certificate, trust) as (port, origin):
                    self.assert_response(call(port, "messages/protected", token(origin, AUTH0)), 401)

    def test_discovery_and_keys_fail_closed(self):
        with identity() as (fixture, certificate, trust):
            for framework in ("Spring Boot", "ASP.NET Core"):
                fixture.bad_discovery = True
                with backend(framework, AUTH0, fixture, certificate, trust) as (port, origin):
                    self.assert_response(call(port, "health"), 200)
                    self.assert_response(call(port, "messages/protected", token(origin, AUTH0)), 401)
                fixture.bad_discovery = False
                fixture.jwks_origin = f"https://localhost:{fixture.server_port}/unavailable"
                with backend(framework, AUTH0, fixture, certificate, trust) as (port, origin):
                    self.assert_response(call(port, "messages/protected", token(origin, AUTH0)), 401)
                del fixture.jwks_origin

    def test_invalid_trust_configuration_prevents_startup(self):
        with identity() as (fixture, certificate, trust):
            for framework in ("Spring Boot", "ASP.NET Core"):
                for key, value in (
                    ("OIDC_ISSUER", "http://issuer.example/"),
                    ("OIDC_CLIENT_ID", ""),
                    ("OIDC_AUDIENCE", ""),
                ):
                    with self.subTest(framework=framework, key=key, value=value):
                        with backend(framework, AUTH0, fixture, certificate, trust, invalid="OIDC_", **{key: value}):
                            pass

    def test_invalid_purpose_configuration_prevents_startup(self):
        with identity() as (fixture, certificate, trust):
            for framework in ("Spring Boot", "ASP.NET Core"):
                for provider in PROVIDERS:
                    for rules in (None, "", "  ", "aud!=spa", " x , x "):
                        with self.subTest(framework=framework, provider=provider.name, rules=rules):
                            with backend(framework, provider, fixture, certificate, trust,
                                         invalid="OIDC_ACCESS_TOKEN_CHECK", OIDC_ACCESS_TOKEN_CHECK=rules):
                                pass

    def exercise(self, port, origin, framework, provider):
        get = lambda path, bearer=None: call(port, path, bearer)
        self.assert_response(get("info"), 200, {"framework": framework, "provider": origin + provider.issuer_path})
        self.assert_response(get("health"), 200, {"status": "up"})
        self.assert_response(get("messages/public"), 200, {"text": "This is a public message."})
        ordinary = token(origin, provider)
        invalid_public_status = 401 if framework == "Spring Boot" else 200
        for path in ("health", "info", "messages/public"):
            self.assert_response(get(path, ordinary), 200)
            self.assert_response(get(path, "invalid-bearer"), invalid_public_status)
            for bearer, status in ((None, 200), (ordinary, 200), ("invalid-bearer", invalid_public_status)):
                self.assertEqual(call(port, path, bearer, verb="HEAD")[0], status)
        self.assert_response(get("missing"), 401 if framework == "Spring Boot" else 404)
        self.assert_response(get("missing", ordinary), 404)
        self.assert_response(call(port, "messages/public", accept="text/plain"), 406)
        wrong_method = call(port, "messages/public", ordinary, verb="PUT")
        self.assert_response(wrong_method, 405)
        methods = next(value for key, value in wrong_method[2].items() if key.lower() == "allow")
        self.assertEqual({method.strip() for method in methods.split(",")}, {"GET", "HEAD"})
        self.assertEqual(call(port, "messages/protected", verb="HEAD")[0], 401)
        self.assert_response(call(port, "messages/protected", ordinary, verb="PUT"), 405)
        customer = "messages/protected/customer"
        protected = "messages/protected"
        admin = "messages/admin"
        for path in (protected, customer, admin):
            self.assert_response(get(path), 401)

        self.assert_response(get(protected, ordinary), 200, {"text": "This is a protected message."})
        for credential in (
            "malformed", token(origin, provider, signer=OTHER_KEY), token(origin, provider, exp=10),
            token(origin, provider, algorithm="PS256"), token(origin, provider, algorithm="none"),
            token(origin, provider, aud="other-resource"), token(origin, provider, iss="https://other.invalid/"),
            token(origin, provider, nbf=int(time.time()) + 300),
            token(origin, provider, kind="id", permissions=["read:customer", "read:admin-messages"]),
        ):
            self.assert_response(get(protected, credential), 401)
        for overrides in ({"exp": None}, {"sub": None}, {"sub": ""}, {"typ": "id+jwt"}):
            self.assert_response(get(protected, token(origin, provider, **overrides)), 401)
        self.assert_response(get(protected, token(origin, provider, typ="at+jwt", client_id=SPA, jti="example")), 200)
        self.assert_response(get(protected, token(origin, provider, typ="application/at+jwt")), 200)
        self.assert_response(get(protected, token(origin, provider, typ=None)), 200)
        for value in ("", " ", " JWT", 7, True, ["JWT"], {"type": "JWT"}):
            self.assert_response(get(protected, with_jwt_type(ordinary, value)), 401)
        # Nimbus treats JSON null as absent and compares type names case-insensitively.
        # ASP.NET Core preserves its exact case and absent-only policy.
        for value in (None, "jwt", "AT+JWT", "APPLICATION/AT+JWT"):
            self.assert_response(
                get(protected, with_jwt_type(ordinary, value)), 200 if framework == "Spring Boot" else 401
            )
        self.assert_response(
            get(protected, token(origin, provider, aud=[provider.audience, origin + "/userinfo"])),
            200,
        )
        if provider is AUTH0:
            # A synthetic ID token for both SPA and API satisfies the audience-only rule.
            # Real issuers using this rule must reserve the API audience for access tokens.
            self.assert_response(get(protected, token(origin, provider, kind="id",
                                                     aud=[SPA, provider.audience], nonce="fixture")), 200)
            for audience in ([provider.audience, None], [provider.audience, ""], [provider.audience, {}]):
                self.assert_response(get(protected, token(origin, provider, aud=audience)), 401)
            self.assert_response(
                get(protected, token(origin, provider, duplicate=("aud", provider.audience))), 401
            )
        for overrides in (
            {"permissions": None}, {"permissions": "read:customer"}, {"permissions": ["read:customer", 1]},
            {"permissions": {"value": "read:customer"}}, {"permissions": ["READ:CUSTOMER"]},
            {"permissions": [], "Permissions": ["read:customer"]},
            {"scope": "read:customer", "groups": ["Administrators"]},
        ):
            credential = token(origin, provider, **overrides)
            self.assert_response(get(protected, credential), 200)
            self.assert_response(get(customer, credential), 403)
        only_admin = token(origin, provider, ["read:admin-messages"])
        self.assert_response(get(customer, only_admin), 403)
        self.assert_response(get(admin, only_admin), 200)
        self.assert_response(get(admin, ordinary), 403)
        for_customer = token(origin, provider, ["read:customer", "unknown"])
        self.assert_response(get(customer, for_customer), 200, {"text": "This is a customer message for demo-subject."})
        self.assert_response(get(admin, for_customer), 403)
        administrator = token(origin, provider, ["read:customer", "read:admin-messages"])
        self.assert_response(get(admin, administrator), 200, {"text": "This is an admin message."})
        self.assert_response(get(customer, administrator), 200)


if __name__ == "__main__":
    unittest.main()
