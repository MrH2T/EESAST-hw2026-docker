# LogLens 交付报告

> 姓名：汪宇翔
>
> 班级：无57
>
> 操作系统与 CPU 架构：Windows 11 Home，Docker Desktop Linux engine，x86_64
>
> Docker 版本：Client 29.6.2，Server 29.6.2

## 1. 交付边界

### 1.1 数据与环境归属

| 对象 | 选择的位置 | 管理者 | 进入容器视图的阶段 | 删除容器后是否保留 | 理由 |
| --- | --- | --- | --- | --- | --- |
| 编译器 | 镜像（`gcc:14-bookworm` 的单阶段环境） | Dockerfile 与基础镜像发布者 | 构建期，并随镜像存在 | 保留在镜像中 | 编译器是固定环境契约的一部分，构建不依赖宿主机工具链 |
| `loglens.cpp` | 镜像 `/build/loglens.cpp` | 仓库与 Dockerfile | 构建期由 `COPY src/loglens.cpp` 进入 | 保留在镜像中 | 源码是生成可执行程序所需的固定输入，且没有宽泛复制 |
| `loglens` 可执行程序 | 镜像 `/usr/local/bin/loglens` | Docker 构建过程 | 构建期由 `g++` 生成 | 保留在镜像中 | 运行时只需要稳定的程序入口，不需要宿主机编译器 |
| 输入日志 | 只读 bind mount `/data/input.log` | 宿主机调用者 | 每次 `docker run` 创建容器时 | 保留在宿主机 | 日志是变化的运行时数据，不能进入镜像，也不应被程序改写 |
| 输出报告 | 可写 bind mount `/data/reports` 中的目标文件 | 宿主机调用者 | 每次运行时挂载报告目录 | 保留在宿主机 | 报告由宿主机路径管理，容器删除后仍可直接读取 |

容器可写层只承载进程的临时状态，脚本使用 `--rm`，因此不把它当作交付存储。named volume 也不适合本题：它由 Docker 管理，不能直接对应调用者传入的任意宿主机输入和报告路径。

### 1.2 工具选择

Docker 同时固定了 Linux 用户态、编译器、源码构建步骤和默认入口，并用 bind mount 把变化的数据留在运行时；因此成员只需 Docker 和仓库即可复现。Conda 主要描述包环境，不能自然交付一个隔离的系统层、入口命令和宿主机文件挂载契约，且仍依赖宿主机编译器或编译工具链的处理方式。完整虚拟机虽然隔离更强，但镜像体积、启动时间和分发成本都更高，也会把不属于本程序的系统维护责任一起交付。

### 1.3 可观察验收条件

1. `bash scripts/build.sh` 成功退出，并且镜像名为 `eesast-hw2026-loglens`。
2. `docker run --rm eesast-hw2026-loglens --version` 的最后一行是 `loglens 1.0`。
3. 两份 fixture 分析分别生成契约中的五行报告；第二次运行前后镜像 ID 相同。
4. 输入文件分析前后的 SHA-256 相同，说明只读挂载没有改写输入。
5. 带空格的输入和报告路径成功工作，且 `docker ps -a` 不留下停止容器。
6. 用 `docker run --entrypoint sh ... find` 搜索镜像时找不到两份 fixture，说明运行时日志没有进入镜像。
7. 参数不足或输入不存在时脚本返回非零状态。

## 2. 镜像构建

### 2.1 构建上下文

`scripts/build.sh` 将仓库根目录作为 build context，并用 `--file docker/Dockerfile` 指定 Dockerfile。Dockerfile 中的 `COPY` 源路径相对于 context 根目录，而不是相对于 Dockerfile 所在的 `docker/` 目录，因此只复制 `src/loglens.cpp`。`.dockerignore` 明确排除 `.git`、`fixtures/`、`reports/`、`audit/`、`tests/`、环境变量文件、说明文档和脚本；这些内容既不是编译输入，也不应进入镜像。

### 2.2 构建期与运行期

