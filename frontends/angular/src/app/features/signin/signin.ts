import { Component, inject, signal } from "@angular/core";
import { ActivatedRoute } from "@angular/router";
import { returnPath } from "../../core/auth/oidc";
import { AuthService } from "../../core/auth/auth";

@Component({
  templateUrl: "./signin.html",
})
export class SignInPage {
  private readonly route = inject(ActivatedRoute);
  private readonly session = inject(AuthService);
  protected readonly pending = signal(false);
  protected readonly failed = signal(false);

  protected async login() {
    this.pending.set(true);
    this.failed.set(false);
    try {
      await this.session.login(
        returnPath(this.route.snapshot.queryParams["return"]),
      );
    } catch {
      this.failed.set(true);
      this.pending.set(false);
    }
  }
}
