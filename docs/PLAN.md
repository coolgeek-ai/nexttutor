# nexttutor AI 扩展包：完整修改方案

*v3 · 2026-12-12 · P0/P1 完成、P2 进行中 · 基线：nexttutor 3.0（6113 行，20 章，104 课）*

## 1. 目标与硬性约束

| 学完 | 得到 |
| --- | --- |
| 仅核心 20 章 | 与现在完全一致：可构建、可部署、可验收的 Next.js 站点，不需要任何 AI 密钥 |
| 核心 + AI 扩展包 | 同一站点增加 AI 能力（站内问答、自然语言转表单、工具调用），同样可构建、部署、验收 |

硬性约束：

1. **C1 核心零回归**：未启用扩展包时，课程列表、判题、`--selftest` 结果与 3.0 逐项一致（用黄金文件比对）。
2. **C2 只增不改**：核心课程文本和判题表达式一律不改；对核心的修改仅限第 4 节列出的“接缝”。
3. **C3 无密钥可构建可部署**：启用扩展包但未配置任何 AI 密钥时，`gates`、`/api/health`、部署、`verify-live` 全部照常通过。
4. **C4 判题不调用模型**：只看文件、依赖、schema、测试与本地响应，学员没有余额也能通过。
5. **C5 密钥沿用现有机制**：只进 `accounts.env`，不进项目与 git。
6. **C6 版本集中管理**：AI 相关版本与模型名全部放进 `V_*` 变量，写课当天联网核对并标注日期。

## 2. 现状核实

**已读过代码确认的：**

- 课程是声明式 DSL：`chapter` + `add`。章节标题须符合 `L<n> 篇名 · <章号> 标题`；`chapter()` 里篇号目前只映射 1/2/3（约第 70 行），L4 需要补。
- 进度按课名记录（3.0），旧版下标有 `legacy_id` 兼容。所以新增课程不会破坏进度，但**课名一旦发布，不可改名、不可重名**。
- 练习环境里的命令会以子进程重新调用脚本（`$TT_ENGINE --lesson` 等），所以扩展包必须在每次调用时都能被加载。
- `CATALOG` 格式为 `KEY|服务|说明|是否机密|是否写入.env.local`；`PROD_*` 项不写入本地 .env。
- `--selftest` 使用一次性沙盒，带 npm/npx/gh/curl/docker 模拟层和 `NT_DB_PROBE` 数据库探针；`--real` 做真实构建。
- 项目已具备 AI 篇所需的底座：Zod、Server Action、Neon + Drizzle、Turnstile 校验函数、`/api/health`、三个平台的部署。
- 脚本里目前没有 LLM 相关课程，只有一课 AGENTS.md。

**尚未核实、P0 阶段必须读完的：**

| 待核实 | 位置 | 为什么重要 |
| --- | --- | --- |
| `cmd_pushenv` 如何枚举生产变量 | 约 1024 行 | 决定 PROD\_ 的 AI 密钥能否自动推送，还是需要钩子 |
| `cmd_verify_live` 的扩展点 | 约 1124 行 | 追加 AI 端点验收 |
| `pick_start`、`--level` 解析 | 约 529 行 | 支持 `--level 4` |
| `TT_ENGINE` 是脚本本体还是副本 | 启动部分 | 若是副本，扩展包路径必须用绝对路径 |
| `welcome_extra` / `finish_extra` 与最后一课机制 | 678–690、约 4960 行 | 结尾课如何排在扩展包之后；已通关学员后启用时的行为 |
| 第 13 章 `drizzle.config.ts` 的 schema 路径 | 约 2700 行 | 新表是否需要改配置 |
| 第 18 章攻略内容的位置与格式 | 3837–4394 行 | RAG 语料来源 |
| 第 19 章的安全头 / CSP / proxy | 4394–4968 行 | 流式接口是否被拦 |
| `gates`、`src_fp` | 135–154 行 | 新增源码会让旧的 gates 戳失效，课文要提醒重跑 |

## 3. 总体架构

```
nexttutor              核心（升为 3.1）
nexttutor-pack-ai      AI 扩展包（独立版本号）
```

