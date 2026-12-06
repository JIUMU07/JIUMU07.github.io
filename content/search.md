---
title: 搜索
layout: search
summary: 找你想看的内容
placeholder: 输入关键词，回车搜索
# 搜索结果页对爬虫没有价值：内容全靠 JS 渲染，收录进去只会得到一张空页面。
# head.html 里已有 .Params.robotsNoIndex 分支，输出 noindex, nofollow。
robotsNoIndex: true
---
