<script setup lang="ts">
import { computed, onErrorCaptured, onUnmounted, ref, watch } from "vue";
import { RouterView, useRoute, useRouter } from "vue-router";
import { accessRedirect } from "./router";
import { navigation } from "./navigation";
import { returnPath } from "./auth/oidc";
import { useSession } from "./auth/session";
import { useSessionAction } from "./auth/useSessionAction";
import { observeTheme, setTheme } from "./theme";

defineProps<{ restoreFailed: boolean }>();
const session = useSession();
const { user } = session;
const visibleLinks = computed(() =>
  navigation.filter(([, , requirement]) =>
    requirement === true
      ? session.isAuthenticated()
      : !requirement || session.hasPermission(requirement),
  ),
);
const route = useRoute();
const router = useRouter();
const { pending, failed, run } = useSessionAction();
const appError = ref(false);
const darkMode = ref(false);

onUnmounted(observeTheme((dark) => (darkMode.value = dark)));

function toggleTheme() {
  darkMode.value = !darkMode.value;
  setTheme(darkMode.value);
}

function login() {
  const destination =
    route.name === "signin" ? returnPath(route.query.return) : route.fullPath;
  return run(() => session.login(destination));
}
onErrorCaptured(() => {
  appError.value = true;
  return false;
});
watch(
  () => route.path,
  () => {
    appError.value = false;
  },
);
watch(user, () => {
  if (!route.meta.requiresAuth) return;
  const redirect = accessRedirect(
    session.checkAccess(route.meta.permission),
    route.fullPath,
  );
  if (redirect) void router.replace(redirect);
});
</script>

<template>
  <a href="#main" class="skip">Skip to content</a>
  <header>
    <div>
      <div class="brand">
        <span class="brand-mark" aria-hidden="true"></span>
        <span>Vue</span>
      </div>
      <nav aria-label="Main navigation">
        <RouterLink
          v-for="[path, label] in visibleLinks"
          :key="path"
          :to="path"
          >{{ label }}</RouterLink
        >
      </nav>
      <div class="actions">
        <button
          type="button"
          class="theme-toggle"
          :aria-pressed="darkMode"
          @click="toggleTheme"
        >
          Dark mode
        </button>
        <span role="status">{{ user ? "Signed in" : "Signed out" }}</span>
        <button v-if="user" :disabled="pending" @click="run(session.logout)">
          Log out
        </button>
        <template v-else>
          <button :disabled="pending" @click="login()">Log in</button>
        </template>
      </div>
      <p v-if="failed" role="alert">
        The sign-in or sign-out request could not be completed. Try again.
      </p>
      <p v-else-if="restoreFailed && !user" role="alert">
        The session could not be restored. Log in to continue.
      </p>
    </div>
  </header>
  <main id="main" tabindex="-1">
    <template v-if="appError"
      ><h1>Unexpected application error</h1>
      <p>Reload the application to try again.</p></template
    >
    <RouterView v-else />
  </main>
</template>
