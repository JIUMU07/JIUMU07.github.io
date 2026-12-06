# 博客优化审计（2026-12）

站点：<https://huangth.xyz> ｜ 仓库：`JIUMU07.github.io`（Hugo 0.169 extended + 主题 `jijian` + Pagefind）
审计分支：`optimize/2026-12` ｜ 基线提交：`f738856`

---

## 1. 审计方法与环境

- 本地真实构建：`hugo --gc --minify --cleanDestinationDir` → 独立目录，再用 `pagefind` 生成与线上一致的搜索索引。
- 静态服务：本地 `python -m http.server`（无压缩、无 CDN，比线上**更差**，所以这里的性能数字偏保守；线上有 Cloudflare + nginx 压缩）。
- 指标：Lighthouse 12（移动端，默认 4× CPU 节流 + 慢 4G 模拟），逐页跑 `performance / accessibility / best-practices / seo`。
- 视口：Puppeteer 真机模拟 360×780（DPR 2，`isMobile`）、768×1000、1440×900，共 7 个页面 × 3 档 = 21 组，记录 `scrollWidth - clientWidth`、控制台报错、失败请求。
- 本轮修正了一个测量陷阱：用 `chrome --window-size=360,1000` 截图会被 Windows 的最小窗口宽度（约 500px）放大，看起来"内容被裁切"。改用 Puppeteer `setViewport` 后，基线在 360px 下 **横向溢出为 0**。

## 2. 现状总结

站点底子是好的：设计令牌统一（纸白/墨蓝）、卡片有 16:9 封面且无 CLS、暗色模式完整、Pagefind 中文切词已经做过零宽空格预处理、模板里能看到上一轮优化的痕迹（B-07/B-10 之类的标记）。

真正的问题集中在三处，都不是"换配色"能解决的：

1. **文章页有一次 0.49 的布局偏移**，是整篇文章被 JS 上移造成的（Lighthouse 移动端 Perf 76）。
2. **首屏图片按原图发送**：1280×720、90–175KB 的封面在手机上只显示 330px 宽，首页首屏 928KB，LCP 3.2s。
3. **首屏和文末都缺少"下一步"**：首页只说了"随手记录，慢慢积累"，看不出写什么、从哪进；文章读完没有相关推荐（`ShowPostNavLinks` 是关的，这是之前的明确要求，所以不能靠上一篇/下一篇补）。

外加一批低风险但影响观感的细节：手机上文章标题还是 34px（3 行）、`/tags/` 的标题是英文 "Tags"、404 页没有 `<h1>`、首页 `og:title` 和 `<title>` 不一致。

## 3. 关键问题与证据

### 3.1 文章页 CLS 0.49（P0）

| 项 | 内容 |
|---|---|
| 现象 | 文章页移动端 CLS 0.49（门槛 0.1），Perf 76 |
| 证据 | Lighthouse `layout-shifts`：唯一偏移元素 `article.post-single`，整块位移，得分 0.4897 |
| 根因 | 主题 `toc.html` 按 `TocOpen` 默认输出 `<details open>`；`article.js` 在 DOMContentLoaded 里 `removeAttribute('open')`。`≤1150px` 时目录在正文上方的文档流内，收起等于把整篇文章上移约 1000px |
| 为什么"以前没事" | 宽屏目录是 `position:fixed` 侧栏，收起不影响正文；只有中窄屏才会命中 |

### 3.2 手机文章标题 34px（P0）

| 项 | 内容 |
|---|---|
| 现象 | 360px 下标题 34px、占 3 行、高 138px，首屏被标题吃掉一半 |
| 证据 | 计算样式实测 `.post-title` = 34px（`≤700px` 的媒体查询里写的是 26px） |
| 根因 | `design.css` 里 `@media (max-width:700px)` 排在「7. 文章页」之前，第 7 节又写了 `.post-title{font-size:34px}`。同特异性、后出现的胜出，小屏规则被覆盖；`.post-content h2/h3` 同样被覆盖成 26/21px |

### 3.3 首屏图片与 LCP（P1）

