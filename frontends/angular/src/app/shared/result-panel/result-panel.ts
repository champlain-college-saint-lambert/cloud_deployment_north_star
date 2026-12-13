import { JsonPipe } from "@angular/common";
import { Component, input } from "@angular/core";
import { describe, type ApiResult } from "../../core/api/client";

@Component({
  selector: "app-result",
  imports: [JsonPipe],
  templateUrl: "./result-panel.html",
})
export class ResultPanel {
  readonly pending = input(false);
  readonly result = input<ApiResult | null>(null);
  protected readonly explain = describe;
}
