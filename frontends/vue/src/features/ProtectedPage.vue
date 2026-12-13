<script setup lang="ts">
import ResultPanel from "../components/ResultPanel.vue";
import { endpoints } from "../api/endpoints";
import { useMessage } from "../api/useRequest";

const endpoint = endpoints.protected;
const result = useMessage(endpoint);
</script>

<template>
  <h1>{{ endpoint.title }}</h1>
  <code>{{ endpoint.method }} {{ endpoint.path }}</code>
  <ResultPanel :result="result" :pending="!result" />
</template>