| 项 | 内容 |
|---|---|
| 现象 | 首页 928KiB、LCP 3.2s；列表页 832KiB、LCP 3.2s |
| 证据 | LCP 元素 = `figure.entry-card-cover > img`，元素尺寸 346×195，但 `naturalWidth` 1280；Lighthouse `properly size images` 624KiB、`modern-image-formats` 438KiB；相位分解 render delay 2623ms（81%）。屏蔽 `*covers*` 后 LCP 降到 2.2s，说明就是这张图 |
| 附加 | 头像 288×288 PNG 95KB，实际显示 72px |
| 阻塞测试 | 屏蔽 pagefind CSS → LCP 3.1s（无变化）；屏蔽封面 → 2.2s（-1.0s），据此定位是图片而非样式表 |

### 3.4 发现路径缺口（P1）

- 首页 hero 只有 `就暮 / 随手记录，慢慢积累。/ GitHub / RSS`，没有任何内容范围或入口 → 不满足"10 秒内看懂写什么、从哪读"。
- 文章页底部只有标签，没有"接下来读什么"。`ShowPostNavLinks: false`，无上一篇/下一篇。
- `/tags/` 的 `<h1>` 和 `<title>` 都是 `Tags`，`/categories/` 是 `Categories`（`list.html` 用 `.Name`，没有可用的中文标题源）。
- 404 页只有 `<p class="code">404</p>`，没有 `<h1>`。

### 3.5 首屏加载的搜索样式（P1）

`baseof.html` 用 `preload + onload` 预取 `pagefind-component-ui.css`（43.6KB），首屏白白多一个请求和一次样式重算。搜索是低频操作，完全可以等按下 Ctrl+K 再拉。

## 4. 优化清单

### P0 —— 已修

**P0-1 TOC 折叠导致文章页 CLS 0.49**

```text
问题：中窄屏下整篇文章被 JS 上移约 1000px
证据：Lighthouse CLS 0.49；culprit = article.post-single
建议：服务端直接输出「已折叠」的 <details>，宽屏再由 JS 补 open（侧栏 fixed，不影响布局）
预计影响：文章页 Perf 76 → 98，CLS 0.49 → 0
工作量：M
风险：改为 Hugo 原生 .TableOfContents，锚点 ID 不变；无 JS 时窄屏点「目录」即可展开
是否本次实施：是
```

**P0-2 手机端文章标题字号未生效**

```text
问题：@media (max-width:700px) 被后面同特异性的规则覆盖
证据：360px 实测 .post-title 34px、3 行 138px；h2 26px
建议：把整块小屏媒体查询移到样式表末尾；正文手机字号 16 → 17px
预计影响：手机首屏多出一半正文；标题不再压过内容
工作量：S
风险：仅影响 ≤700px 的字号，桌面不变
是否本次实施：是
```

### P1 —— 已修

**P1-1 封面/头像按原图发送，首屏 928KiB**

```text
问题：1280×720 JPEG（90–175KB）用于 330–660px 的卡片；头像 95KB 用于 72px
证据：Lighthouse properly size 624KiB / next-gen 438KiB；LCP 元素原图 1280 宽
建议：static/images 挂载到 assets，构建时生成 480w/960w WebP，配 srcset+sizes+width/height，首屏图 fetchpriority=high；头像生成 144px WebP
预计影响：首页 928 → 310KiB，LCP 3.2 → 1.8s，Perf 93 → 99
工作量：M
风险：原图仍在 /images/covers/*.jpg（OG、旧链接不变）；Hugo 构建多 12 个派生图（+0.4s）
是否本次实施：是
```

**P1-2 首屏预取 Pagefind 样式（43.6KB）**

```text
问题：搜索样式在首屏抢占带宽
证据：baseof.html 的 preload；屏蔽后 LCP 3.2 → 3.1s（影响小但纯浪费）
建议：改为首次打开搜索时与 JS 并行注入（Promise.all），保证弹窗出现前样式就位
预计影响：首屏少 43.6KB 与一次样式重算
工作量：S
风险：非常规操作会多一次请求；已验证弹窗、结果、Ctrl+K、/search/ 均正常
是否本次实施：是
```

**P1-3 文末没有"接下来读什么"**

