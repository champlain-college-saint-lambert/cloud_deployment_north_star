import { Component, inject } from "@angular/core";
import { toSignal } from "@angular/core/rxjs-interop";
import { ApiService } from "../../core/api/api";
import { endpoints } from "../../core/api/endpoints";
import { ResultPanel } from "../../shared/result-panel/result-panel";

@Component({
  imports: [ResultPanel],
  templateUrl: "./customer.html",
})
export class CustomerPage {
  private readonly api = inject(ApiService);
  protected readonly customer = endpoints.customer;
  protected readonly publicMessage = endpoints.public;
  protected readonly customerResult = toSignal(this.api.execute(this.customer));
  protected readonly publicResult = toSignal(
    this.api.execute(this.publicMessage),
  );
}