- **发现路径**：与主脚本同目录 → `~/.config/nexttutor/packs/`。
- **启用状态**：写入 `~/.config/nexttutor/packs.env`（`PACKS="ai"`），环境变量 `NT_PACKS` 可覆盖（自测用）。**不写进项目目录**。
- **兼容检查**：扩展包声明 `PACK_CORE_MIN`，核心版本不够就拒绝加载并给出提示。

**发布形态**：开发期为两个文件；发布时由构建脚本把扩展包嵌入主脚本，生成单文件版本。单文件版默认不启用扩展包，运行 `pack enable ai` 后激活；两种形态使用同一套 T1–T3 验证。

扩展包契约（函数名约定 `pack_<id>_<hook>`，核心在固定位置调用，函数不存在就跳过）：

| 约定 | 用途 |
| --- | --- |
| `PACK_ID / PACK_NAME / PACK_VERSION / PACK_CORE_MIN` | 元数据与兼容性 |
| `pack_ai_catalog` | 追加 `CATALOG+=(…)` |
| `pack_ai_lessons` | 用 `chapter` / `add` 定义课程 |
| `pack_ai_docs` / `pack_ai_doctor` | 追加文档索引、体检项 |
| `pack_ai_verify_live` | 追加线上验收项 |
| `pack_ai_selftest_setup` | 向自测沙盒注册模拟 |

**加载时机**：脚本自上而下执行，定义完核心 CATALOG 与辅助函数后加载元数据钩子；课程插在核心最后一课（“输入 go 结束”）之前，终点仍然是 go。

**兼容行为**：启用后新课显示为“第四篇”，`--level 4` 直达；已通关核心的学员后启用时，`pack enable ai` 提示运行 `nexttutor --level 4`；停用不删除项目文件，进度保留。

## 4. 核心脚本改动清单（接缝）

| # | 位置 | 改动 | 未启用时 |
| --- | --- | --- | --- |
| S1 | 文件头用法、`NT_VERSION` | 版本升 3.1；补充 `packs`、`pack`、`--level 4`、`--selftest --pack` 说明 | 仅文档 |
| S2 | `chapter()` 约 70 行 | `case` 增加 `4) cn=四` | 不触发 |
| S3 | 新增 `cmd_packs` / `cmd_pack` / `load_packs` | 列出、启用、停用、兼容检查 | 无输出 |
| S4 | `CATALOG` 定义之后 | 调用 catalog 钩子 | 无 |
| S5 | `cmd_docs`、`cmd_doctor`、`cmd_pushenv`、`cmd_verify_live` | 末尾遍历已启用扩展包的钩子；若 pushenv 硬编码变量名，改为同时读取 CATALOG 的 PROD\_ 项 | 无 |
| S6 | 最后一课之前 | 调用 lessons 钩子；`welcome_extra` / `finish_extra` 显示扩展包状态 | 无 |
| S7 | `--selftest` | 支持 `--pack ai`；沙盒提供扩展点；模拟层增补 AI 端点与数据库探针 | 与 3.0 相同 |
| S8 | `pick_start` / `--level` | 接受 4 | 无 |

核心改动预计不到 150 行，且全部在条件分支里。

## 5. 扩展包课程设计（第四篇，第 21–25 章，约 24 课）

**第 21 章 接入模型（5 课）**

1. 启用扩展包并配置密钥：`conf_get` 已有对应密钥，或 `.env.local` 含 `AI_PROVIDER`
2. 安装 AI SDK 与厂商适配包：用 `pkg` 判断依赖
3. 模型配置模块（默认 anthropic，按 AI\_PROVIDER 切换） `src/ai/model.ts`：`server-only`、惰性初始化、缺密钥抛出明确的 `AiDisabledError`
4. 流式聊天接口 `/api/ai/chat`：Zod 校验请求体，限制消息数与长度，缺密钥返回 503
5. 聊天页 `/ask`：禁用时显示“功能未启用”，不影响其他页面

**第 22 章 结构化输出（4 课）**

