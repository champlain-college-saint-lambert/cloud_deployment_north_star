import { createApp } from "vue";
import App from "./App.vue";
import { loadConfig } from "./config";
import { createSession, sessionKey } from "./auth/session";
import { demoRouter } from "./router";
import StatusPage from "./features/StatusPage.vue";
import "./styles.css";

async function start() {
  const config = await loadConfig();
  const session = createSession(config);
  let restoreFailed = false;
  try {
    if (location.pathname !== "/callback") await session.restore();
  } catch {
    restoreFailed = true;
  }
  const router = demoRouter(session);
  const app = createApp(App, { restoreFailed });
  app.provide(sessionKey, session).use(router);
  app.onUnmount(session.dispose);
  await router.isReady();
  app.mount("#app");
}
void start().catch(() => {
  createApp(StatusPage, {
    title: "Configuration unavailable",
    detail: "Check the frontend runtime configuration and public URL.",
  }).mount("#app");
});
