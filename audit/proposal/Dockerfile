FROM gcc:latest

WORKDIR /app
COPY . .
RUN g++ src/loglens.cpp -o loglens

CMD ["./loglens /data/input.log /data/report.txt"]
