import {
  HttpClient,
  HttpContext,
  HttpErrorResponse,
} from "@angular/common/http";
import { inject, Injectable } from "@angular/core";
import { catchError, defer, map, of } from "rxjs";
import { AuthService } from "../auth/auth";
import { decodeBody, trustedApi, type ApiResult } from "./client";
import type { Endpoint } from "./endpoints";
import { ATTACH_BEARER } from "./bearer-interceptor";

@Injectable({ providedIn: "root" })
export class ApiService {
  private readonly http = inject(HttpClient);
  private readonly session = inject(AuthService);

  execute(endpoint: Pick<Endpoint, "auth" | "method" | "path">, omit = false) {
    return defer(() => {
      if (!trustedApi(endpoint.path))
        throw new Error("Untrusted API destination.");
      const send = endpoint.auth && !omit && !!this.session.getAccessToken();
      const start = performance.now();
      const response = (
        status: number | null,
        content: unknown,
      ): ApiResult => ({
        status,
        attached: send,
        duration: Math.round(performance.now() - start),
        body: typeof content === "string" ? decodeBody(content) : null,
      });
      return this.http
        .request(endpoint.method, endpoint.path, {
          observe: "response",
          responseType: "text",
          context: new HttpContext().set(ATTACH_BEARER, send),
          headers: { Accept: "application/json, application/problem+json" },
          credentials: "omit",
          redirect: "error",
          timeout: 10000,
        })
        .pipe(
          map((result) => response(result.status, result.body)),
          catchError((error: unknown) =>
            of(
              error instanceof HttpErrorResponse
                ? response(error.status || null, error.error)
                : response(null, null),
            ),
          ),
        );
    });
  }
}
