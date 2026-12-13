import {
  Component,
  DestroyRef,
  computed,
  inject,
  input,
  signal,
} from "@angular/core";
import { takeUntilDestroyed } from "@angular/core/rxjs-interop";
import { finalize } from "rxjs";
import { ApiService } from "../../core/api/api";
import type { Endpoint } from "../../core/api/endpoints";
import type { ApiResult } from "../../core/api/client";
import { AuthService } from "../../core/auth/auth";
import { ResultPanel } from "../result-panel/result-panel";

@Component({
  selector: "app-request",
  imports: [ResultPanel],
  templateUrl: "./request-card.html",
})
export class RequestCard {
  readonly endpoint = input.required<Endpoint>();
  readonly omit = input(false);
  private readonly api = inject(ApiService);
  private readonly session = inject(AuthService);
  private readonly destroy = inject(DestroyRef);
  protected readonly pending = signal(false);
  protected readonly result = signal<ApiResult | null>(null);
  protected readonly willAttach = computed(
    () =>
      this.endpoint().auth && !this.omit() && !!this.session.getAccessToken(),
  );

  protected execute() {
    if (this.pending()) return;
    this.pending.set(true);
    this.api
      .execute(this.endpoint(), this.omit())
      .pipe(
        takeUntilDestroyed(this.destroy),
        finalize(() => this.pending.set(false)),
      )
      .subscribe((result) => this.result.set(result));
  }
}
