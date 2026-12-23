FROM node:24.22.1-alpine3.23 AS build
WORKDIR /unleash
RUN corepack enable

COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
COPY patches ./patches
COPY frontend/package.json ./frontend/
RUN pnpm install --frozen-lockfile --ignore-scripts

RUN apk add --no-cache grep

# The UI imports shared backend code (@server/...)
COPY . .
RUN pnpm --dir ./frontend run build

RUN sed -i \
      -e 's/::baseUriPath:://g' \
      -e 's/::cdnPrefix:://g' \
      -e 's/::faviconPrefix:://g' \
      -e 's/::unleashToken:://g' \
      -e 's/::uiFlags::/{}/g' \
      frontend/build/index.html

FROM nginxinc/nginx-unprivileged:1.30.6-alpine3.24

ENV API_UPSTREAM=api:4242
ENV NGINX_ENVSUBST_FILTER=^API_UPSTREAM$

# Written here because COPY only reaches the build context (src/)
RUN mkdir -p /etc/nginx/templates && printf '%s\n' \
      'server {' \
      '    listen 8080;' \
      '    server_tokens off;' \
      '    root /usr/share/nginx/html;' \
      '' \
      '    location ~ ^/(api|auth|logout|health|invite)(/|$) {' \
      '        proxy_pass http://${API_UPSTREAM};' \
      '        proxy_set_header Host $http_host;' \
      '        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;' \
      '        proxy_set_header X-Forwarded-Proto $scheme;' \
      '    }' \
      '' \
      '    location /static/ {' \
      '        expires 1y;' \
      '        try_files $uri =404;' \
      '    }' \
      '' \
      '    location / {' \
      '        add_header Cache-Control "no-cache";' \
      '        try_files $uri /index.html;' \
      '    }' \
      '}' \
      > /etc/nginx/templates/default.conf.template

COPY --from=build /unleash/frontend/build /usr/share/nginx/html

EXPOSE 8080
USER 101
CMD ["nginx", "-g", "daemon off;"]