行程需求 schema（Zod）→ 自然语言抽取为结构化对象 → 页面“描述需求，预填现有询价表单”（**只预填，不自动提交**）→ 用模拟模型写单元测试

**第 23 章 RAG（5 课）**

pgvector 扩展与 `guide_chunks` 表迁移 → 攻略内容切块与摄取脚本 → 检索函数 → 带引用来源的问答（回答必须附出处）→ 降级路径：没有嵌入密钥时用 Postgres 全文检索

**第 24 章 工具调用（4 课）**

只读工具（查线路、报价区间，Zod 校验入参）→ 步数上限与超时 → `prepare_lead` 草稿工具（**不直接写库**，交给用户在现有表单确认提交，沿用 Turnstile）→ 选修：MCP

**第 25 章 评估 · 安全 · 上线（6 课）**

评估集与 `npm run eval`（独立于 `gates`，因为耗费用且需要密钥）→ 提示注入用例 → 预算与限流（`ai_usage` 表：每日 token 上限、按 IP/会话限速）→ Turnstile 复用与会话令牌 → 隐私与合规说明（联系方式不送入模型，AI 内容标注）→ 上线：`pushenv` 推送 PROD 密钥、重新部署、`verify-live` 通过

**项目新增文件（全部放独立路径）**

`src/ai/{model,rag,tools,schemas,budget}.ts` · `src/app/ask/page.tsx` · `src/app/api/ai/chat/route.ts` · `src/components/ai/ChatBox.tsx` · `src/db/ai-schema.ts` + 迁移 · `scripts/ingest-guides.ts` · `evals/` · `vitest.evals.config.ts`

对核心文件**只做追加**：`.env.example`、`package.json`（依赖与 scripts）、导航链接（单独一课）。

## 6. 零回归设计规则（课文代码必须遵守）

1. 模型客户端只在请求处理函数内创建，**模块顶层不读密钥、不抛错**，保证 `next build` 无密钥也能通过。
2. AI 路由只用 `await connection()` 声明请求期内容，**不写 `export const runtime`**（核心开着 Cache Components，实测写了构建直接失败；Node.js 本来就是默认运行时）。
3. 缺密钥统一返回 `503 {"error":"ai_disabled"}`；页面显示提示，不报错。
4. `/api/health` 保持核心实现不变，**不得依赖 AI 表或密钥**。
5. 新表只通过新迁移文件创建，核心表 `leads` 不动；迁移失败不影响核心功能。
6. AI 代码引入 `server-only`；密钥不加 `NEXT_PUBLIC_` 前缀。
7. 模型输出一律当作不可信文本渲染，禁用 `dangerouslySetInnerHTML`。
8. AI 单元测试全部用模拟模型并进入 `gates`；真实模型调用只出现在 `npm run eval`。

## 7. 密钥、版本与多厂商

新增 CATALOG 条目（本地与 `PROD_` 各一份）：

| 键 | 说明 |
| --- | --- |
| `AI_PROVIDER` | 默认 anthropic；可切换 openai / deepseek |
| `AI_MODEL` | 默认 Claude 系列；具体型号以写课当天官方模型列表为准 |
| `ANTHROPIC_API_KEY` / `OPENAI_API_KEY` / `DEEPSEEK_API_KEY` | 默认只需 ANTHROPIC\_API\_KEY；切换厂商时配置对应密钥 |
| `AI_EMBED_PROVIDER` / `AI_EMBED_API_KEY` | 嵌入模型；默认 voyage，可切换 openai（见下） |
| `AI_DAILY_TOKEN_BUDGET` | 每日预算上限，默认取保守值 |

**嵌入模型注意**：Claude 没有自家的 embeddings 接口，官方文档推荐搭配第三方（如 Voyage），写课时需再核实；默认嵌入厂商取 Voyage，可切换 OpenAI。所以第 23 章主线用“嵌入厂商 + pgvector”，同时提供“全文检索降级”，学员只有一个对话模型密钥也能过关。

`V_*` 新增：AI SDK、厂商适配包、pgvector、模型默认名；沿用 3.0 的“唯一来源”原则，并标注核对日期。

## 8. 验证方案

