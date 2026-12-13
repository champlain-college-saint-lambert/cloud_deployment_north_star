<script setup lang="ts">
import type { Endpoint } from "../api/endpoints";
import { useExecute } from "../api/useRequest";
import ResultPanel from "./ResultPanel.vue";

const props = defineProps<{ endpoint: Endpoint; omit: boolean }>();
const { execute, pending, result, willAttach } = useExecute(
  props.endpoint,
  () => props.omit,
);
</script>

<template>
  <article class="card">
    <h2>{{ endpoint.title }}</h2>
    <code>{{ endpoint.method }} {{ endpoint.path }}</code>
    <p v-if="endpoint.permission">
      Requires <code>{{ endpoint.permission }}</code>
    </p>
    <p v-else>
      {{ endpoint.auth ? "Requires a signed-in user" : "Anonymous endpoint" }}
    </p>
    <p>Bearer token will be {{ willAttach ? "attached" : "omitted" }}.</p>
    <div class="actions">
      <button type="button" :disabled="pending" @click="execute">
        Execute request
      </button>
    </div>
    <ResultPanel :result="result" :pending="pending" />
  </article>
</template>
