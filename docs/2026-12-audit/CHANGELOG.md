# CHANGELOG —— 2026-12 博客优化

分支：`optimize/2026-12`（基于 `main` 的 `f738856`）
提交：5 个，按主题拆分，每个都能单独 `git revert`。

---

## abc8fa2 fix(post): TOC 折叠时序，消除文章页 CLS 0.49

**改了什么**
- 新增 `layouts/partials/toc.html`（项目级覆盖主题模板）：用 Hugo 原生 `.TableOfContents` 渲染目录，替换原模板"正则扫 `.Content` 里的 `<h2>…</h6>` 再手工拼 `<ul>`"的写法；`<details>` 默认**不带** `open`。
- `static/js/article.js`：`initMobileToc()`（事后 `removeAttribute('open')`）改为 `initTocOpen()`（`min-width:1151px` 时补 `open`，并监听断点变化）。

**为什么**
`≤1150px` 时目录在正文上方的文档流里，服务端先输出展开态、再由 JS 收起 = 整篇文章上移约 1000px，Lighthouse 移动端 CLS 0.49（门槛 0.1）。改成"首屏即正确状态"，没有任何 DOM 变更，也就没有偏移。宽屏目录是 `position:fixed` 侧栏，开合不影响正文，所以宽屏仍然进入文章就能看到目录。

**如何回滚**
```bash
git revert abc8fa2
```
回滚后 CLS 会回到 0.49；如果只想临时止血，可保留 toc.html、把 `initTocOpen` 里的 `setAttribute` 去掉。

**注意**
无 JS 时：窄屏点「目录」展开（本来就折叠），宽屏看到的是折叠的目录条，点一下展开。锚点 ID 由 goldmark 生成，与改前完全一致，站内外旧链接不受影响。

---

## 3ceb9ee perf(images): 封面与头像改用 WebP 多尺寸，首图加 fetchpriority

**改了什么**
- `hugo.yaml` 增加 `module.mounts`，把 `static/images` 同时挂到 `assets/images`。文件仍发布在 `/images/covers/*.jpg`。
- `layouts/partials/card_cover.html`：`resources.Get` 读原图 → `480x webp q78` / `960x webp q80`，输出 `srcset` + `sizes` + `width/height`，首屏那张加 `fetchpriority="high"`；命中不到 assets 时回退原来的路径引用。
- `layouts/partials/home_hero.html`：头像生成 `144x webp`。
- `static/images/avatar.png`：288×288 → 144×144（95KB → 34KB）。

**为什么**
封面 1280×720、90–175KB，手机上卡片只显示约 330px 宽；首屏那张还是 LCP 元素。首页 928KiB → 310KiB，LCP 3.2s → 1.8s。

**如何回滚**
```bash
git revert 3ceb9ee
```
`module.mounts` 是本项目唯一一处"非默认"配置：声明 mounts 会覆盖 Hugo 默认挂载，所以配置里把 assets/static/content/data/layouts/i18n/archetypes 七项都显式写了。加新目录（比如以后加 `assets/js`）时不用动这里。

**注意**
`/images/covers/*.jpg` 仍然存在，OG 图、外部引用、旧链接都不变。派生图在 `resources/_gen`，不进版本库。

---

## f89e79a perf(search): Pagefind 样式表移出首屏，首次搜索时按需加载

**改了什么**
- `layouts/_default/baseof.html`：删掉 `<link rel=preload ... onload>` 与 `<noscript>` 样式表；`window.__pfLoad()` 里改成 `Promise.all([loadCss(), loadJs()])`，首次搜索时并行注入 CSS + JS。

**为什么**
43.6KB 的 `pagefind-component-ui.css` 在首屏抢占带宽、触发一次样式重算，而搜索是低频操作。

**如何回滚**
```bash
git revert f89e79a
```

**注意**
`Promise.all` 保证弹窗出现前 CSS 已就位。已验证：点击图标 / Ctrl+K 打开、输入 `Hugo`（3 条）、输入 `电子`（2 条）、`/search/` 页正常、控制台无报错。

---

## 74fc869 feat(discovery): 文章底部相关阅读；首页补分类入口；标签/分类页中文标题

**改了什么**
- 新增 `layouts/partials/related.html`：在 `posts` 里按"共同标签数"排序、分类兜底，取 3 篇；纯服务端渲染；一条都没有就不渲染。
- 新增 `layouts/_default/single.html`：**从主题复制**，唯一差异是在 `</div>`（post-container 结束）后插入 `{{ partial "related.html" . }}`。
- `layouts/partials/home_hero.html` + `content/_index.md`：副标写清主题范围，加分类入口（技术/教程/联机 + 计数）和「全部文章 →」。
- `content/tags/_index.md`、`content/categories/_index.md` 新增；`layouts/_default/list.html` 的 H1 由 `.Name` 改 `.Title`。
- `layouts/404.html`：`<p class="code">404</p>` → `<h1 class="code">404</h1>`。

**为什么**
首页看不出"写什么、从哪读"；文章读完没有出口（`ShowPostNavLinks` 按要求是关的）；`/tags/` 的标题是英文；404 没有页面主标题。

**如何回滚**
```bash
git revert 74fc869
```

**注意**
- `single.html` 是主题文件的副本。以后升级 `themes/jijian` 时，需要把新版 `themes/jijian/layouts/_default/single.html` 与项目里这份做一次 diff，把 `related` 那一行（带 `2026-12 新增` 注释）重新插进去。
- 相关阅读放在 `.post-container` 之外：宽屏时 post-container 是 flex 行布局，放进去会多出第三列；同时它在 `data-pagefind-body` 之外，不会污染搜索索引。
- `content/_index.md` 的 `title` 从 `JIUMU07` 改成站点名，只影响首页 `og:title`（原先与 `<title>` 不一致）。H1 用的是 `site.Params.label.text`，仍是「就暮」。

---

## d362d72 style(css): 修正小屏字号顺序；补 TOC/首页入口/相关阅读样式

**改了什么**
- 把 `@media (max-width:700px)` 整块移到 `design.css` 末尾；正文手机字号 16 → 17px。
- TOC 去圆点选择器 `.toc .inner > ul` 改为 `.toc .inner ul`（Hugo 原生目录多了一层 `<nav>`）。
- 新增 `.hero-topics` / `.hero-topic` / `.hero-all`、`.related*` 样式；手机端 hero 顶部对齐。
- 手机端隐藏 `#theme-toggle-fixed`（页头已有同一按钮），给 `.related` 留出底部空间。

**为什么**
`≤700px` 的字号规则被后面同特异性的规则覆盖，手机上标题仍是 34px；换成原生目录后选择器漏掉了 `<nav>` 层，目录冒出项目符号；悬浮按钮会压住页面最底部的内容。

**如何回滚**
```bash
git revert d362d72
```

---

## 本地预览 / 重新测量

```bash
# 构建 + 搜索索引 + 静态服务（沿用 package.json 里已有的脚本）
npm run build
npm run search
npx -y serve public

# 只构建
hugo --minify
```

Lighthouse（Chrome 已安装时）：
```bash
npx -y lighthouse http://localhost:3000/ --view \
  --chrome-flags="--headless=new"
```

## 未实施项

见 `AUDIT.md` 的 P2 / P3：`/search/` 页统一到 Component UI、标题字体在 Windows 回落宋体、内容列宽度不一致、HTML 缓存头、窄屏目录顺序等，都在文档里写清了判断依据和工作量，没有偷偷做。
