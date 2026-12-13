import { Component, inject, signal } from "@angular/core";
import { endpoints } from "../../core/api/endpoints";
import { AuthService } from "../../core/auth/auth";
import { RequestCard } from "../../shared/request-card/request-card";

@Component({
  imports: [RequestCard],
  templateUrl: "./playground.html",
})
export class PlaygroundPage {
  protected readonly session = inject(AuthService);
  protected readonly endpoints = Object.values(endpoints);
  protected readonly omit = signal(false);
}
