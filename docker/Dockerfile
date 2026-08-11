FROM gcc:14-bookworm

WORKDIR /build
COPY src/loglens.cpp ./loglens.cpp

RUN g++ -std=c++17 -O2 -Wall -Wextra -pedantic \
        loglens.cpp -o /usr/local/bin/loglens

ENTRYPOINT ["/usr/local/bin/loglens"]
