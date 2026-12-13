<script setup lang="ts">
defineProps<{ title: string; detail?: string }>();
</script>

<template>
  <h1>{{ title }}</h1>
  <p v-if="detail" role="alert">{{ detail }}</p>
</template>
