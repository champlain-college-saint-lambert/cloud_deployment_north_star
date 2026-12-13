import { HttpMethod } from "./http-method";
import {
  HttpClient,
  provideHttpClient,
  withInterceptors,
} from "@angular/common/http";
import {
  HttpTestingController,
  provideHttpClientTesting,
} from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
import { Router } from "@angular/router";
import { firstValueFrom } from "rxjs";
import { afterEach, expect, it, vi } from "vitest";
import { PUBLIC_CONFIG } from "../config";
import { oidcProtocolInterceptor } from "../auth/oidc-protocol-interceptor";
import { AuthService } from "../auth/auth";
import { requireAccess } from "../auth/access-guard";
import { ApiService } from "./api";
import { bearerInterceptor } from "./bearer-interceptor";
import { endpoints } from "./endpoints";
import { trustedApi } from "./client";

afterEach(() => TestBed.resetTestingModule());

it("attaches a bearer only to trusted API requests that require it", async () => {
  TestBed.configureTestingModule({
    providers: [
      provideHttpClient(withInterceptors([bearerInterceptor])),
      provideHttpClientTesting(),
      {
        provide: AuthService,
        useValue: { getAccessToken: () => "fixture-token" },
      },
    ],
  });
  const service = TestBed.inject(ApiService);
  const http = TestBed.inject(HttpTestingController);
  const protectedCall = firstValueFrom(service.execute(endpoints.protected));
  const protectedRequest = http.expectOne(endpoints.protected.path);
  expect(protectedRequest.request.headers.get("Authorization")).toBe(
    "Bearer fixture-token",
  );
  expect(protectedRequest.request.redirect).toBe("error");
  protectedRequest.flush('{"text":"Hello"}');
  expect(await protectedCall).toMatchObject({ status: 200, attached: true });

  const omitted = firstValueFrom(service.execute(endpoints.protected, true));
  const anonymous = http.expectOne(endpoints.protected.path);
  expect(anonymous.request.headers.has("Authorization")).toBe(false);
  expect(anonymous.request.redirect).toBe("error");
  anonymous.flush('{"title":"Unauthorized"}', {
    status: 401,
    statusText: "Unauthorized",
  });
  expect(await omitted).toMatchObject({ status: 401, attached: false });

  const publicCall = firstValueFrom(service.execute(endpoints.public));
  const publicRequest = http.expectOne(endpoints.public.path);
  expect(publicRequest.request.headers.has("Authorization")).toBe(false);
  publicRequest.flush('{"text":"Hello"}');
  expect(await publicCall).toMatchObject({
    status: 200,
    body: { text: "Hello" },
  });
  expect(trustedApi("//attacker.example/api/protected")).toBe(false);
  expect(trustedApi("/api/../elsewhere")).toBe(false);
  await expect(
    firstValueFrom(
      service.execute({
        path: "/api/../../elsewhere",
        method: HttpMethod.GET,
        auth: true,
      }),
    ),
  ).rejects.toThrow("Untrusted API destination.");
  http.verify();
});

it("redirects an anonymous user to sign-in while preserving the destination", () => {
  const createUrlTree = vi.fn(() => "sign-in destination");
  TestBed.configureTestingModule({
    providers: [
      { provide: AuthService, useValue: { checkAccess: () => "signin" } },
      { provide: Router, useValue: { createUrlTree } },
    ],
  });
  const guard = requireAccess();
  const routerState = { url: "/customer?view=compact" } as Parameters<
    typeof guard
  >[1];
  TestBed.runInInjectionContext(() =>
    guard({} as Parameters<typeof guard>[0], routerState),
  );
  expect(createUrlTree).toHaveBeenCalledWith(["/signin"], {
    queryParams: { return: "/customer?view=compact" },
  });
});

it("requires an ID token at sign-in but accepts a refresh without one", async () => {
  const issuer = "https://idp.example/";
  const tokenEndpoint = issuer + "token";
  TestBed.configureTestingModule({
    providers: [
      provideHttpClient(withInterceptors([oidcProtocolInterceptor])),
      provideHttpClientTesting(),
      {
        provide: PUBLIC_CONFIG,
        useValue: {
          issuer,
          clientId: "spa",
          publicUrl: "http://localhost:3000",
        },
      },
    ],
  });
  const client = TestBed.inject(HttpClient);
  const http = TestBed.inject(HttpTestingController);
  const body = { access_token: "fixture", expires_in: 300 };
  const signIn = firstValueFrom(
    client.post(tokenEndpoint, "grant_type=authorization_code"),
  );
  const rejected = expect(signIn).rejects.toThrow("Missing ID token.");
  const codeRequest = http.expectOne(tokenEndpoint);
  expect(codeRequest.request.redirect).toBe("error");
  codeRequest.flush(body);
  await rejected;

  const refresh = firstValueFrom(
    client.post(tokenEndpoint, "grant_type=refresh_token"),
  );
  http.expectOne(tokenEndpoint).flush(body);
  expect(await refresh).toEqual(body);
  http.verify();
});
