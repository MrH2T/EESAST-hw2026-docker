#!/usr/bin/env bash

docker build -f audit/proposal/Dockerfile -t loglens .
docker run -v $PWD:/data loglens
