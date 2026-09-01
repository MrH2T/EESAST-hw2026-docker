FROM gcc:14-bookworm
WORKDIR /app
COPY src/loglens.cpp .
RUN g++ -std=c++17 loglens.cpp -o loglens
ENTRYPOINT ["/app/loglens"]