| 档 | 内容 | 通过标准 |
| --- | --- | --- |
| T1 核心基线 | 未启用扩展包：`--list`、`--selftest`、`--selftest --real` | 与 3.0 黄金文件逐项一致 |
| T2 扩展离线 | `--selftest --pack ai`：每课先反向检查（做题前判不通过）→ 参考解 → 判题通过 | 约 24 课全绿 |
| T3 无密钥隔离 | 启用扩展包、不配任何 AI 密钥，`--real` 构建 | 构建通过；`/api/health` 为 ok；`/api/ai/chat` 返回 503；`/ask` 显示未启用 |
| T4 真实模型冒烟（手工，不进 CI） | 配真实密钥，跑一遍问答、结构化、工具调用、评估集 | 功能可用，预算限制生效 |
| T5 三平台 | Vercel / Netlify / Cloudflare 各部署一次 | Vercel 必须通过；其余通过或在课文标注限制 |
| 脚本自检 | `bash -n`、shellcheck、zsh 练习 shell 下运行 | 无新增告警 |

**发布形态与厂商覆盖**：构建脚本产出的单文件版要重新跑 T1–T3，结果须与分离版一致。T4 以 Claude 为默认全量验证，OpenAI 与 DeepSeek 各做一轮冒烟。

## 9. 实施阶段（粗估）

| 阶段 | 内容 | 验收 | 估时 |
| --- | --- | --- | --- |
| P0 勘察 | 读完第 2 节待核实项；联网核对各库版本；确定模型默认值 | 形成核实记录，更新本方案 | 0.5 天 |
| P1 接缝 | 完成 S1–S8，空扩展包可加载 | T1 全绿（零回归） | 1 天 |
| P2 样例章 | 写完第 21 章并适配自测 | 第 21 章 T2/T3 通过，交你审阅 | 1.5 天 |
| P3 其余章 | 第 22–25 章 | T2 全绿 | 3–4 天 |
| P4 上线链路 | pushenv、verify-live、三平台 | T3/T5 通过 | 1 天 |
| P5 收尾 | 文档索引、doctor、构建脚本合并单文件、版本发布 3.1 | T1–T3 在分离版与合并版上复跑 | 1 天 |

合计约 8–9 个工作日（粗估，P0 之后会修正）。

## 10. 风险与对策

| 风险 | 对策 |
| --- | --- |
| AI SDK 与模型迭代快，课文代码过期 | 版本集中在 `V_*`；每次发布前重跑 T2/T3，T4 定期复核 |
| 学员密钥被刷、费用失控 | 默认预算上限、限流、Turnstile；课文先讲预算再讲功能 |
| 提示注入与越权 | 工具以只读为主，写操作只出草稿由人确认；Zod 校验所有工具入参 |
| Cloudflare / Netlify 对流式与 Node API 的支持不同 | 先保证 Vercel；其余平台实测后在课文标注 |
| 已通关学员后启用扩展包的进度问题 | P0 核实最后一课机制，T1 增加该场景用例 |
| 个人信息与合规 | 联系方式不送入模型；AI 内容标注；课文保留合规一课 |
| 脚本继续膨胀 | 扩展包独立文件，核心增量控制在 150 行内 |

## 11. 已确认的决策

1. **默认对话模型**：Claude（`AI_PROVIDER=anthropic`），同时支持切换到 OpenAI、DeepSeek；非默认厂商按冒烟测试级别支持。
2. **嵌入方案**：嵌入厂商 + pgvector 为主线（默认 Voyage，可切换 OpenAI），Postgres 全文检索作降级路径。
3. **分发形式**：开发期独立文件；发布时由构建脚本合并为单文件，保持“一个文件即可运行”的体验。
4. **平台范围**：首发保证 Vercel；Netlify 与 Cloudflare 按实测结果在课文中标注限制。
5. **篇章归属**：作为独立的“第四篇”。

## 12. P0 核实记录（2026-12-12，已读代码并实测）

