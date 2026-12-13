import { HttpContextToken, type HttpInterceptorFn } from "@angular/common/http";
import { inject } from "@angular/core";
import { AuthService } from "../auth/auth";
import { trustedApi } from "./client";

export const ATTACH_BEARER = new HttpContextToken<boolean>(() => false);

export const bearerInterceptor: HttpInterceptorFn = (request, next) => {
  if (!request.context.get(ATTACH_BEARER) || !trustedApi(request.url)) {
    return next(request);
  }
  const token = inject(AuthService).getAccessToken();
  return next(
    token
      ? request.clone({ setHeaders: { Authorization: `Bearer ${token}` } })
      : request,
  );
};
