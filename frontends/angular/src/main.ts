import { bootstrapApplication } from "@angular/platform-browser";
import { Shell } from "./app/layout/shell/shell";
import { loadConfig } from "./app/core/config";
import { appConfig } from "./app/app.config";

void loadConfig()
  .then((config) => bootstrapApplication(Shell, appConfig(config)))
  .catch(() => {
    const root = document.querySelector("app-root");
    if (root)
      root.textContent =
        "Configuration unavailable. Check the frontend runtime configuration and public URL.";
  });
