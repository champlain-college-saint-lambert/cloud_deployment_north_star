import {
  DestroyRef,
  Injectable,
  computed,
  inject,
  signal,
} from "@angular/core";
import {
  OidcSecurityService,
  type LoginResponse,
} from "angular-auth-oidc-client";
import { firstValueFrom, timer, type Subscription } from "rxjs";
import { PUBLIC_CONFIG } from "../config";
import { discover, returnPath } from "./oidc";
import { trustedEndpoint } from "./endpoint-policy";
import { bearer, can, decodeSelected, type SessionUser } from "./token";
import type { Permission } from "./permissions";

type AccessDecision = "allowed" | "signin" | "forbidden";

@Injectable({ providedIn: "root" })
export class AuthService {
  private readonly config = inject(PUBLIC_CONFIG);
  private readonly oidc = inject(OidcSecurityService);
  private readonly current = signal<SessionUser | null>(null);
  private readonly returnKey =
    "oidc-demo:return:" +
    JSON.stringify([this.config.issuer, this.config.clientId]);
  // SDK 22 checks expiry periodically only with silent renewal enabled. This app signs out at expiry.
  private expiration?: Subscription;

  readonly user = computed(() =>
    this.oidc.authenticated().isAuthenticated ? this.current() : null,
  );
  readonly isAuthenticated = computed(() => !!this.getAccessToken());
  readonly restoreFailed = signal(false);
  private readonly expired = signal(0);
  readonly expirations = this.expired.asReadonly();

  constructor() {
    inject(DestroyRef).onDestroy(() => this.expiration?.unsubscribe());
  }

  async restore() {
    if (location.pathname === "/callback") return;
    try {
      const stored = await firstValueFrom(this.oidc.getIdToken());
      if (!stored) return;
      this.accept(
        await firstValueFrom(this.oidc.checkAuth(this.config.publicUrl + "/")),
      );
    } catch {
      this.clear();
      this.restoreFailed.set(true);
    }
  }

  async finish() {
    const destination = returnPath(sessionStorage.getItem(this.returnKey));
    sessionStorage.removeItem(this.returnKey);
    try {
      const parameters = new URL(location.href).searchParams;
      if (!parameters.get("code") || !parameters.get("state"))
        throw new Error("Missing callback parameters.");
      await discover(this.oidc, this.config);
      this.accept(await firstValueFrom(this.oidc.checkAuth(location.href)));
      return destination;
    } catch (error) {
      this.clear();
      throw error;
    }
  }

  async login(path: string) {
    await discover(this.oidc, this.config);
    const authorization = await firstValueFrom(this.oidc.getAuthorizeUrl());
    if (!authorization) throw new Error("Missing authorization endpoint.");
    trustedEndpoint(authorization);
    sessionStorage.setItem(this.returnKey, returnPath(path));
    location.assign(authorization);
  }

  async logout() {
    let destination: string | null = null;
    try {
      // Standard logout. See docs/adapting-identity-providers.md for provider-specific logout.
      if ((await discover(this.oidc, this.config)).endSessionEndpoint) {
        destination = await firstValueFrom(this.oidc.getEndSessionUrl());
        if (destination) trustedEndpoint(destination);
      }
    } finally {
      this.clear();
      sessionStorage.removeItem(this.returnKey);
    }
    if (destination) location.assign(destination);
    return destination !== null;
  }

  getAccessToken() {
    return bearer(this.user());
  }

  hasPermission(permission: Permission) {
    return can(this.user(), permission);
  }

  checkAccess(permission?: Permission): AccessDecision {
    if (!this.getAccessToken()) return "signin";
    return permission && !this.hasPermission(permission)
      ? "forbidden"
      : "allowed";
  }

  private accept(result: LoginResponse) {
    if (!result.isAuthenticated || !result.idToken || !result.accessToken)
      throw new Error("Authentication failed.");
    // The SDK checks UserInfo subject against the ID token before publishing the profile.
    const profile: unknown = result.userData;
    if (
      typeof profile !== "object" ||
      profile === null ||
      Array.isArray(profile)
    )
      throw new Error("Missing user profile.");
    const access = decodeSelected(result.accessToken);
    const expiry =
      typeof access["exp"] === "number" ? access["exp"] * 1000 : NaN;
    if (!Number.isFinite(expiry) || expiry <= Date.now())
      throw new Error("Session expired.");
    this.current.set({
      idToken: result.idToken,
      accessToken: result.accessToken,
      claims: { ...profile },
      expiresAt: expiry,
    });
    this.expiration?.unsubscribe();
    this.expiration = timer(expiry - Date.now()).subscribe(() => {
      this.clear();
      this.expired.update((count) => count + 1);
    });
  }

  private clear() {
    this.current.set(null);
    this.expiration?.unsubscribe();
    this.oidc.logoffLocal();
  }
}
