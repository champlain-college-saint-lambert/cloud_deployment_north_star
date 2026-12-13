<script setup lang="ts">
import { computed } from "vue";
import { useSession } from "../auth/session";
import { profile, tokenExplanation } from "../auth/token";
const { user } = useSession();
const identity = computed(() => user.value && profile(user.value));
</script>

<template>
  <h1>Profile</h1>
  <template v-if="identity">
    <img
      v-if="identity.picture"
      :src="identity.picture"
      alt="Account profile"
      width="72"
      height="72"
      referrerpolicy="no-referrer"
    />
    <dl>
      <dt>Name</dt>
      <dd>{{ identity.name ?? "Unavailable" }}</dd>
      <dt>Email</dt>
      <dd>{{ identity.email ?? "Unavailable" }}</dd>
      <dt>Subject</dt>
      <dd>{{ identity.subject }}</dd>
      <dt>Email verified</dt>
      <dd>
        {{
          identity.verified === undefined
            ? "Unavailable"
            : identity.verified
              ? "Yes"
              : "No"
        }}
      </dd>
      <dt>Permissions</dt>
      <dd>{{ identity.permissions.join(", ") || "None reported" }}</dd>
    </dl>
    <h2>Token claims</h2>
    <p>{{ tokenExplanation }}</p>
    <div class="grid">
      <section>
        <h2>ID token</h2>
        <pre>{{ JSON.stringify(identity.id, null, 2) }}</pre>
      </section>
      <section>
        <h2>Access token</h2>
        <pre>{{
          Object.keys(identity.access).length
            ? JSON.stringify(identity.access, null, 2)
            : "No readable JWT claims available."
        }}</pre>
      </section>
    </div>
  </template>
</template>
