<script setup lang="ts">
import { ref } from "vue";
import { useSession } from "../auth/session";
import { endpoints } from "../api/endpoints";
import RequestCard from "../components/RequestCard.vue";
const { user } = useSession();
const omit = ref(false);
</script>

<template>
  <h1>API Playground</h1>
  <p>
    Execute real REST requests. The server checks credentials and permissions,
    even when you reach an endpoint outside its page.
  </p>
  <label v-if="user"
    ><input v-model="omit" type="checkbox" /> Send requests without the bearer
    token</label
  >
  <div class="grid">
    <RequestCard
      v-for="endpoint in endpoints"
      :key="endpoint.path"
      :endpoint="endpoint"
      :omit="omit"
    />
  </div>
</template>
