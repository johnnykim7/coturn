# CLAUDE.md — Coturn (therecommerce 운영)

## 프로젝트 배경

- coturn 공식 소스(v4.9.0)를 포크하여 운영 TURN/STUN 서버로 사용
- 자매 프로젝트: `../turnpike/` — Go로 작성한 TURN 서버 (테스트 도구/레퍼런스로 유지)
- 커스텀 패치가 필요할 때 이 소스를 직접 수정

## 운영 설정

- **포트**: 3478 (UDP/TCP)
- **인증**: use-auth-secret (HMAC-SHA1, long-term credential)
- **realm**: therecommerce.local
- **배포 대상**: therecommerce@172.30.1.68 → `/home/therecommerce/coturn/`
- **설정 파일**: `.env` (COTURN_PUBLIC_IP, COTURN_SHARED_SECRET, COTURN_REALM)
- **배포**: `./deploy.sh` → rsync 소스 전송 → 서버에서 Docker 빌드 → compose up

## 배포 방법

```bash
# .env에 실제 값 설정 후
./deploy.sh
```

서버에서 Docker multi-stage 빌드 (alpine + cmake) → turnserver 바이너리 생성 → 3478 포트 기동

## 로컬 빌드 & 테스트

```bash
mkdir build && cd build
cmake .. -DCMAKE_BUILD_TYPE=Release -DWITH_MYSQL=OFF -DWITH_PGSQL=OFF -DWITH_MONGO=OFF -DWITH_REDIS=OFF
make -j$(nproc)

# 실행
./bin/turnserver -c ../coturn.conf \
  --external-ip=14.63.25.49 \
  --realm=therecommerce.local \
  --use-auth-secret \
  --static-auth-secret=<secret> \
  --cli-password=dummy
```

## 주요 파일 (우리가 추가한 것)

| 파일 | 역할 |
|------|------|
| `coturn.conf` | 운영 기본 설정 (포트, fingerprint, no-tls) |
| `Dockerfile` | multi-stage 소스 빌드 (alpine) |
| `docker-compose.prod.yml` | 운영 compose (network_mode: host) |
| `deploy.sh` | 원격 배포 스크립트 |
| `.env` | 시크릿/IP/realm (gitignore됨) |

---

## coturn 원본 문서

Coturn is a TURN/STUN server written in C11, implementing RFC 5766, RFC 5389, and related NAT traversal protocols. It supports multiple database backends (SQLite, PostgreSQL, MySQL, Redis, MongoDB), multiple auth mechanisms, and a fuzzing harness for OSS-Fuzz.

## Build

```bash
# Standard build
mkdir build && cd build
cmake ..
make -j$(nproc)

# Debug build
cmake -DCMAKE_BUILD_TYPE=Debug ..
make -j$(nproc)

# Fuzzer build (requires clang or AppleClang)
CC=clang CXX=clang++ cmake -S . -B build -DFUZZER=ON
cmake --build build -j$(nproc)
```

Key CMake options:
- `-DFUZZER=ON` — build OSS-Fuzz targets (requires Clang or AppleClang)
- `-DCMAKE_BUILD_TYPE=Debug|Release`
- `-DWITH_MYSQL=ON/OFF`, `-DWITH_PGSQL=ON/OFF`, `-DWITH_MONGO=ON/OFF`, `-DWITH_REDIS=ON/OFF`

## Code style

All C source must be formatted with `clang-format` using the project's [.clang-format](.clang-format):

```bash
find src -name '*.c' -o -name '*.h' | xargs clang-format -i
```

Key style rules (LLVM-based):
- Indent: 2 spaces, no tabs
- Column limit: 120
- Pointer alignment: right (`int *p`)
- Brace style: attach (K&R)
- Zero-initialize stack buffers at declaration: `uint8_t buf[N] = {0}` or `SomeStruct s = {0}`

## Tests

```bash
# Protocol conformance (RFC 5769 test vectors)
cd examples && ./scripts/rfc5769.sh

# Basic TURN relay test (run server first, then client)
cd examples && ./scripts/basic/relay.sh
cd examples && ./scripts/basic/udp_c2c_client.sh

# Full test suite
cd examples && ./run_tests.sh
```

See [docs/Testing.md](docs/Testing.md) for database setup and extended test scenarios.

## Source layout

```
src/
  client/          # TURN client library (C)
  client++/        # TURN client library (C++)
  server/          # Core TURN/STUN server logic
  apps/
    relay/         # turnserver main process, listeners, netengine
    uclient/       # CLI test client
include/turn/      # Public headers
fuzzing/           # OSS-Fuzz targets and seed corpora
examples/          # Test scripts and sample configs
turndb/            # Database schema and setup scripts
docs/              # Protocol notes and configuration docs
```

## Common patterns

- **Port types**: use `uint16_t` for port fields and parameters (not `int`); port 0 means OS-assigned ephemeral
- **Buffer initialization**: zero-initialize stack buffers at declaration (`= {0}`), not just before first use
- **HMAC output buffers**: declare as `uint8_t buf[MAXSHASIZE] = {0}` — the buffer is written into the message before HMAC runs, so uninitialized bytes would be briefly present in the packet
- **Uninitialized structs**: use `= {0}` for stack-allocated address structs (e.g., `ioa_addr`)
- **Counter overflow in `turn_ports.c`**: `_turnports` uses `uint32_t low/high` counters; comparisons must be overflow-safe (use subtraction, not `>=`)
- **Port bounds checks**: use `<= USHRT_MAX` (not `< USHRT_MAX`) when validating that an `int` holds a valid port — port 65535 is valid
- **Error handling**: check return values of all OpenSSL/libevent calls; use `ERR_clear_error()` before HMAC operations
- **Logging**: use `TURN_LOG_FUNC` macros, not `fprintf`/`perror`
