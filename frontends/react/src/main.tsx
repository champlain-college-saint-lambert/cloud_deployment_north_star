import { createRoot } from "react-dom/client";
import { BrowserRouter } from "react-router";
import { buildConfig } from "./config";
import { AuthProvider } from "react-oidc-context";
import { initializeSession } from "./auth/session";
import { App } from "./App";
import "./styles.css";

const root = createRoot(document.getElementById("app")!);
root.render(
  <main>
    <p role="status">Loading application configuration…</p>
  </main>,
);
void Promise.resolve()
  .then(buildConfig)
  .then((config) =>
    root.render(
      <BrowserRouter>
        <AuthProvider
          userManager={initializeSession(config)}
          skipSigninCallback={location.pathname !== "/callback"}
        >
          <App issuer={config.issuer} />
        </AuthProvider>
      </BrowserRouter>,
    ),
  )
  .catch(() =>
    root.render(
      <main>
        <h1>Configuration unavailable</h1>
        <p role="alert">
          Check the frontend build configuration and public URL.
        </p>
      </main>,
    ),
  );