```text
问题：读完文章没有出口，只有标签
证据：single.html 只有 post-footer 的标签；ShowPostNavLinks=false
建议：按共同标签数排序、分类兜底，服务端渲染 3 条相关阅读
预计影响：发现路径 +1；6 篇文章互相都有 1–3 条关联
工作量：S
风险：复制了一份 single.html（主题子模块不改），只有一行差异，已在 CHANGELOG 标注
是否本次实施：是
```

**P1-4 首页首屏说不清"写什么、从哪读"**

```text
问题：hero 只有名字和一句口号
证据：截图 before-home-1440 / before-home-360
建议：副标写明主题范围，下面加分类入口（技术 4 / 教程 2 / 联机 1）+「全部文章 →」
预计影响：首屏即可选入口；副标同时是首页 description 之外的补充说明
工作量：S
风险：hero 变高约 60px；文案改自 `_index.md`，可随时改回
是否本次实施：是
```

**P1-5 元信息小错**

```text
问题：/tags/ 标题 "Tags"、/categories/ "Categories"、404 无 h1、首页 og:title="JIUMU07"
证据：构建产物 <title>/<h1>；og:title 与 <title> 不一致
建议：加 content/tags|categories/_index.md 并让 list.html 用 .Title；404 改 h1；_index.md title 改为站点名
预计影响：标签/分类页在搜索结果里的中文可读性；404 可被读屏正确识别
工作量：S
风险：无（URL 不变）
是否本次实施：是
```

### P2 —— 有价值，建议另开一轮

**P2-1 `/search/` 页仍在用旧版 PagefindUI**

```text
问题：全站用 Component UI 的 modal，唯独 /search/ 页用 PagefindUI（两套 CSS + 两套 JS，样式与交互不一致，中文切词补丁只打了 modal 那套）
证据：themes/jijian/layouts/_default/search.html 里 new PagefindUI({element:"#search"})；baseof 里是 <pagefind-modal>
建议：/search/ 页改成同一个组件（pagefind-modal 内嵌或 pagefind-searchbox），删掉旧 CSS/JS
预计影响：少一套运行时；搜索行为统一
工作量：M
风险：/search/ 是 404 页「去搜索」的落点，需回归验证
是否本次实施：否
```

**P2-2 标题字体在 Windows 上回落宋体**

```text
问题：--font-serif 首选 Noto Serif SC / Source Han Serif SC，Windows 一般都没装，落到 SimSun；20–34px 下笔画偏细、字面偏小
证据：截图里的标题字形；body 计算字体为系统 UI 字体栈，标题为 serif 栈
建议：三选一 —— (a) 自托管思源宋体子集（约 300–600KB，需 font-display:swap 并预加载）；(b) 标题改回系统 UI 字体（零成本，但会丢掉现在的衬线气质）；(c) 只在无衬线可用时用 medium 字重补偿
预计影响：中文长文观感
工作量：M（a）/ S（b）
风险：属于视觉大改，按约定需委托方拍板
是否本次实施：否
```

**P2-3 内容列宽度不一致**

```text
问题：首页主列 1116px（720 + 280 侧栏），列表/文章页 768px；首页切到列表页时左边线会跳
证据：Puppeteer 实测 main 宽度：home 1116 / list 768 / post 768
建议：要么统一到 720 内容列（首页侧栏悬挂在外侧），要么列表页也放宽
预计影响：视觉一致性
工作量：S–M
风险：属于版式调整，需截图对比确认
是否本次实施：否
```

**P2-4 HTML 没有 Cache-Control**

```text
问题：线上 HTML 返回 Cache-Control: no-cache，cf-cache-status: DYNAMIC（静态资源是 immutable 一年的，没问题）
证据：curl -I https://huangth.xyz/
建议：nginx/Cloudflare 层给 HTML 配 s-maxage（例如 300s + stale-while-revalidate）
预计影响：回源次数
工作量：S
风险：不在本次范围（明确排除服务器/CF 配置）
是否本次实施：否
```

**P2-5 ≤1150px 时目录排在标题之前**

```text
问题：折叠后的「目录」条在面包屑和标题上方，读者先看到目录再看到标题
证据：final-post-360 截图
建议：窄屏把 toc-sidebar 用 flex order 换到 .post-header 之后
预计影响：阅读顺序更自然
工作量：S
风险：低，但要处理 .post-container 的 flex 结构
是否本次实施：否
```

