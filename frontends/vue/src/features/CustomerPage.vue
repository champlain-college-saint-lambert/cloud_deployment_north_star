<script setup lang="ts">
import ResultPanel from "../components/ResultPanel.vue";
import { endpoints } from "../api/endpoints";
import { useMessage } from "../api/useRequest";

const customer = endpoints.customer;
const publicMessage = endpoints.public;
const customerResult = useMessage(customer);
const publicResult = useMessage(publicMessage);
</script>

<template>
  <h1>Customer</h1>
  <div class="grid">
    <section class="card">
      <h2>Customer message</h2>
      <code>{{ customer.method }} {{ customer.path }}</code>
      <ResultPanel :result="customerResult" :pending="!customerResult" />
    </section>
    <section class="card">
      <h2>Public message</h2>
      <code>{{ publicMessage.method }} {{ publicMessage.path }}</code>
      <ResultPanel :result="publicResult" :pending="!publicResult" />
    </section>
  </div>
</template>
