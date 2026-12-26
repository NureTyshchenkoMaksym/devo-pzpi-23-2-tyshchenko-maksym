FROM alpine:3.23
LABEL org.opencontainers.image.title="Retro Garage Apache"
LABEL org.opencontainers.image.authors="Maksym Tyshchenko"
ENV SERVER_NAME=localhost

RUN apk add --no-cache apache2 \
    && mkdir -p /run/apache2 /var/log/apache2 \
        /var/www/localhost/htdocs

COPY apache/httpd.conf /etc/apache2/httpd.conf
COPY public_html/ /var/www/localhost/htdocs/
RUN httpd -t

EXPOSE 80
HEALTHCHECK --interval=15s --timeout=3s --retries=3 \
    CMD wget -q -O /dev/null http://127.0.0.1/ || exit 1
CMD ["httpd", "-D", "FOREGROUND"]
