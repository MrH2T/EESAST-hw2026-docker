#!/usr/bin/env bash
set -uo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

IMAGE_NAME="eesast-hw2026-loglens"
passes=0
failures=0

pass() {
    printf 'PASS  %s\n' "$1"
    passes=$((passes + 1))
}

fail() {
    printf 'FAIL  %s\n' "$1" >&2
    failures=$((failures + 1))
}

check_report() {
    local label="$1"
    local path="$2"
    local expected="$3"
    if [[ ! -f "$path" ]]; then
        fail "$label：未生成 $path"
        return
    fi
    local actual
    actual="$(tr -d '\r' < "$path")"
    if [[ "$actual" == "$expected" ]]; then
        pass "$label"
    else
        fail "$label：报告内容不符合约定；实际内容：$actual"
    fi
}

file_hash() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | awk '{print $1}'
    else
        cksum "$1" | awk '{print $1 ":" $2}'
    fi
}

required_files=(
    .dockerignore
    docker/Dockerfile
    scripts/build.sh
    scripts/analyze.sh
    src/loglens.cpp
    "fixtures/team-alpha.log"
    "fixtures/team beta.log"
    audit/proposal/Dockerfile
    audit/proposal/run.sh
    audit/REVIEW.md
    REPORT.md
    AI_LOG.md
)

for file in "${required_files[@]}"; do
    if [[ -s "$file" ]]; then
        pass "存在 $file"
    else
        fail "缺少或为空：$file"
    fi
done

submission_files=(
    .dockerignore
    docker/Dockerfile
    scripts/build.sh
    scripts/analyze.sh
    audit/REVIEW.md
    REPORT.md
    AI_LOG.md
)

if grep -n "TODO" "${submission_files[@]}" >/dev/null 2>&1; then
    fail "仍有 TODO 未完成"
else
    pass "所有 TODO 已完成"
fi

if grep -Eq '^[[:space:]]*FROM[[:space:]]+gcc:14-bookworm([[:space:]]|$)' docker/Dockerfile; then
    pass "基础镜像标签符合约定"
else
    fail "docker/Dockerfile 必须使用 gcc:14-bookworm"
fi

if grep -Eiq '^[[:space:]]*(COPY|ADD)[[:space:]]+\.[[:space:]]' docker/Dockerfile; then
    fail "不得使用宽泛的 COPY/ADD ."
else
    pass "Dockerfile 未使用宽泛 COPY/ADD"
fi

if grep -Fq 'src/loglens.cpp' docker/Dockerfile && grep -Eq '^[[:space:]]*RUN[[:space:]].*g\+\+' docker/Dockerfile; then
    pass "Dockerfile 声明源码并在构建期编译"
else
    fail "Dockerfile 应复制 src/loglens.cpp 并在 RUN 中编译"
fi

if grep -Eq '^[[:space:]]*ENTRYPOINT[[:space:]]*\[[[:space:]]*"' docker/Dockerfile; then
    pass "容器入口使用 exec form"
else
    fail "Dockerfile 应使用 exec form ENTRYPOINT"
fi

for pattern in '^\.?/?git/?$' '^fixtures(/.*)?$' '^reports(/.*)?$' '^audit(/.*)?$' '^tests(/.*)?$' '^\.env'; do
    if grep -Eq "$pattern" .dockerignore; then
        pass ".dockerignore 覆盖 $pattern"
    else
        fail ".dockerignore 未覆盖 $pattern"
    fi
done

if grep -Eq 'docker[[:space:]]+build' scripts/analyze.sh; then
    fail "scripts/analyze.sh 不得构建镜像"
else
    pass "分析脚本未混入镜像构建"
fi

if grep -Eiq 'readonly|(^|[,=])ro([,[:space:]]|$)' scripts/analyze.sh; then
    pass "分析脚本声明只读输入"
else
    fail "输入 bind mount 必须为只读"
fi

if ! command -v docker >/dev/null 2>&1; then
    fail "未找到 docker 命令，跳过容器验收"
    printf '\nResult: %d passed, %d failed\n' "$passes" "$failures"
    exit 2
fi

if ! docker info >/dev/null 2>&1; then
    fail "无法连接 Docker 服务，跳过容器验收"
    printf '\nResult: %d passed, %d failed\n' "$passes" "$failures"
    exit 2
fi

if bash scripts/build.sh; then
    pass "构建脚本成功"
else
    fail "构建脚本失败"
fi

image_id_before="$(docker image inspect --format '{{.Id}}' "$IMAGE_NAME" 2>/dev/null || true)"
if [[ -n "$image_id_before" ]]; then
    pass "得到镜像 ID"
else
    fail "未找到镜像 $IMAGE_NAME"
fi

version_output="$(docker run --rm "$IMAGE_NAME" --version 2>&1 || true)"
if [[ "$(printf '%s\n' "$version_output" | tr -d '\r' | tail -n 1)" == "loglens 1.0" ]]; then
    pass "镜像版本接口"
else
    fail "期望 loglens 1.0；实际输出：$version_output"
fi

mkdir -p reports
alpha_hash_before="$(file_hash 'fixtures/team-alpha.log')"
beta_hash_before="$(file_hash 'fixtures/team beta.log')"

if bash scripts/analyze.sh 'fixtures/team-alpha.log' 'reports/alpha.txt'; then
    pass "处理 team-alpha.log"
else
    fail "处理 team-alpha.log 失败"
fi

expected_alpha=$'total=6\ninfo=2\nwarning=2\nerror=2\nother=0'
check_report "alpha 报告" 'reports/alpha.txt' "$expected_alpha"

if bash scripts/analyze.sh 'fixtures/team beta.log' 'reports/beta report.txt'; then
    pass "处理带空格的输入与输出路径"
else
    fail "处理带空格的输入与输出路径失败"
fi

expected_beta=$'total=5\ninfo=1\nwarning=1\nerror=1\nother=2'
check_report "beta 报告" 'reports/beta report.txt' "$expected_beta"

image_id_after="$(docker image inspect --format '{{.Id}}' "$IMAGE_NAME" 2>/dev/null || true)"
if [[ -n "$image_id_before" && "$image_id_before" == "$image_id_after" ]]; then
    pass "两份输入复用同一镜像"
else
    fail "分析过程中镜像 ID 发生变化"
fi

alpha_hash_after="$(file_hash 'fixtures/team-alpha.log')"
beta_hash_after="$(file_hash 'fixtures/team beta.log')"
if [[ "$alpha_hash_before" == "$alpha_hash_after" && "$beta_hash_before" == "$beta_hash_after" ]]; then
    pass "输入日志保持不变"
else
    fail "输入日志被修改"
fi

if bash scripts/analyze.sh 'fixtures/not-found.log' 'reports/should-not-exist.txt' >/dev/null 2>&1; then
    fail "不存在的输入应返回非零状态"
else
    pass "不存在的输入返回非零状态"
fi

if docker run --rm --entrypoint sh "$IMAGE_NAME" -c \
    "! find / -type f \( -name 'team-alpha.log' -o -name 'team beta.log' \) 2>/dev/null | grep -q ."; then
    pass "运行时输入未进入镜像"
else
    fail "镜像中不应包含 fixtures 日志"
fi

printf '\nResult: %d passed, %d failed\n' "$passes" "$failures"
if (( failures > 0 )); then
    exit 1
fi
