# 精选原著内测来源

仅供本地开发验收，未开放下载服务。对所有条目，目标地区的正文、译本、出版资质和分发许可仍需逐项复核。此表不构成在中国大陆或其他地区的发行授权。未使用来源站的封面、插图、字体或宣传素材，界面由应用绘制书名和作者。

- 旧版 TXT 的来源、下载日期、原文及整理后摘要见 [来源记录](../licenses/public-domain-books.json)。本地重排正文，不沿用第三方品牌或封面。来源链接指向作品信息页，遵循 [Project Gutenberg 链接指引](https://www.gutenberg.org/policy/linking.html)。
- 其余来自 Standard Ebooks。按[项目说明](https://standardebooks.org/about/standard-ebooks-and-the-public-domain)，美国公版判断及编校贡献的 CC0 声明有各自的适用范围。固定提交及每份正文的 Git 对象编号见 [版本清单](../../tool/booklist/editions.json)。
- 仅收正文，去掉出版说明、注释链接、图版和印刷信息，诗行与表格按文本重排。《波希米亚丑闻》是《福尔摩斯历险记》的第一篇，单独提供方便短读。《八十天环游地球》为 George Makepeace Towle 英译本。节数包含所保留的引言、题献或书信。
- 难度仅供参考，按本机词典统计超过四级且有短释义的词次，每千词不超过 31、44、其余分别列为四级、六级、考研／雅思。不同阅读目标的实际词注以试读为准。词数为英文分词估算。
- [书目](booklist.json)包含精确字节数、首末段与文件 SHA-256。运行 `python3 -B tool/booklist/build_booklist.py` 可离线核对。构建说明见 [工具文档](../../tool/booklist/README.md)。对外提供前需完成[对应地区的适用要求核查](https://developer.apple.com/cn/help/app-store-connect/reference/app-information/app-and-compliance-information/)。

| 作品 | 范围 | 节 | 词 | 来源与版本 | 内测 EPUB SHA-256 |
| --- | --- | ---: | ---: | --- | --- |
| 麦琪的礼物 | 单篇全文 | 1 | 2067 | [SE b95b7a591d](https://github.com/standardebooks/o-henry_short-fiction/tree/b95b7a591df2799b11d8d4c60891486ad499ef1d) | `c7bcf91b2335f6ef1e4eea2de35d6075aa4bee1d2080785a9c8de356a5dad856` |
| 快乐王子 | 单篇全文 | 1 | 3469 | [SE d211c56e1f](https://github.com/standardebooks/oscar-wilde_childrens-stories/tree/d211c56e1f751d0423b2464f4b86b13880bb9429) | `0f83efb76f90dca06d3592958aeabe8c4c3f2435cd536342c6be4b3253accc5f` |
| 波希米亚丑闻 | 单篇全文 | 1 | 8538 | [TXT 754a639be3](https://www.gutenberg.org/ebooks/1661) | `af4c6a806efc8f7062e5dd65f252c7483e1b6faeda0cf1c0459668fe73ff701e` |
| 爱丽丝梦游仙境 | 全书正文 | 12 | 26473 | [TXT 88befc3a17](https://www.gutenberg.org/ebooks/11) | `c30bcb78cecec6274c325a8d9f3682cf61fc192548af50b6d55da4fbf5905567` |
| 绿野仙踪 | 全书正文 | 25 | 39320 | [SE d302aeba03](https://github.com/standardebooks/l-frank-baum_the-wonderful-wizard-of-oz/tree/d302aeba0373fcef5224c12e36728c477f22fbb8) | `185a525c6aef346de27073ea1113b29f7c26e721d49eda33cb4bf46f06005651` |
| 时间机器 | 全书正文 | 13 | 32416 | [SE fbd98543d4](https://github.com/standardebooks/h-g-wells_the-time-machine/tree/fbd98543d4195ffdd8dbb90facb4309223bcb147) | `429d2e24c27d3b5b11889dc03692902c54e05d872b36d1fa6acfc8a18f931500` |
| 福尔摩斯历险记 | 全 12 篇 | 12 | 104407 | [TXT 754a639be3](https://www.gutenberg.org/ebooks/1661) | `6a65ae8264e6e88c294507a5e3fbdfb06c880db97e60106450fc4807329d9d4d` |
| 傲慢与偏见 | 全书正文 | 61 | 121860 | [TXT cb46d9ecf5](https://www.gutenberg.org/ebooks/1342) | `1b4ffd4a410bec2421f627f9c7fce6497ca1248c46373c95d0877af493082ae0` |
| 彼得·潘与温迪 | 全书正文 | 17 | 47062 | [SE fb6c76ae5f](https://github.com/standardebooks/j-m-barrie_peter-and-wendy/tree/fb6c76ae5fac83160f018f50074ce57acdd555af) | `6e53c89e510d576368b3da97f30b2538f7f725202ff58ad10823f14876920a62` |
| 八十天环游地球 | 全书正文 | 37 | 62765 | [SE 531fe220ab](https://github.com/standardebooks/jules-verne_around-the-world-in-eighty-days_george-makepeace-towle/tree/531fe220ab9c3e74ea5e057e8a9625205ce0cf57) | `d2ccd4e7000131af62acdf3c4f8133dec6a117582b0aa841009031ed9ad2fe2b` |
| 了不起的盖茨比 | 全书正文 | 11 | 48408 | [SE e20e2dea21](https://github.com/standardebooks/f-scott-fitzgerald_the-great-gatsby/tree/e20e2dea21971a51c56f64fb2614941e90c695a2) | `0f0dcb82a1845ebc288a0607fa59d413d4db677aa54f95c3b60dac7cc7fe889b` |
| 弗兰肯斯坦 | 全书正文 | 32 | 77831 | [SE ada1de2836](https://github.com/standardebooks/mary-shelley_frankenstein/tree/ada1de28360d7392f761c68af9fea2bc9bb4f3a5) | `39a336be93656dc99d156cdd0c6254109e26d5d50a3a5991a19035da0ad959de` |
| 瓦尔登湖 | 全 18 篇 | 18 | 106530 | [SE 73623f64b0](https://github.com/standardebooks/henry-david-thoreau_walden/tree/73623f64b08fbb42c5c5fee2a057f3e5e8b69dfa) | `cc29593af1ad398fb83a8c8a086e27a6e5ba73febcb124d1d64a376bd98363cf` |
