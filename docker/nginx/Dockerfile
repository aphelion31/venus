FROM nginx:1.30.7-alpine

RUN addgroup -S venus && adduser -S -u 1001 -G venus venus

COPY ./docker/nginx/nginx.conf /etc/nginx/nginx.conf

RUN touch /tmp/nginx.pid \
    && chown venus:venus /tmp/nginx.pid \
    && chown -R venus:venus /var/cache/nginx

USER venus

EXPOSE 8080

CMD ["nginx", "-g", "daemon off;"]