构建期执行 `FROM gcc:14-bookworm`、复制源码并运行 `g++`，生成 `/usr/local/bin/loglens`，同时把它设为 exec-form `ENTRYPOINT`。运行期才通过 `docker run` 挂载某一份日志和报告目录，并把两个容器路径作为程序参数传入。更换日志只改变 bind mount 的源文件，镜像内容和 ID 不变，所以不需要重新构建。

### 2.3 镜像证据

正式构建证据：

```text
bash scripts/build.sh
docker image inspect --format '{{.Id}}' eesast-hw2026-loglens
docker run --rm eesast-hw2026-loglens --version
```

本机的 Docker Client/Server 均为 29.6.2，Docker Engine 为 linux/x86_64。2026-08-11 使用 `gcc:14-bookworm` 正式构建成功，镜像 ID 为 `sha256:614006b739f0b21c431413e8c35f4a813e1d9eb63caabb96fd55f15db0cfc8fe`，创建时间为 `2026-08-11T08:21:27.613315084Z`；`--version` 输出为 `loglens 1.0`。运行 `bash tests/verify.sh` 的最终结果为 `36 passed, 0 failed`，退出码为 0。

## 3. 运行时数据流

### 3.1 数据流

```text
宿主机 input.log --(只读 bind mount)--> /data/input.log
                                           |
                                    /usr/local/bin/loglens
                                           |
宿主机 reports/ <--(可写 bind mount)-- /data/reports/report.txt
```

`analyze.sh` 为单个输入文件使用 `readonly` 挂载，为报告所在目录使用可写挂载，并以 `--rm` 启动临时容器。脚本会规范化目录、引用每一个路径参数，并在 Git Bash 中设置 `MSYS_NO_PATHCONV=1`，防止 `/data/...` 被宿主机 shell 改写。

### 3.2 不变量

正式镜像验证结果如下：两次分析的退出码均为 0；alpha 报告为 `total=6/info=2/warning=2/error=2/other=0`，beta 报告为 `total=5/info=1/warning=1/error=1/other=2`；beta 的带空格输入和报告路径成功。两份输入的 SHA-256 保持不变：alpha 为 `341D6B268AA4CE186E68993DC9C79D7C0A0F45C428F912C0FC26C1120914F279`，beta 为 `443A1EA70ED5229CB72E84E1A166719C2268FEAECA71927CF471D99DFC0B42E6`。两次分析前后镜像 ID 保持为 `sha256:614006b739f0b21c431413e8c35f4a813e1d9eb63caabb96fd55f15db0cfc8fe`，输入未被修改，镜像内搜索 fixture 返回空。自动验收汇总为 `36 passed, 0 failed`，退出码为 0。

### 3.3 失败行为

参数不足时脚本打印用法并返回 2；不存在的输入在启动 Docker 前被检查并返回 2。报告目录无法创建或 Docker 无法写入挂载目录时，`mkdir` 或 `docker run` 失败，由 `set -euo pipefail` 保证脚本返回非零。输入路径与报告路径相同也会被脚本拒绝，避免可写报告挂载绕过输入只读挂载。

本机实际验证了前两项：参数不足退出 2，不存在输入退出 2；两次成功分析和报告写回也均已验证。

## 4. 可复现性结论

另一位同学获得仓库后，应依次执行：

```bash
bash scripts/build.sh
docker run --rm eesast-hw2026-loglens --version
bash scripts/analyze.sh fixtures/team-alpha.log reports/alpha.txt
bash scripts/analyze.sh "fixtures/team beta.log" "reports/beta report.txt"
bash tests/verify.sh
```

仍依赖宿主机的条件是 Docker Desktop/Engine、Linux 容器模式、Bash、可写的仓库目录、能拉取 `gcc:14-bookworm` 的网络，以及当前用户访问 Docker daemon 的权限。Docker 不能替调用者固定注册表可用性、镜像标签未来是否重新指向别的 digest、宿主机文件权限、CPU 架构兼容性或 Docker Desktop 的 WSL 集成配置。

## 5. 可选挑战

未启用多阶段构建或非 root 用户。当前单阶段设计有意保留编译器，因为本题把编译器列为固定环境交付物；增加多阶段或非 root 会改变这一边界，并需要额外验证不同平台上的文件权限。
