FROM gcc:14-bookworm

WORKDIR /opt/loglens

COPY src/loglens.cpp ./src/loglens.cpp

RUN g++ -std=c++17 -O2 -Wall -Wextra -pedantic \
    ./src/loglens.cpp -o /usr/local/bin/loglens

ENTRYPOINT ["/usr/local/bin/loglens"]
