import {
  type ApplicationConfig,
  ErrorHandler,
  Injectable,
  inject,
  provideAppInitializer,
} from "@angular/core";
import { provideHttpClient, withInterceptors } from "@angular/common/http";
import { provideAuth } from "angular-auth-oidc-client";
import { oidcSettings } from "./core/auth/oidc";
import { oidcProtocolInterceptor } from "./core/auth/oidc-protocol-interceptor";
import { provideRouter } from "@angular/router";
import { routes } from "./app.routes";
import { type PublicConfig, PUBLIC_CONFIG } from "./core/config";
import { bearerInterceptor } from "./core/api/bearer-interceptor";
import { AuthService } from "./core/auth/auth";
import { ApplicationErrors } from "./shared/errors";

@Injectable()
class RouteErrorHandler implements ErrorHandler {
  private readonly errors = inject(ApplicationErrors);
  handleError() {
    this.errors.failed.set(true);
  }
}

export function appConfig(config: PublicConfig): ApplicationConfig {
  return {
    providers: [
      { provide: PUBLIC_CONFIG, useValue: config },
      { provide: ErrorHandler, useClass: RouteErrorHandler },
      provideHttpClient(
        withInterceptors([oidcProtocolInterceptor, bearerInterceptor]),
      ),
      provideAuth({ config: oidcSettings(config) }),
      provideRouter(routes),
      provideAppInitializer(() => inject(AuthService).restore()),
    ],
  };
}
