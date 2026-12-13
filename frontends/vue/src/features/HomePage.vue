<script setup lang="ts">
import { computed } from "vue";
import { backendInfo } from "../api/client";
import { infoEndpoint } from "../api/endpoints";
import { useMessage } from "../api/useRequest";
import { useSession } from "../auth/session";
const { config, user } = useSession();
const response = useMessage(infoEndpoint);
const info = computed(() => response.value && backendInfo(response.value));
</script>

<template>
  <div class="home">
    <div class="home-intro">
      <h1>OIDC Reference</h1>
      <p>
        Explore OAuth 2.0, OpenID Connect, PKCE, and single sign-on. Use the API
        Playground to see which requests the resource server allows.
      </p>
    </div>
    <dl>
      <div>
        <dt>Frontend</dt>
        <dd>Vue</dd>
      </div>
      <div>
        <dt>Backend</dt>
        <dd>
          {{
            info?.framework ?? (response ? "Backend unavailable" : "Loading…")
          }}
        </dd>
      </div>
      <div>
        <dt>Identity provider</dt>
        <dd class="issuer">{{ config.issuer }}</dd>
      </div>
      <div>
        <dt>Authentication</dt>
        <dd>{{ user ? "Signed in" : "Signed out" }}</dd>
      </div>
    </dl>
  </div>
  <p v-if="info && info.provider !== config.issuer" role="alert">
    Frontend and backend provider configurations differ.
  </p>
</template>
