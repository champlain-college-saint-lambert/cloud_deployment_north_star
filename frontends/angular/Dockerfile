FROM node:24.23.0-alpine AS build
WORKDIR /src/frontends/angular
COPY frontends/angular/package*.json ./
RUN --mount=type=cache,target=/root/.npm npm ci --no-audit --no-fund
COPY frontends/build-config.mjs ../build-config.mjs
COPY frontends/angular/ ./
ARG APP_PUBLIC_URL
ARG OIDC_ISSUER
ARG OIDC_ENDPOINT_ORIGINS
ARG OIDC_CLIENT_ID
ARG OIDC_AUDIENCE
ARG OIDC_SCOPES
ARG API_UPSTREAM_SCHEME
ARG API_UPSTREAM_HOST
ARG API_UPSTREAM_PORT
ARG NGINX_RESOLVER
RUN npm run build

FROM nginx:1.30.7-alpine
RUN apk add --no-cache ca-certificates
COPY --from=build /src/frontends/angular/.build/nginx.conf /etc/nginx/nginx.conf
COPY --from=build /src/frontends/angular/dist/demo/browser/ /usr/share/nginx/html/
COPY --chmod=755 frontends/docker-entrypoint.sh /usr/local/bin/spa-entrypoint.sh
USER nginx
EXPOSE 8080
HEALTHCHECK --interval=10s --timeout=3s --start-period=5s CMD wget -q -O /dev/null http://127.0.0.1:8080/healthz || exit 1
STOPSIGNAL SIGQUIT
ENTRYPOINT ["/usr/local/bin/spa-entrypoint.sh"]
