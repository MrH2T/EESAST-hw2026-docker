# LogLens 交付报告

> 姓名：曹烜赫 
>
> 班级：无55
>
> 操作系统与 CPU 架构：x64架构
>
> Docker 版本：Docker version 29.7.2, build a7dcaa6

## 1. 交付边界

### 1.1 数据与环境归属

完成下表。位置从镜像、容器可写层、bind mount、named volume 中选择；不使用的选项也要解释为什么不需要。

| 对象 | 选择的位置 | 管理者 | 进入容器视图的阶段 | 删除容器后是否保留 | 理由 |
| --- | --- | --- | --- | --- | --- |
| 编译器 | 镜像 | 镜像的构建者 | 由Dockerfile build为镜像的阶段的FROM语句 | 不保留 | 属于固定环境，应进入镜像 |
| `loglens.cpp` | 镜像 | 镜像的构建者 | build阶段的COPY 相应文件的阶段 | 不保留 | 属于固定环境，应进入镜像 |
| `loglens` 可执行程序 | 镜像 | 镜像的构建者 | build阶段的RUN g++ 上述cpp的阶段 | 不保留 | 属于固定环境，应进入镜像 |
| 输入日志 | bind mount | 镜像的使用者 | 容器的使用阶段 | 保留 | 宿主机要修改输入日志并实时让容器内看到修改，必须放到bind mount |
| 输出报告 | bind mount | 镜像的使用者 | 容器的使用阶段 | 保留 | 需要放到宿主机的指定目录下 |

容器可写层未使用：因为本次任务要求删除容器后也能保留数据，而该层会在容器删除后一并被删除，所以不使用。

named volume未使用：named volume需要用docker管理，但是本次任务要求放到宿主机的指定路径下。

### 1.2 工具选择

为什么这项交付使用 Docker？只发送 Conda 环境或完整虚拟机分别会增加什么缺口或代价？

为何使用Docker：是因为本次任务的量级不必使用虚拟机，但是存在文件权限管理，入口命令等等Conda做不到的事情。

Conda的缺点：无法管理文件权限（例如让输入日志只读），无法进行进程的隔离。

虚拟机的缺点：太过于重量级，体积过大，CPU与内存资源消耗过高，且虚拟机的文件（输入日志，输出报告）与宿主机的交流较为困难。

### 1.3 可观察验收条件

写出至少四条可通过退出状态、输出、文件、镜像 ID 或镜像内容验证的条件。

1. loglens --version，在标准输出流输出loglens 1.0。除此之外的情况下，loglens面对任何非3个argv的命令行输入，都应当在标准错误流输出Usage: loglens <input.log> <report.txt> 。如果第一个参数input.log不存在，则在标准错误流输出Cannot open input:<input.log>，否则正常解析。如果report.txt因为期望的目录不可写等原因无法打开，则在标准错误流输出Cannot open output:<report.txt>，否则正常输出解析结果。

2. 在新的容器中，find . -name fixtures与find . -name reports均不应当返回任何结果。

3. 执行 bash scripts/build.sh 返回 0，并且能够通过 docker image inspect eesast-hw2026-loglens 获得镜像 ID。记录第一次分析前和第二次分析后的镜像 ID，两次 ID 相同，证明更换日志没有重新构建镜像。

4. 删除容器后，用宿主机的记事本可以打开报告，路径和内容均不改变。

## 2. 镜像构建

### 2.1 构建上下文

build context 是什么？Dockerfile 在哪里？`COPY` 的源路径由什么决定？`.dockerignore` 排除了哪些内容，为什么？

构建上下文文件夹为EESAST-hw2026-docker，Dockerfile在.\docker\Dockerfile，COPY源路径由其第一个参数给定，.dockerignore采用白名单+黑名单，只保留docker/
docker/Dockerfile
src/
src/loglens.cpp
.dockerignore
并排除.git/
fixtures/
reports/
audit/
tests/
.env
.env.*
*.env

### 2.2 构建期与运行期

哪些动作发生在构建期，哪些发生在每次容器运行时？为什么分析新日志不需要重新构建？

构建期发生以下内容：首先复制一份loglens.cpp到/opt/loglens/src/loglens.cpp，然后用给定的gcc:14-bookworm中的g++编译该文件并给把.exe文件放到/usr/local/bin/loglens，然后把入口点设为"/usr/local/bin/loglens"。

分析新的日志只是改变了输入docker容器中loglens.exe的输入文件，不会改变容器内部的任何状态。所以不需要重新构建，可以复用。

### 2.3 镜像证据

记录镜像构建结果、`--version` 输出，并说明如何确认运行时日志和报告没有被写入镜像。

