# AI 方案审查

不要只写“错误”或给出修复后的命令。每项结论都要包含设计、假设、风险或失败阶段、修改和证据。

## 1. 方案建立的对象模型

用一张表或一段数据流说明该方案把程序、编译器、输入日志和报告分别放在何处。

TODO

## 2. 逐项审查

至少审查以下方面：

| 检查对象 | 观察到的设计 | 隐含假设 | 风险或失败阶段 | 我的修改 | 验证证据 |
| --- | --- | --- | --- | --- | --- |
| 基础镜像标签 | TODO | TODO | TODO | TODO | TODO |
| build context 与 `COPY` | TODO | TODO | TODO | TODO | TODO |
| 固定程序与运行时数据 | TODO | TODO | TODO | TODO | TODO |
| `CMD` 的 exec form | TODO | TODO | TODO | TODO | TODO |
| 输入挂载权限 | TODO | TODO | TODO | TODO | TODO |
| 宿主机暴露范围 | TODO | TODO | TODO | TODO | TODO |
| 路径引用 | TODO | TODO | TODO | TODO | TODO |

## 3. 阶段顺序

如果直接执行 `audit/proposal/run.sh`，最先出现的失败是什么？修复它之后还会出现什么？按构建期和运行期说明顺序。

TODO

## 4. 最终判断

哪些设计可以保留，哪些必须修改，哪些只是优化而不是正确性要求？说明判断依据。

TODO