**P2-6 悬浮按钮压住正文底部**

```text
问题：右下角主题按钮 + 返回顶部两个圆钮会盖住页面底部内容
证据：before-post-bottom-360 里相关位置被遮挡（基线时盖的是标签行）
建议：本次已隐藏移动端重复的主题按钮并给相关阅读留白；彻底做法是滚动到底时淡出悬浮按钮
预计影响：底部可读性
工作量：S
风险：低
是否本次实施：部分（隐藏重复按钮 + 留白）
```

### P3 —— 不建议做

- **恢复「上一篇/下一篇」**：委托方早前明确要求关闭；相关阅读已经覆盖"读完去哪"的需求，两者叠加反而拥挤。
- **引入前端框架 / 图片 CDN / 第三方搜索 SaaS**：6 篇文章的量级，收益远小于成本，且违反"不引入重型依赖"。
- **给标签页做标签云重设计**：19 个标签、最多 3 篇文章，现有 chip 布局够用；真正的瓶颈是内容量，不是样式。
- **全站 PWA 预缓存改造**：`sw.js` 已存在，当前 Lighthouse 的 BP/A11y 都是 100，没有可换取的收益。
- **把封面图改成响应式 `<picture>` + AVIF**：WebP 已经把首屏从 928KB 压到 310KB，AVIF 再省的部分（约 30–60KB）不足以抵消工具链复杂度。

## 5. 本次实施范围

已包含在上面的 P0-1、P0-2、P1-1 ～ P1-5，共 5 个提交：

```text
abc8fa2 fix(post): TOC 折叠时序，消除文章页 CLS 0.49
3ceb9ee perf(images): 封面与头像改用 WebP 多尺寸，首图加 fetchpriority
f89e79a perf(search): Pagefind 样式表移出首屏，首次搜索时按需加载
74fc869 feat(discovery): 文章底部相关阅读；首页补分类入口；标签/分类页中文标题
d362d72 style(css): 修正小屏字号顺序；补 TOC/首页入口/相关阅读样式
```

改动文件：

| 文件 | 类型 | 说明 |
|---|---|---|
| `layouts/partials/toc.html` | 新增 | 项目级覆盖主题模板，改用 `.TableOfContents`，默认折叠 |
| `static/js/article.js` | 修改 | `initMobileToc` → `initTocOpen` |
| `assets/css/extended/design.css` | 修改 | 小屏媒体查询移末尾；TOC 选择器；hero 分类入口；相关阅读；移动端按钮 |
| `hugo.yaml` | 修改 | `module.mounts`（static/images → assets/images） |
| `layouts/partials/card_cover.html` | 修改 | WebP 多尺寸 + srcset + 尺寸属性 + fetchpriority |
| `layouts/partials/home_hero.html` | 修改 | 头像 WebP；副标 + 分类入口 |
| `layouts/_default/baseof.html` | 修改 | Pagefind CSS 按需加载 |
| `layouts/partials/related.html` | 新增 | 相关阅读 |
| `layouts/_default/single.html` | 新增（复制自主题） | 唯一差异：插入 related partial |
| `layouts/_default/list.html` | 修改 | H1 用 `.Title` |
| `layouts/404.html` | 修改 | `p.code` → `h1` |
| `content/_index.md` | 修改 | title 改站点名；副标补内容范围 |
| `content/tags/_index.md`、`content/categories/_index.md` | 新增 | 中文标题与描述 |
| `static/images/avatar.png` | 修改 | 288→144px（95KB→34KB） |

**没有动的**：文章正文、URL、主题子模块 `themes/jijian`、nginx/Cloudflare、`/novel/ /manga/ /anime/`。

## 6. 不做的也写清楚

- 没有为了分数去删减 CSS：`design.css` 增加约 1.3KB（hero 入口 + 相关阅读），换来两个真实功能。
- 没有把相关阅读做成 JS 渲染：服务端渲染，禁 JS 也能用。
- 没有动 `_index.md` 之外的文章内容，技术结论一个字没改。
