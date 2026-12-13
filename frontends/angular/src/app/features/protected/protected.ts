import { Component, inject } from "@angular/core";
import { toSignal } from "@angular/core/rxjs-interop";
import { ApiService } from "../../core/api/api";
import { endpoints } from "../../core/api/endpoints";
import { ResultPanel } from "../../shared/result-panel/result-panel";

@Component({
  imports: [ResultPanel],
  templateUrl: "./protected.html",
})
export class ProtectedPage {
  protected readonly endpoint = endpoints.protected;
  protected readonly result = toSignal(
    inject(ApiService).execute(this.endpoint),
  );
}
