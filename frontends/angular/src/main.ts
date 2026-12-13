import { bootstrapApplication } from "@angular/platform-browser";
import { Shell } from "./app/layout/shell/shell";
import { buildConfig } from "./app/core/config";
import { appConfig } from "./app/app.config";

void Promise.resolve()
  .then(buildConfig)
  .then((config) => bootstrapApplication(Shell, appConfig(config)))
  .catch(() => {
    const root = document.querySelector("app-root");
    if (root)
      root.textContent =
        "Configuration unavailable. Check the frontend build configuration and public URL.";
  });
