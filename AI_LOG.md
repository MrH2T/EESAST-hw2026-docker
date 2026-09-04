# AI 判断记录

以下记录在本作业中对设计或排错产生实际影响的三项 AI 建议。AI 输出只作为待验证假设，所有结论都以命令输出或 `tests/verify.sh` 结果作为证据。

## 记录 1

- **目标与必要上下文**：完成 `scripts/analyze.sh`，需满足：日志只读、报告回写宿主机、支持带空格路径、不重建镜像。
- **提示或查询摘要**：让 AI 草拟“用固定镜像分析宿主机日志”的 docker run 命令，提供仓库目录结构与契约。
- **建议摘要**：AI 初稿建议 `docker run -v $PWD:/data <镜像> /data/input.log /data/report.txt`，即把整个仓库根目录挂到容器 `/data`。
- **建议依赖的假设**：假设输入文件一定位于仓库根；假设容器不会修改挂载进来的文件；假设仓库路径不含空格。
- **我的判断（接受 / 修改 / 拒绝）**：修改后接受。
- **理由**：整个仓库 rw 暴露违反“输入日志只读”“宿主机暴露最小化”的契约；输入实际位于 `fixtures/` 子目录；路径也必须加引号并绝对化。
- **验证方法与证据**：改为只读挂载输入文件、可写挂载报告目录后，`sha256sum` 前后一致，带空格的 `team beta.log` 也分析成功，`verify.sh` 对应检查全部 PASS。

## 记录 2

- **目标与必要上下文**：Docker 拉取镜像时 `registry-1.docker.io` 连接超时（`i/o timeout`），无法下载 `hello-world` 与 `gcc:14-bookworm`。
- **提示或查询摘要**：询问如何在国内网络环境下让 docker pull 成功。
- **建议摘要**：建议在 `/etc/docker/daemon.json` 配置 `registry-mirrors` 公共镜像加速站，并重启 dockerd。
- **建议依赖的假设**：假设所选镜像站可用且能透传 Docker Hub 的镜像内容；假设切换后仍满足“基础镜像固定为 gcc:14-bookworm”（镜像站只做缓存，标签语义不变）。
- **我的判断（接受 / 修改 / 拒绝）**：接受。
- **理由**：失败发生在构建期的镜像获取阶段，属于网络层问题；配置加速器不改变 Dockerfile 语义。
- **验证方法与证据**：切换镜像站并重启后 `docker pull gcc:14-bookworm` 成功，`docker run --rm eesast-hw2026-loglens --version` 输出 `loglens 1.0`。

## 记录 3

- **目标与必要上下文**：在 Windows 上用编辑器写入 bash 脚本与 Dockerfile 后，脚本在 WSL 中执行报 `$'\r': command not found`。
- **提示或查询摘要**：询问 bash 脚本在 Linux 里报 `\r` 命令找不到的原因与修复。
- **建议摘要**：判断是行尾使用 CRLF 导致；建议把脚本统一转换为 LF，并保持仓库内脚本均为 LF。
- **建议依赖的假设**：假设 Dockerfile / shell 脚本等执行类文件必须使用 LF 行尾。
- **我的判断（接受 / 修改 / 拒绝）**：接受。
- **理由**：bash 会把行尾 CR 当作命令字符；`.dockerignore`、Dockerfile 的正则锚定也会被行尾 CR 破坏，属于文件编码层问题。
- **验证方法与证据**：全部执行类文件转为 LF 后，`bash -n` 语法检查通过，`bash tests/verify.sh` 达到全 PASS。
