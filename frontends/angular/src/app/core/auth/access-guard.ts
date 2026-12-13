import { inject } from "@angular/core";
import { Router, type CanActivateFn } from "@angular/router";
import { AuthService } from "./auth";
import type { Permission } from "./permissions";

export function requireAccess(permission?: Permission): CanActivateFn {
  return (_route, state) => {
    const auth = inject(AuthService);
    const router = inject(Router);
    switch (auth.checkAccess(permission)) {
      case "allowed":
        return true;
      case "signin":
        return router.createUrlTree(["/signin"], {
          queryParams: { return: state.url },
        });
      case "forbidden":
        return router.createUrlTree(["/forbidden"]);
    }
  };
}