| 待核实 | 结论 | 对方案的影响 |
| --- | --- | --- |
| `TT_ENGINE` | 是 `$WORK/engine.sh` **临时副本**，练习 shell 每次命令都重新调用它 | 扩展包不能靠“脚本同目录”发现。已实现：会话启动时把已启用扩展包复制进 `$WORK/packs`，并固定 `NT_PACKS` / `NT_PACK_SRC` |
| `cmd_pushenv` | 用写死的 `PUSH_MAP`；`prod_check` 对 `PROD_KEYS` 全部必填 | 新增类型 `osec`（可选机密，没配置不推送）与 `pushmap` 钩子；AI 变量不进 `PROD_KEYS`，不影响“无密钥可部署” |
| `cmd_verify_live` | 在 `rm -rf "$VL_TD"` 之前可插钩子，`vl_ok/vl_bad/vl_get` 可直接用 | 已加 `verify_live` 钩子 |
| `--level` | 在 `tutor_main` 解析，不在 `pick_start` | S8 改到 `tutor_main` |
| 最后一课 | “🏆 选修路线 (了解)”是终点 | 扩展包课程插在它之前；启用后它显示在最后一章下（未启用时不变） |
| `drizzle.config.ts` | `schema` 是单个文件 `./src/db/schema.ts` | 第 23 章需把它改成数组以加载 `ai-schema.ts`（对核心配置文件的一处追加式修改，须在课文里单独成步） |
| 第 18 章攻略 | 内容在 `src/content/guides/*.mdx`，列表在 `src/data/guides.ts` | RAG 语料来源 |
| 第 19 章 CSP / proxy | 脚本中未发现 CSP 配置 | 流式接口未被拦；第 22 章前再核对 `proxy.ts` 的 matcher |
| `gates` / `src_fp` | 指纹覆盖 `src` 等 | 新增源码会使旧 gates 记录失效；`pack enable` 的提示与课文末尾都要求重跑 `gates` |
| 核心用 `--cache-components` 创建 | 实测 `export const runtime` 会使构建失败 | §6 规则 2 已改；页面里读运行期环境变量必须 `await connection()` 且放进 Suspense |
| AI SDK 版本 | npm 上 `ai` 为 **7.x**（node ≥ 22）；写法与 v5/v6 不同 | 见下 |

**AI SDK 7 写法（已在真实 Next 16.5 项目里验证）**：`await convertToModelMessages()`；响应用 `createUIMessageStreamResponse({ stream: toUIMessageStream({ stream: result.stream }) })`；`useChat({ transport: new DefaultChatTransport({ api }) })`；测试用 `ai/test` 的 `MockLanguageModelV4`。

**版本（核对日期 2026-12-11，按主版本固定）**：`ai@7` · `@ai-sdk/react@4` · `@ai-sdk/anthropic@4` · `@ai-sdk/openai@4` · `@ai-sdk/deepseek@3`。默认型号：Anthropic `claude-sonnet-5-5`；OpenAI `gpt-5.4-mini`、DeepSeek `deepseek-v4-flash`（均在 SDK 类型中存在，**待你确认**是否合适）。

## 13. 进度

| 阶段 | 状态 | 证据 |
| --- | --- | --- |
| P0 勘察 | 完成 | 第 12 节 |
| P1 接缝 S1–S8 | 完成 | T1：`--list` / `--chapters` / `--lint` 与 3.0 逐字一致；离线 `--selftest` 121 项通过，输出一致（扩展包文件存在但未启用时亦然）。接缝改动约 +150 行 |
| P2 第 21 章 | 完成（待审阅） | T2：`--selftest --pack ai` 126 项通过（121 + 5 课）；课文代码与真实项目逐字一致；真实项目 tsc / eslint / 14 个单测 / 无密钥构建 / 无密钥运行（503、`/ask` 未启用）/ 运行期注入密钥后 `/ask` 变聊天框 / 对本地假 Anthropic 服务的流式请求，全部通过；`verify_live` 钩子在无密钥（503）与有密钥（400）两种状态下通过 |
| P3 第 22–25 章 | 未开始 | |
| 尚未做 | | `--selftest --real`（核心与扩展）、zsh 练习 shell、shellcheck、三平台部署、单文件合并构建 |
