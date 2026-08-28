# LogLens 交付报告

> 姓名：姚语涵
>
> 班级：无53
>
> 操作系统与 CPU 架构：Microsoft Windows 11 家庭版 中文版/AMD64
>
> Docker 版本：29.7.2

## 1. 交付边界

### 1.1 数据与环境归属

完成下表。位置从镜像、容器可写层、bind mount、named volume 中选择；不使用的选项也要解释为什么不需要。

| 对象 | 选择的位置 | 管理者 | 进入容器视图的阶段 | 删除容器后是否保留 | 理由 |
| --- | --- | --- | --- | --- | --- |
| 编译器 | 镜像 | 镜像构建过程 | 构建镜像阶段 | 是 | 编译器属于固定构建环境，要打包避免宿主机依赖 |
| `loglens.cpp` | 镜像 | 镜像构建阶段 | 构建镜像阶段 | 是 | 源码是编译生成的唯一输入，应当属于镜像固定资源 |
| `loglens` 可执行程序 | 镜像 | 镜像构建阶段 | 构建镜像阶段 | 是 | 作为容器默认入口 |
| 输入日志 | bind mount | 宿主机 | 容器运行阶段 | 否 | 输入日志是外部数据，不应包含在镜像中 |
| 输出报告 | named volume | 容器运行阶段 | 容器运行阶段 | 是 | 报告是容器的输出，需要持久化存储 |

### 1.2 工具选择

为什么这项交付使用 Docker？只发送 Conda 环境或完整虚拟机分别会增加什么缺口或代价？

* 使用Docker原因：Docker可以将应用以及其依赖的用户态文件系统、运行环境封装为只读模板，来提高实现跨平台复现的可能。
*  *Conda缺口和代价*：仅管理包与 Python/C++ 依赖环境，不提供进程、网络和文件系统的隔离边界，程序仍会受到宿主机系统C库版本或环境变量的影响。
*  *完整虚拟机缺口和代价*：需要更大的存储空间和更长的启动时间，且虚拟机的配置和管理复杂度较高。
### 1.3 可观察验收条件

写出至少四条可通过退出状态、输出、文件、镜像 ID 或镜像内容验证的条件。

*镜像构建并输出版本：执行bash scripts/build.sh后生成镜像，然后运行docker run --rm eesast-hw2026-loglens --version输出loglens 1.0且返回状态码0。
*只读保护验证：以只读Bind Mount传入的日志文件在分析前后，其宿主机上的MD5哈希值完全保持一致。
*镜像复用与不重构：连续调用两次scripts/analyze.sh分析不同日志，用docker inspect观察到的镜像ID和创建时间无任何变化。
*支持空格路径：包含空格的路径可以正确处理，退出状态码0.
## 2. 镜像构建

### 2.1 构建上下文

build context 是什么？Dockerfile 在哪里？`COPY` 的源路径由什么决定？`.dockerignore` 排除了哪些内容，为什么？
* build context：构建镜像时候传给Docker的目录，COPY指令只能访问其中的内容。
* Dockerfile位置：位于仓库根目录下的Dockerfile文件。
* COPY源路径决定：COPY指令的源路径是相对于build context的路径。
* .dockerignore排除内容：排除了.git、.gitignore、README.md、REPORT.md、scripts目录和build.sh文件，原因是这些文件不需要包含在镜像中，减少镜像体积和构建时间。

### 2.2 构建期与运行期

哪些动作发生在构建期，哪些发生在每次容器运行时？为什么分析新日志不需要重新构建？

* 构建：从Docker Hub拉取基础镜像，创建工作目录，复制源码到镜像，执行g++编译生成可执行程序。
* 运行：每次容器运行时，挂载输入日志和输出报告目录，执行loglens程序分析日志并生成报告。
* 分析新日志不需要重新构建的原因：loglens程序已经在镜像中编译完成，分析新日志只需要挂载新的输入文件和输出目录即可，无需重新编译或修改镜像。

### 2.3 镜像证据

记录镜像构建结果、`--version` 输出，并说明如何确认运行时日志和报告没有被写入镜像。

