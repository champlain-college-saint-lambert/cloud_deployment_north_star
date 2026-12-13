import { JsonPipe } from "@angular/common";
import { Component, computed, inject } from "@angular/core";
import { AuthService } from "../../core/auth/auth";
import { profile, tokenExplanation } from "../../core/auth/token";

@Component({
  imports: [JsonPipe],
  templateUrl: "./profile.html",
})
export class ProfilePage {
  private readonly session = inject(AuthService);
  protected readonly explanation = tokenExplanation;
  protected readonly identity = computed(() => {
    const user = this.session.user();
    return user && profile(user);
  });
  protected readonly hasAccessClaims = computed(
    () => Object.keys(this.identity()?.access ?? {}).length > 0,
  );
}
