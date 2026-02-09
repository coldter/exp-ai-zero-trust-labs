# API Server for Lab 13
# A resource API that validates tokens against the auth server.

FROM alpine:3.19

RUN apk add --no-cache bash curl jq ncat-nmap

COPY api-server.sh /usr/local/bin/api-server.sh
RUN chmod +x /usr/local/bin/api-server.sh
RUN mkdir -p /var/log/api

EXPOSE 8082

CMD ["/usr/local/bin/api-server.sh"]
