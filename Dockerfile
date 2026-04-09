# coturn 소스 빌드
FROM alpine:3.19 AS builder

RUN apk add --no-cache \
    build-base cmake linux-headers \
    openssl-dev libevent-dev sqlite-dev

WORKDIR /src
COPY . .

RUN mkdir build && cd build && \
    cmake .. \
      -DCMAKE_BUILD_TYPE=Release \
      -DWITH_MYSQL=OFF \
      -DWITH_PGSQL=OFF \
      -DWITH_MONGO=OFF \
      -DWITH_REDIS=OFF && \
    make -j$(nproc)

# ── 런타임 ──
FROM alpine:3.19

RUN apk add --no-cache \
    openssl libevent sqlite-libs

COPY --from=builder /src/build/bin/turnserver /usr/local/bin/turnserver
COPY coturn.conf /etc/coturn/coturn.conf

EXPOSE 3478/udp 3478/tcp
EXPOSE 49152-65535/udp

ENTRYPOINT ["turnserver", "-c", "/etc/coturn/coturn.conf"]
