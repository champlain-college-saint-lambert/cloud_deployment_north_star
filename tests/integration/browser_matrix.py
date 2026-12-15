"""Exercise the production SPAs through Nginx and the native backend binaries."""
from __future__ import annotations

import base64
import contextlib
import hashlib
import http.client
import os
import secrets
import subprocess
import tempfile
import time
from pathlib import Path
from http.cookies import SimpleCookie
from urllib.parse import parse_qs, urlencode, urlsplit

from rest_matrix import PROVIDERS, OTHER_KEY, ROOT, SIGNING_KEYS, SPA, IdentityFixture, available_port, backend, companion, identity, token


class BrowserIdentityFixture(IdentityFixture):
    def end_headers(self):
        origin = self.headers.get("Origin")
        if origin and origin == self.server.spa_origin:
            self.send_header("Access-Control-Allow-Origin", origin)
            self.send_header("Access-Control-Allow-Headers", "authorization,content-type")
            self.send_header("Access-Control-Allow-Methods", "GET,POST,OPTIONS")
        super().end_headers()

    def do_OPTIONS(self):
        self.send_response(204)
        self.end_headers()

    def do_GET(self):
        url = urlsplit(self.path)
        if url.path in {"/authorize", "/end"}:
            parameters = {key: values[0] for key, values in parse_qs(url.query).items()}
            if url.path == "/authorize":
                return self.authorize(parameters)
            assert parameters.get("id_token_hint")
            destination = parameters["post_logout_redirect_uri"]
            assert destination == self.server.spa_origin + "/"
            return self.redirect(destination)
        if url.path == "/userinfo":
            assert self.headers["Authorization"].startswith("Bearer ")
            return self.send_json(200, {"sub": "demo-subject", "name": "Fixture Presenter"})
        if url.path.endswith(".well-known/openid-configuration"):
            provider = self.server.provider
            endpoint = self.server.endpoint_origin
            auth = endpoint.replace("https:", "http:", 1) if self.server.insecure_authorization else endpoint
            return self.send_json(200, {
                "issuer": (self.server.issuer_origin + provider.issuer_path
                           if not self.server.mismatched_issuer else endpoint + "/wrong-issuer"),
                "jwks_uri": endpoint + "/jwks",
                "token_endpoint": endpoint + "/token",
                "authorization_endpoint": auth + "/authorize",
                "userinfo_endpoint": endpoint + "/userinfo",
                "end_session_endpoint": endpoint + "/end",
                "response_types_supported": ["code"],
                "subject_types_supported": ["public"],
                "id_token_signing_alg_values_supported": list(SIGNING_KEYS),
                "token_endpoint_auth_methods_supported": ["none"],
                "code_challenge_methods_supported": ["S256"],
            })
        super().do_GET()

    def authorize(self, parameters):
        assert parameters["code_challenge_method"] == "S256"
        assert parameters["client_id"] == SPA
        assert parameters["nonce"]
        assert parameters["redirect_uri"] == self.server.spa_origin + "/callback"
        assert parameters["audience"] == self.server.provider.audience
        cookies = SimpleCookie(self.headers.get("Cookie", ""))
        scenario = cookies["oidc_test"].value if "oidc_test" in cookies else "valid"
        code = secrets.token_hex(20)
        self.server.codes[code] = (parameters, scenario)
        state = "incorrect-state" if scenario == "state" else parameters["state"]
        self.redirect(parameters["redirect_uri"] + "?" + urlencode({"code": code, "state": state}))

    def redirect(self, destination):
        self.send_response(302)
        self.send_header("Location", destination)
        self.end_headers()

    def do_POST(self):
        if self.path == "/unexpected":
            self.server.received_redirect = True
            self.send_json(400, {"error": "unexpected_request"})
            return
        form = parse_qs(self.read_body())
        code = form["code"][0]
        entry = self.server.codes.get(code)
        if entry is None:
            return self.send_json(400, {"error": "invalid_grant"})
        parameters, scenario = entry
        verifier = form["code_verifier"][0].encode()
        challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier).digest()).decode().rstrip("=")
        assert challenge == parameters["code_challenge"]
        assert form["redirect_uri"] == [parameters["redirect_uri"]]
        assert form["grant_type"] == ["authorization_code"]
        if scenario == "token-redirect":
            self.send_response(307)
            self.send_header("Location", self.server.unapproved_origin + "/unexpected")
            self.end_headers()
            return
        self.server.codes.pop(code, None)
        provider = self.server.provider
        claims = {"nonce": parameters["nonce"]}
        claims.update({
            "issuer": {"iss": "https://wrong.example/"},
            "audience": {"aud": "wrong-client"},
            "party": {"aud": [SPA, "another-client"], "azp": "another-client"},
            "expired": {"exp": int(time.time()) - 600},
            "short-id": {"exp": int(time.time()) + 30},
            "not_before": {"nbf": int(time.time()) + 600},
            "nonce": {"nonce": "wrong-nonce"},
            "userinfo-mismatch": {"sub": "other-user"},
        }.get(scenario, {}))
        permissions = {
            "ordinary": [],
            "admin-only": ["read:admin-messages"],
            "administrator": ["read:customer", "read:admin-messages"],
        }.get(scenario, ["read:customer"])
        response = {
            "access_token": token(self.server.issuer_origin, provider, permissions),
            "token_type": "Bearer",
            "expires_in": 300,
            "scope": parameters["scope"],
        }
        if scenario != "missing":
            signer = {"signer": OTHER_KEY} if scenario == "signature" else {}
            algorithm = {"algorithm": "PS256", "unsigned": "none"}.get(scenario, "RS256")
            if scenario in SIGNING_KEYS:
                algorithm = scenario
            response["id_token"] = token(self.server.issuer_origin, provider, kind="id", algorithm=algorithm, **signer, **claims)
        self.send_json(200, response)



