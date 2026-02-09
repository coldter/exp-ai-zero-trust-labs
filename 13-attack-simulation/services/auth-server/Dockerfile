# Auth Server for Lab 13
# A lightweight token issuer built with shell scripts and a simple HTTP server.
# Intentionally includes a debug logging vulnerability (tokens in logs).

FROM alpine:3.19

RUN apk add --no-cache bash curl jq ncat-nmap openssl coreutils

COPY auth-server.sh /usr/local/bin/auth-server.sh
RUN chmod +x /usr/local/bin/auth-server.sh
RUN mkdir -p /var/log/auth

EXPOSE 8081

CMD ["/usr/local/bin/auth-server.sh"]
