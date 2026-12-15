FROM node:24.23.0-alpine AS build
WORKDIR /src/frontends/angular
COPY frontends/angular/package*.json ./
RUN --mount=type=cache,target=/root/.npm npm ci --no-audit --no-fund
COPY frontends/angular/ ./
RUN npm run build

FROM nginx:1.30.7-alpine
RUN apk add --no-cache ca-certificates
COPY frontends/angular/nginx.conf /etc/nginx/nginx.conf.template
COPY --from=build /src/frontends/angular/dist/demo/browser/ /usr/share/nginx/html/
COPY --chmod=755 frontends/docker-entrypoint.sh /usr/local/bin/spa-entrypoint.sh
USER nginx
EXPOSE 8080
HEALTHCHECK --interval=10s --timeout=3s --start-period=5s CMD wget -q -O /dev/null http://127.0.0.1:8080/healthz || exit 1
STOPSIGNAL SIGQUIT
ENTRYPOINT ["/usr/local/bin/spa-entrypoint.sh"]
