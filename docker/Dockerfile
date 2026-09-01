FROM gcc:14-bookworm

WORKDIR /app

COPY src/loglens.cpp /app/src/loglens.cpp

RUN g++ -std=c++17 -O2 /app/src/loglens.cpp -o /usr/local/bin/loglens

ENTRYPOINT ["/usr/local/bin/loglens"]