镜像构建结果：由于一直出现网络超时，我利用`$env:http_proxy="http://127.0.0.1:7897"``$env:https_proxy="http://127.0.0.1:7897"``docker pull gcc:14-bookworm`将镜像拉取到本地，然后再进行bash scripts/build.sh验证翁，输出：
`(base) PS C:\Users\lenovo\EESAST-hw2026-docker> bash scripts/build.sh
wsl: 检测到 localhost 代理配置，但未镜像到 WSL。NAT 模式下的 WSL 不支持 localhost 代理。
[+] Building 0.2s (9/9) FINISHED                                              docker:default
 => [internal] load build definition from Dockerfile                                    0.0s
 => => transferring dockerfile: 241B                                                    0.0s
 => [internal] load metadata for docker.io/library/gcc:14-bookworm                      0.0s
 => [internal] load .dockerignore                                                       0.0s
 => => transferring context: 102B                                                       0.0s
 => [1/4] FROM docker.io/library/gcc:14-bookworm@sha256:5e927c284bf55a7dc796262e311a07  0.0s
 => => resolve docker.io/library/gcc:14-bookworm@sha256:5e927c284bf55a7dc796262e311a07  0.0s
 => [internal] load build context                                                       0.0s
 => => transferring context: 60B                                                        0.0s
 => CACHED [2/4] WORKDIR /app                                                           0.0s
 => CACHED [3/4] COPY src/loglens.cpp .                                                 0.0s
 => CACHED [4/4] RUN g++ -std=c++17 loglens.cpp -o loglens                              0.0s
 => exporting to image                                                                  0.1s
 => => exporting layers                                                                 0.0s
 => => exporting manifest sha256:537c4b50f2093c469c21e55e52e23f76ba9b17fd4ea22d76bf54a  0.0s
 => => exporting config sha256:1be54b73158ced9c83fc4da4ca18c3bf6f3d3b55320af7a074d8a19  0.0s
 => => exporting attestation manifest sha256:ad6b35e2b4705fec8c59008f46d76a371e69fbf7a  0.0s
 => => exporting manifest list sha256:dc5671bace8c6776919833557be300b5882754326dfed954  0.0s
 => => naming to docker.io/library/eesast-hw2026-loglens:latest                         0.0s
 => => unpacking to docker.io/library/eesast-hw2026-loglens:latest                      0.0s`
 `--version` 输出:
 `(base) PS C:\Users\lenovo\EESAST-hw2026-docker> docker run --rm eesast-hw2026-loglens --version
loglens 1.0`
确认运行时日志和报告没有被写入镜像:运行docker history eesast-hw2026-loglens，可以看到只有 COPY src/loglens.cpp . 层增加了几 KB 体积，无任何日志或报告文件；在不进行卷挂载的情况下启动容器 docker run --rm eesast-hw2026-loglens，容器内不存在任何宿主机运行期生成的 .log 或 .txt 文件。
## 3. 运行时数据流

### 3.1 数据流

用文字或图说明：宿主机输入文件、只读挂载点、容器进程、可写输出目录和宿主机报告之间的关系。

[宿主机输入文件 ($ABS_INPUT)] ──►[容器内文件 /input.log] ──► [容器进程 /app/loglens] ──► [容器内文件 /output_dir/report.txt]── ►[宿主机输出报告 (ABS_REPORT_DIR/REPORT_NAME)]

### 3.2 不变量

给出证据说明：输入未修改、报告在容器删除后仍存在、两份日志使用同一镜像处理、带空格路径可以工作。

