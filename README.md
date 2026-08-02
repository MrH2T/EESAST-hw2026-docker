# EESAST 2026 Docker 作业：LogLens 环境交付与方案审计

你需要交付一个日志分析工具。团队希望任何成员都能使用同一份镜像处理不断变化的日志，而不需要在宿主机安装编译器，也不需要每换一份数据就重新构建镜像。

这项作业不以记忆命令为目标。命令可以查文档或由 AI 生成，评分关注四件事：

1. 你能否划分固定环境与运行时输入；
2. 你能否把环境契约落实为可重建的镜像；
3. 你能否用清晰的数据流处理宿主机文件；
4. 你能否审查一个看似合理的 AI 方案，并用证据决定接受、修改或拒绝。

## 1. 交付情境

`src/loglens.cpp` 是一个已经完成的 C++ 程序。它读取一份日志，将行数和不同等级的数量写入报告。

程序接口：

```text
loglens <input.log> <report.txt>
loglens --version
```

团队的交付契约如下：

- 编译器和可执行程序属于固定环境，应进入镜像；
- 待分析日志属于运行时输入，不应进入镜像；
- 输入日志只读，容器不得修改；
- 分析报告由宿主机管理，容器结束后仍应存在；
- 更换日志时复用同一镜像，不重新构建；
- 其他成员只需要 Docker 和仓库内容即可复现结果。

你提交的文件必须满足这份契约，而不是只做到“在自己的计算机上运行成功”。

## 2. 环境与目录

需要：

- Docker Desktop 或 Docker Engine；
- Linux、macOS 或 WSL2 中的 Bash；
- 能够拉取 `gcc:14-bookworm`。

本机不需要安装 C++ 编译器。所有编译都在镜像构建过程中完成。

```text
EESAST-hw2026-docker/
├── src/loglens.cpp              # 给定程序
├── fixtures/                    # 两份运行时输入
├── docker/Dockerfile            # 环境交付
├── scripts/build.sh             # 只负责构建镜像
├── scripts/analyze.sh           # 只负责运行并传递数据
├── audit/proposal/              # 待审查的 AI 方案
├── audit/REVIEW.md              # 审查结论
├── REPORT.md                    # 设计与验证报告
├── AI_LOG.md                    # AI 建议的取舍记录
└── tests/verify.sh              # 自动验收
```

所有命令从仓库根目录执行。不要修改 `src/`、`fixtures/`、`audit/proposal/` 或 `tests/`。

## 3. Task A：定义交付边界（20 分）

先不要写命令。阅读交付契约，在 `REPORT.md` 中完成“交付边界”部分：

1. 将编译器、源码、可执行程序、输入日志和输出报告分别归入镜像、容器可写层、bind mount 或 named volume；
2. 说明每项内容由谁管理、何时进入容器视图、容器删除后是否保留；
3. 说明为什么这项交付使用 Docker，而不是只发送一个 Conda 环境或一台完整虚拟机；
4. 写出至少四条可以实际观察的验收条件。

这部分允许多种表述，但后续实现必须与自己的边界判断一致。

## 4. Task B：构建可复现镜像（25 分）

完成：

- `docker/Dockerfile`
- `.dockerignore`
- `scripts/build.sh`

要求：

1. 基础镜像固定为 `gcc:14-bookworm`；
2. 以仓库根目录作为 build context；
3. 构建时编译 `src/loglens.cpp`，不使用宿主机编译器；
4. 容器的默认入口是编译得到的 `loglens`；
5. 镜像名固定为 `eesast-hw2026-loglens`；
6. `fixtures/`、`reports/`、审查材料、Git 数据和环境变量文件不得进入构建上下文；
7. 不使用宽泛的 `COPY . ...`；只声明构建真正需要的输入；
8. `scripts/build.sh` 只负责构建，不运行分析任务。

完成后应满足：

```bash
bash scripts/build.sh
docker run --rm eesast-hw2026-loglens --version
# loglens 1.0
```

## 5. Task C：在不重建镜像的情况下处理数据（25 分）

