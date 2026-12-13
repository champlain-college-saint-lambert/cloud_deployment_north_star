<script setup lang="ts">
import { useRoute } from "vue-router";
import { useSession } from "../auth/session";
import { returnPath } from "../auth/oidc";
import { useSessionAction } from "../auth/useSessionAction";
const route = useRoute();
const session = useSession();
const { pending, failed, run } = useSessionAction();
</script>

<template>
  <h1>Sign in required</h1>
  <p>Sign in to continue to this page.</p>
  <button
    :disabled="pending"
    @click="run(() => session.login(returnPath(route.query.return)))"
  >
    Log in
  </button>
  <p v-if="failed" role="alert">Sign-in could not start. Try again.</p>
</template>