def chromium_pin(certificate):
    public_key = subprocess.check_output(["openssl", "x509", "-in", str(certificate), "-pubkey", "-noout"])
    der = subprocess.run(["openssl", "pkey", "-pubin", "-outform", "der"], input=public_key, check=True,
                         capture_output=True).stdout
    return base64.b64encode(hashlib.sha256(der).digest()).decode()


def build_frontend(app):
    subprocess.run(["npm", "run", "build"], cwd=ROOT / f"frontends/{app}", check=True,
                   stdout=subprocess.DEVNULL)


@contextlib.contextmanager
def nginx(app, backend_port, fixture):
    with tempfile.TemporaryDirectory(prefix="oidc-proxy-") as directory:
        work = Path(directory)
        origin = fixture.spa_origin
        frontend_port = urlsplit(origin).port
        dist = ROOT / f"frontends/{app}/dist"
        if app == "angular":
            dist /= "demo/browser"
        assert (dist / "index.html").is_file(), f"Build {app} first."

        provider = fixture.provider
        render_env = dict(
            os.environ,
            RENDER_ONLY="1",
            NGINX_TEMPLATE=str(ROOT / f"frontends/{app}/nginx.conf"),
            RUNTIME_CONFIG_DIR=str(work),
            NGINX_RESOLVER="127.0.0.11",
            APP_PUBLIC_URL=origin,
            OIDC_ISSUER=fixture.issuer_origin + provider.issuer_path,
            OIDC_CLIENT_ID=SPA,
            OIDC_AUDIENCE=provider.audience,
            OIDC_ENDPOINT_ORIGINS=fixture.endpoint_origin,
        )
        subprocess.run(["sh", str(ROOT / "frontends/docker-entrypoint.sh")], env=render_env, check=True)

        # Substitute native process paths and the loopback address for Docker DNS and mounts.
        configuration = (work / "nginx.conf").read_text()
        replacements = {
            "/tmp/": str(work) + "/",
            "/etc/nginx/mime.types": os.getenv("NGINX_MIME_TYPES", "/etc/nginx/mime.types"),
            "server backend:8080 resolve;": f"server 127.0.0.1:{backend_port};",
            "listen 8080": f"listen 127.0.0.1:{frontend_port}",
            "/usr/share/nginx/html": str(dist),
            "worker_processes auto": "worker_processes 1",
        }
        for original, substitute in replacements.items():
            configuration = configuration.replace(original, substitute)
        config_file = work / "nginx.conf"
        config_file.write_text(configuration)
        command = [os.getenv("NGINX_BIN", "nginx"), "-p", str(work), "-c", str(config_file),
                   "-e", "stderr", "-g", "daemon off;"]
        with subprocess.Popen(command) as proxy:
            try:
                for _ in range(50):
                    if proxy.poll() is not None:
                        raise RuntimeError("Nginx exited during startup.")
                    try:
                        with contextlib.closing(http.client.HTTPConnection("127.0.0.1", frontend_port, timeout=2)) as client:
                            client.request("GET", "/api/health")
                            if client.getresponse().status == 200:
                                break
                    except OSError:
                        pass
                    time.sleep(0.05)
                else:
                    raise RuntimeError("Nginx could not reach the backend.")
                yield origin
            finally:
                if proxy.poll() is None:
                    proxy.terminate()
                    proxy.wait(timeout=10)


def run(provider):
    with identity(BrowserIdentityFixture) as (fixture, certificate, trust), \
            companion(fixture, BrowserIdentityFixture) as split, \
            companion(fixture, BrowserIdentityFixture) as unapproved:
        pin = chromium_pin(certificate)
        apps = ("angular", "vue", "react")
        issuer = f"https://localhost:{fixture.server_port}"
        origin = f"http://localhost:{available_port()}"
        script = ROOT / "tests/integration/browser/smoke.mjs"
        endpoint = f"https://localhost:{split.server_port}"
        codes = {}
        unapproved.spa_origin = origin
        unapproved.received_redirect = False
        for server in (fixture, split):
            server.provider = provider
            server.issuer_origin = issuer
            server.endpoint_origin = endpoint
            server.spa_origin = origin
            server.insecure_authorization = False
            server.mismatched_issuer = False
            server.codes = codes
            server.unapproved_origin = f"https://localhost:{unapproved.server_port}"
        for framework in ("Spring Boot", "ASP.NET Core"):
            with backend(framework, provider, fixture, certificate, trust) as (backend_port, _):
                for app in apps:
                    with nginx(app, backend_port, fixture):
                        arguments = ["node", str(script), origin, pin, f"{issuer},{endpoint}", app]
                        subprocess.run(arguments + (["--negative"] if framework == "Spring Boot" else []), check=True)
                        if framework == "Spring Boot":
                            for attribute in ("insecure_authorization", "mismatched_issuer"):
                                setattr(fixture, attribute, True)
                                try:
                                    subprocess.run(arguments + ["--invalid-discovery"], check=True)
                                finally:
                                    setattr(fixture, attribute, False)
                        assert not unapproved.received_redirect, "Token request reached the unapproved origin"
                        print(f"PASS {provider.name} / {app} / {framework}", flush=True)


if __name__ == "__main__":
    for app in ("angular", "vue", "react"):
        build_frontend(app)
    for provider in PROVIDERS:
        run(provider)
