FROM gcc:14-bookworm

WORKDIR /app

COPY src/loglens.cpp src/loglens.cpp

RUN g++ src/loglens.cpp -o /usr/local/bin/loglens

ENTRYPOINT ["loglens"]