完成 `scripts/analyze.sh`，接口固定为：

```bash
bash scripts/analyze.sh <宿主机输入路径> <宿主机报告路径>
```

要求：

1. 脚本不执行 `docker build`；
2. 将单个输入文件以只读 bind mount 方式提供给容器；
3. 将报告所在目录以可写 bind mount 方式提供给容器；
4. 使用 `--rm`，不留下停止状态的容器；
5. 正确处理路径中的空格；
6. 输入不存在、参数不足或程序失败时返回非零状态；
7. 不修改输入文件；
8. 连续处理不同日志时复用同一镜像。

验收示例：

```bash
bash scripts/build.sh

bash scripts/analyze.sh fixtures/team-alpha.log reports/alpha.txt
cat reports/alpha.txt
# total=6
# info=2
# warning=2
# error=2
# other=0

bash scripts/analyze.sh "fixtures/team beta.log" "reports/beta report.txt"
cat "reports/beta report.txt"
# total=5
# info=1
# warning=1
# error=1
# other=2
```

第二次分析不得触发镜像重建。`REPORT.md` 需要用镜像 ID 或构建时间等证据证明这一点。

## 6. Task D：审查 AI 方案（30 分）

`audit/proposal/` 是一份可读、语法也大体合理，但不满足交付契约的 AI 方案。不要修改它。

完成：

- `audit/REVIEW.md`
- `AI_LOG.md`

审查时至少覆盖：

- 基础镜像版本是否稳定；
- `COPY` 的范围与 build context；
- 固定程序和运行时数据是否混在一起；
- exec form 是否把程序名和参数正确拆分；
- 输入挂载是否只读；
- 是否把整个仓库以读写方式暴露给容器；
- 路径中包含空格时是否仍然正确；
- 方案的成功或失败发生在哪个阶段。

对每一项问题写出：

```text
观察到的设计
→ 它依赖的假设
→ 风险或失败阶段
→ 你的修改
→ 可观察的验证证据
```

你可以使用 AI 帮助审查，但必须在 `AI_LOG.md` 中记录一到三项真正影响决策的建议。没有使用 AI 时，按相同格式记录文档查询或人工排错。

## 7. 自动验收

完成后运行：

```bash
bash tests/verify.sh
```

脚本检查：

- 文件与静态约束；
- 镜像能否从仓库重建；
- `--version` 接口；
- 两份输入的报告内容；
- 带空格的输入、输出路径；
- 输入文件是否保持不变；
- 两次分析是否复用同一镜像；
- 运行时数据是否被排除在镜像之外；
- 错误输入是否返回非零状态。

自动验收通过是功能得分的必要条件。边界判断、方案审查和验证证据由人工评分。

## 8. 评分

| 模块 | 分值 | 核心证据 |
| --- | ---: | --- |
| Task A：交付边界 | 20 | 数据归属、工具选择和验收条件自洽 |
| Task B：可复现镜像 | 25 | 构建输入最小、镜像接口稳定、可以重建 |
| Task C：运行时数据流 | 25 | 只读输入、报告写回、复用同一镜像 |
| Task D：AI 方案审查 | 30 | 问题分类、取舍理由和验证证据形成闭环 |

抄写命令或粘贴完整 AI 对话不单独得分。无法解释数据位置、阶段或验证方法的结果不能获得对应人工评分。

## 9. 提交

1. Fork 仓库并在自己的分支完成任务；
2. 确认 `bash tests/verify.sh` 通过；
3. 不提交 `reports/`、二进制文件、镜像导出文件或秘密信息；
4. 提交 Pull Request，标题使用 `docker_姓名_班级`。

## 10. 可选挑战

- 使用多阶段构建，使最终镜像不包含编译器；
- 使用非 root 用户运行分析程序；
- 为镜像添加 OCI 标注并记录源码版本；
- 比较修改源码、Dockerfile 和运行时输入时构建缓存或镜像 ID 的变化。

挑战项只加分，不影响基础任务得分。请在 `REPORT.md` 末尾说明设计与证据。
