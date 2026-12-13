<script setup lang="ts">
import { onMounted, ref } from "vue";
import { useRouter } from "vue-router";
import { useSession } from "../auth/session";
const session = useSession();
const router = useRouter();
const failed = ref(false);
onMounted(async () => {
  try {
    await router.replace(await session.finish());
  } catch {
    await router.replace("/callback");
    failed.value = true;
  }
});
</script>

<template>
  <template v-if="failed">
    <h1>Authentication error</h1>
    <p role="alert">
      Sign-in could not be completed. Start a new sign-in and try again.
    </p>
  </template>
  <p v-else role="status">Completing sign-in…</p>
</template>