输入未修改：分析前后哈希值不变。
`(base) PS C:\Users\lenovo\EESAST-hw2026-docker> wsl md5sum fixtures/team-alpha.log
wsl: 检测到 localhost 代理配置，但未镜像到 WSL。NAT 模式下的 WSL 不支持 localhost 代理。
9942c3e8333911a75be3b86a3f912ace  fixtures/team-alpha.log
(base) PS C:\Users\lenovo\EESAST-hw2026-docker> bash scripts/analyze.sh fixtures/team-alpha.log reports/alpha.txt
wsl: 检测到 localhost 代理配置，但未镜像到 WSL。NAT 模式下的 WSL 不支持 localhost 代理。
(base) PS C:\Users\lenovo\EESAST-hw2026-docker> wsl md5sum fixtures/team-alpha.log
wsl: 检测到 localhost 代理配置，但未镜像到 WSL。NAT 模式下的 WSL 不支持 localhost 代理。
9942c3e8333911a75be3b86a3f912ace  fixtures/team-alpha.log`
报告在容器删除后仍存在：容器利用--rm退出销毁之后，报告文件依然存在：
`(base) PS C:\Users\lenovo\EESAST-hw2026-docker> bash scripts/analyze.sh fixtures/team-alpha.log reports/alpha_test.txt
wsl: 检测到 localhost 代理配置，但未镜像到 WSL。NAT 模式下的 WSL 不支持 localhost 代理。
(base) PS C:\Users\lenovo\EESAST-hw2026-docker> ls -l reports/alpha_test.txt


    目录: C:\Users\lenovo\EESAST-hw2026-docker\reports


Mode                 LastWriteTime         Length Name
----                 -------------         ------ ----
-a----         2026/8/28     19:32             41 alpha_test.txt


(base) PS C:\Users\lenovo\EESAST-hw2026-docker> docker ps -a --filter "ancestor=eesast-hw2026-loglens"
CONTAINER ID   IMAGE     COMMAND   CREATED   STATUS    PORTS     NAMES`
ls 能够正常输出报告文件的大小和修改时间，而 docker ps -a 没有任何对应容器的残留记录，说明数据通过 bind mount 成功持久化存放在宿主机中。
两份日志使用同一镜像处理:(base) PS C:\Users\lenovo\EESAST-hw2026-docker> docker inspect eesast-hw2026-loglens --format '{{.Id}}'
sha256:dc5671bace8c6776919833557be300b5882754326dfed954b6f33513f1cd2c8b
(base) PS C:\Users\lenovo\EESAST-hw2026-docker> bash scripts/analyze.sh fixtures/team-alpha.log reports/alpha.txt
wsl: 检测到 localhost 代理配置，但未镜像到 WSL。NAT 模式下的 WSL 不支持 localhost 代理。
(base) PS C:\Users\lenovo\EESAST-hw2026-docker> bash scripts/analyze.sh "fixtures/team beta.log" "reports/beta.txt"
wsl: 检测到 localhost 代理配置，但未镜像到 WSL。NAT 模式下的 WSL 不支持 localhost 代理。
(base) PS C:\Users\lenovo\EESAST-hw2026-docker> docker inspect eesast-hw2026-loglens --format '{{.Id}}'
sha256:dc5671bace8c6776919833557be300b5882754326dfed954b6f33513f1cd2c8b
带空格可以工作：(base) PS C:\Users\lenovo\EESAST-hw2026-docker> bash scripts/analyze.sh "fixtures/team beta.log" "reports/beta report.txt"
wsl: 检测到 localhost 代理配置，但未镜像到 WSL。NAT 模式下的 WSL 不支持 localhost 代理。
(base) PS C:\Users\lenovo\EESAST-hw2026-docker> echo $?
True
### 3.3 失败行为

输入不存在、报告目录不可写或参数不足时分别应发生什么？至少实际验证其中两项。

报告目录不可写：(base) PS C:\Users\lenovo\EESAST-hw2026-docker> wsl bash scripts/analyze.sh nonexistent.log reports/out.txt
wsl: 检测到 localhost 代理配置，但未镜像到 WSL。NAT 模式下的 WSL 不支持 localhost 代理。
Input file does not exist: nonexistent.log
(base) PS C:\Users\lenovo\EESAST-hw2026-docker> wsl bash -c "echo Exit status: $?"
wsl: 检测到 localhost 代理配置，但未镜像到 WSL。NAT 模式下的 WSL 不支持 localhost 代理。
Exit status: False拒绝执行，显示文件不存在
参数不足：(base) PS C:\Users\lenovo\EESAST-hw2026-docker> wsl bash scripts/analyze.sh
wsl: 检测到 localhost 代理配置，但未镜像到 WSL。NAT 模式下的 WSL 不支持 localhost 代理。
Usage: scripts/analyze.sh <input.log> <report.txt>
(base) PS C:\Users\lenovo\EESAST-hw2026-docker> wsl bash -c "echo Exit status: $?"
wsl: 检测到 localhost 代理配置，但未镜像到 WSL。NAT 模式下的 WSL 不支持 localhost 代理。
Exit status: False异常退出

## 4. 可复现性结论

另一位同学只获得仓库时，应按什么顺序重建和验证？列出仍依赖宿主机的条件，以及 Docker 不能替你固定的外部因素。

1. **准备宿主机环境**：
   确保宿主机已安装 Docker / Docker Desktop，且 Docker 守护进程处于运行状态（Windows 环境下确保 WSL2 后端已启动）。
2. **构建镜像**：
   在仓库根目录下运行构建脚本：
   ```bash
   bash scripts/build.sh
## 5. 可选挑战

未完成可留空。若完成，说明它改变了什么边界、如何验证，以及是否引入新的平台假设。
