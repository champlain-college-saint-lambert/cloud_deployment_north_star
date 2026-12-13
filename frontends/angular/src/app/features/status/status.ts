import { Component, inject } from "@angular/core";
import { ActivatedRoute } from "@angular/router";

@Component({ templateUrl: "./status.html" })
export class StatusPage {
  protected readonly title: string =
    inject(ActivatedRoute).snapshot.data["title"];
}
