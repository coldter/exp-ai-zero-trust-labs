# Event Generator for Zero-Trust Observability Lab
# =================================================
# A lightweight container that:
# 1. Generates realistic structured JSON auth/access logs
# 2. Exposes a Prometheus /metrics endpoint
# 3. Accepts alert webhook callbacks on /alert-sink

FROM alpine:3.19

RUN apk add --no-cache bash curl jq ncat-nmap

COPY event-generator.sh /usr/local/bin/event-generator.sh
COPY metrics-server.sh /usr/local/bin/metrics-server.sh
COPY entrypoint.sh /usr/local/bin/entrypoint.sh

RUN chmod +x /usr/local/bin/*.sh

RUN mkdir -p /var/log/app

EXPOSE 8080

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