镜像构建结果：PS C:\Users\16591\Desktop\summer\dockerHomework\EESAST-hw2026-docker> bash scripts/build.sh      
wsl: 检测到 localhost 代理配置，但未镜像到 WSL。NAT 模式下的 WSL 不支持 localhost 代理。
[+] Building 2.0s (9/9) FINISHED                                                     docker:default
 => [internal] load build definition from Dockerfile                                           0.0s
 => => transferring dockerfile: 259B                                                           0.0s
 => [internal] load metadata for docker.io/library/gcc:14-bookworm                             0.1s
 => [internal] load .dockerignore                                                              0.1s
 => => transferring context: 246B                                                              0.0s
 => [1/4] FROM docker.io/library/gcc:14-bookworm@sha256:5e927c284bf55a7dc796262e311a0703344f6  0.3s
 => => resolve docker.io/library/gcc:14-bookworm@sha256:5e927c284bf55a7dc796262e311a0703344f6  0.0s
 => [internal] load build context                                                              0.2s
 => => transferring context: 1.66kB                                                            0.1s
 => [2/4] WORKDIR /opt/loglens                                                                 0.0s
 => [3/4] COPY src/loglens.cpp ./src/loglens.cpp                                               0.0s
 => [4/4] RUN g++ -std=c++17 -O2 -Wall -Wextra -pedantic     ./src/loglens.cpp -o /usr/local/  0.8s
 => exporting to image                                                                         0.4s
 => => exporting layers                                                                        0.2s
 => => exporting manifest sha256:9c19722c6613081c5a2f510501e2fea56748a116b70430f1b6639646532f  0.0s
 => => exporting config sha256:1dfd63cbaef89cb279f14e5d4a8fa7a3b2d098ab34046cd681d53d369c62c6  0.0s
 => => exporting attestation manifest sha256:bf477aad4934c1a4d0144a6418582af7ea83617dd67a57db  0.0s
 => => exporting manifest list sha256:f926bc067f6595cd936580b498160adb5bf5d1e1b164724d3240a2c  0.0s
 => => naming to docker.io/library/eesast-hw2026-loglens:latest                                0.0s
 => => unpacking to docker.io/library/eesast-hw2026-loglens:latest                             0.1s

 --version输出：PS C:\Users\16591\Desktop\summer\dockerHomework\EESAST-hw2026-docker> docker run --rm eesast-hw2026-loglens --version
loglens 1.0

.dockerignore 排除了 fixtures/ 和 reports/，且 Dockerfile 只复制 src/loglens.cpp，因此日志和报告没有在构建阶段进入镜像。运行分析时，analyze.sh 将单个输入日志以只读 bind mount 挂载到 /input.log，将宿主机报告目录以可写 bind mount 挂载到 /reports。Bind mount 只影响本次容器的文件系统视图，不会修改镜像；写入 /reports 的结果实际保存在宿主机中。容器使用 --rm，运行结束后容器可写层也会被删除。

## 3. 运行时数据流

### 3.1 数据流

用文字或图说明：宿主机输入文件、只读挂载点、容器进程、可写输出目录和宿主机报告之间的关系。

宿主机输入日志放到了readonly的bind mout里，从而被容器内的进程读取，然后进程写入了输出的bind mount目录，从而在宿主机的目录中也能看到。

### 3.2 不变量

给出证据说明：输入未修改、报告在容器删除后仍存在、两份日志使用同一镜像处理、带空格路径可以工作。

PS C:\Users\16591\Desktop\summer\dockerHomework\EESAST-hw2026-docker> docker image inspect --format '{{.Id}}' eesast-hw2026-loglens
sha256:f926bc067f6595cd936580b498160adb5bf5d1e1b164724d3240a2c94d5325b0
PS C:\Users\16591\Desktop\summer\dockerHomework\EESAST-hw2026-docker> bash scripts/analyze.sh fixtures/team-alpha.log reports/alpha.txt         
wsl: 检测到 localhost 代理配置，但未镜像到 WSL。NAT 模式下的 WSL 不支持 localhost 代理。
PS C:\Users\16591\Desktop\summer\dockerHomework\EESAST-hw2026-docker> cat reports/alpha.txt            
total=6                                  
info=2
warning=2
error=2
other=0
PS C:\Users\16591\Desktop\summer\dockerHomework\EESAST-hw2026-docker> docker image inspect --format '{{.Id}}' eesast-hw2026-loglens
sha256:f926bc067f6595cd936580b498160adb5bf5d1e1b164724d3240a2c94d5325b0
PS C:\Users\16591\Desktop\summer\dockerHomework\EESAST-hw2026-docker> bash scripts/analyze.sh "fixtures/team beta.log" "reports/beta report.txt"
wsl: 检测到 localhost 代理配置，但未镜像到 WSL。NAT 模式下的 WSL 不支持 localhost 代理。
PS C:\Users\16591\Desktop\summer\dockerHomework\EESAST-hw2026-docker> cat "reports/beta report.txt"    
total=5                                  
info=1
warning=1
error=1
other=2
PS C:\Users\16591\Desktop\summer\dockerHomework\EESAST-hw2026-docker> docker image inspect --format '{{.Id}}' eesast-hw2026-loglens
sha256:f926bc067f6595cd936580b498160adb5bf5d1e1b164724d3240a2c94d5325b0

三次的sha256值均未发生改变，说明采用了同一个容器。

### 3.3 失败行为

输入不存在、报告目录不可写或参数不足时分别应发生什么？至少实际验证其中两项。

输入不存在：应当在标准错误流中报错：Input file does not exist
PS C:\Users\16591\Desktop\summer\dockerHomework\EESAST-hw2026-docker> bash scripts/analyze.sh "fixtures/team gamma.log" "reports/gamma report.txt"
wsl: 检测到 localhost 代理配置，但未镜像到 WSL。NAT 模式下的 WSL 不支持 localhost 代理。
Input file does not exist: fixtures/team gamma.log

参数不足：PS C:\Users\16591\Desktop\summer\dockerHomework\EESAST-hw2026-docker> bash scripts/analyze.sh "fixtures/team beta.log"                     
wsl: 检测到 localhost 代理配置，但未镜像到 WSL。NAT 模式下的 WSL 不支持 localhost 代理。
Usage: scripts/analyze.sh <input.log> <report.txt>

## 4. 可复现性结论

另一位同学只获得仓库时，应按什么顺序重建和验证？列出仍依赖宿主机的条件，以及 Docker 不能替你固定的外部因素。

如果只获得了我的repo，则重建顺序如下：
0. docker pull gcc:14-bookworm
1. bash scripts/build.sh
2. bash scripts/analyze.sh fixtures/team-alpha.log reports/team-alpha.txt

仍需要宿主机的CPU等硬件条件。


## 5. 可选挑战

未完成可留空。若完成，说明它改变了什么边界、如何验证，以及是否引入新的平台假设。
