import { Injectable, signal } from "@angular/core";

@Injectable({ providedIn: "root" })
export class ApplicationErrors {
  readonly failed = signal(false);
}
