# AI 判断记录

记录一到三项真正影响设计或排错的建议。AI 输出是待验证假设，不是正确性证据。不要粘贴完整对话，也不要提交密钥、账号、私人路径或无关内容。

## 记录 1

- **目标与必要上下文**：完成 Dockerfile 的编写，项目结构为仓库根目录作为 build context，Dockerfile 位于 `docker/` 子目录，需要 COPY `src/loglens.cpp` 并在构建阶段编译。
- **提示或查询摘要**：询问 Dockerfile 中 COPY 路径的写法，以及如何用 exec form 设置 ENTRYPOINT。
- **建议摘要**：使用 `COPY src/loglens.cpp .`（相对路径相对于 build context），`RUN g++ -std=c++17 loglens.cpp -o loglens`，`ENTRYPOINT ["/app/loglens"]`（exec form）。
- **建议依赖的假设**：build context 是仓库根目录，COPY 源路径可以访问到 `src/loglens.cpp`。
- **我的判断（接受 / 修改 / 拒绝）**：接受
- **理由**：Dockerfile 的 COPY 源路径确实由 build context 决定，使用 exec form 的 ENTRYPOINT 是 Docker 好选择，可以正确传递参数和信号。
- **验证方法与证据**：`docker build` 成功，`docker run --rm eesast-hw2026-loglens --version` 输出 `loglens 1.0`。

## 记录 2

- **目标与必要上下文**：审查 `audit/proposal/` 中的 AI 生成 Dockerfile 和 run.sh，判断其是否满足交付契约。
- **提示或查询摘要**：要求逐条检查基础镜像标签、COPY 范围、CMD exec form、挂载权限和路径引用。
- **建议摘要**：识别出 如下问题：(1) `FROM gcc:latest` 标签不稳定；(2) `COPY . .` 宽泛拷贝；(3) `CMD` exec form 把程序名和参数挤在同一字符串；(4) 输入路径硬编码；(5) `-v $PWD:/data` 读写挂载整个仓库；
- **建议依赖的假设**：假设 Docker build context 语义和 exec form 解析规则与官方文档一致。
- **我的判断（接受 / 修改 / 拒绝）**：接受
- **理由**：对照 Dockerfile 参考文档和 README 交付契约进行了验证，认为 AI 方案的错误分类和风险分析准确。
- **验证方法与证据**：修复后的 Dockerfile 通过 `docker build` 和 `docker run --version` 验证；analyze.sh 通过 `fixtures/team beta.log`（含空格路径）验证；`sha256sum` 验证输入日志未修改。