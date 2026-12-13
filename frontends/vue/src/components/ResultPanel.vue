<script setup lang="ts">
import { describe, type ApiResult } from "../api/client";
defineProps<{ result: ApiResult | null; pending: boolean }>();
</script>

<template>
  <p v-if="pending" class="pending" role="status">Sending request…</p>
  <div v-else-if="result" class="result" aria-live="polite">
    <p>
      <strong :data-status="result.status">{{
        result.status === null ? "No HTTP response" : `HTTP ${result.status}`
      }}</strong>
      · {{ result.duration }} ms · Bearer
      {{ result.attached ? "attached" : "omitted" }}
    </p>
    <p>{{ describe(result) }}</p>
    <pre v-if="result.status !== null">{{
      JSON.stringify(result.body, null, 2)
    }}</pre>
  </div>
</template>
