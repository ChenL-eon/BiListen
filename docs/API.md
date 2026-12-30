# API.md — BiListen B 站接口与协议说明

> **权威来源**：BiliPod 开源参考实现（`https://github.com/ChenL-eon/BiliPod`，包 `com.bilipod.app`）+ **2026-12-26 在本机真实接口实测**。
> 规则：字段、参数、响应结构只能以本文件或用户提供的抓包为准，**禁止编造接口或字段**；新增接口先在本文件登记再写代码。
> 本文所有结论均区分「已实测」与「待登录态验证」，不得把待验证项当已知事实写死。

---

## 0. 全局约定

### 0.1 域名与 BaseURL

| 用途 | BaseURL | 说明 |
|---|---|---|
| 主站 API | `https://api.bilibili.com` | 搜索、详情、取流、nav、历史、收藏夹 |
| 登录服务 | `https://passport.bilibili.com` | 扫码生成/轮询 |
| 网页首页 | `https://www.bilibili.com/` | 启动预热，拿 `buvid3`/`b_nut` Set-Cookie |

### 0.2 请求头（双 UA 规则，已实测）

| Header | 普通接口请求 | 音频流 CDN 请求（playurl 返回的直链） |
|---|---|---|
| `User-Agent` | **移动端浏览器 UA**（下值 `UA`） | **桌面 Chrome UA**（下值 `MEDIA_UA`），不可混用 |
| `Referer` | `https://www.bilibili.com/` | `https://www.bilibili.com/` |
| `Origin` | **仅当请求 host 为 `api.bilibili.com` 时**带 `https://www.bilibili.com`；**`passport.bilibili.com` 禁止带 Origin**（会被判异常来源） | `https://www.bilibili.com` |
| `Accept` | `application/json, text/plain, */*` | 不设或 `*/*` |
| `Accept-Language` | `zh-CN,zh;q=0.9` | 不设 |
| `Cookie` | Cookie 拦截器按域名自动下发 | 至少带 `SESSDATA=<值>`（已登录时） |

常量值（与 BiliPod `Constants.kt` 一致）：

```text
UA        = Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36
MEDIA_UA  = Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36
REFERER   = https://www.bilibili.com/
ORIGIN    = https://www.bilibili.com
```

**为什么音频流必须用桌面 UA（BiliPod 2026-11 实测 + 本项目 2026-12-26 复现）**：
`playurl` 请求固定 `platform=pc`，CDN 会校验 UA 与 `platform` 一致。2026-12-26 实测同一未登录音频直链带 Range `bytes=0-0`：
- `MEDIA_UA` + `Referer` + `Origin` → **HTTP 206**
- 移动端 `UA` + `Referer` → **HTTP 403**

### 0.3 Cookie 管理（Dart/dio 必读，最容易踩坑）

**`dio` 默认没有 CookieJar，不会像 OkHttp 一样自动保存/下发 Set-Cookie。** 必须自写 `CookieManagerInterceptor`：

1. **收集**：每次响应从 header `set-cookie`（多值列表）解析所有 Cookie（name、value、domain、path、expires、secure、hostOnly），写入内存表，key 为 `domain|name`，并触发加密持久化（后续回调去抖，不能每收一条就写一次盘）。
2. **下发**：每次请求按 `match` 规则筛选后放入 `Cookie` header：
   - `secure == true` 只允许 `https`；
   - `hostOnly == true` 要求 `host == domain`；否则允许 `host == domain` 或 `host.endsWith('.$domain')`（B 站 Cookie 的 path 基本都是 `/`，不做 path 前缀判断）；
   - 只删除「有明确过期时间且 `expires < now`」的 Cookie——**没有 Expires 的会话 Cookie 绝不能当作过期删掉**。
3. **手动写入（如 buvid4、Cookie 迁移）**：手动补写 Cookie 时必须显式给过期时间（BiliPod 给 1 年；否则序列化落盘再读回会被当成会话过期丢失），domain 为 `bilibili.com`。
4. **登录态判断**：本地存在非空 `SESSDATA` 且未过期视为「可能有登录态」，最终以 `nav` 接口返回的 `data.isLogin` 为准。服务端判失效时 `nav` 会返回 `code=-101` 或 `data.isLogin=false`。
5. **持久化安全**：使用 `flutter_secure_storage` 存密文（阶段 2 在任务包允许后引入），**禁止明文 Cookie 写入普通 prefs 或日志**；日志只允许打印 Cookie 名字和是否存在，绝不打印 value（含 `SESSDATA`、`bili_jct`）。
6. **扫码/登录关键 Cookie 名**：`SESSDATA`、`bili_jct`、`DedeUserID`、`DedeUserID__ckMd5`、`sid`。设备指纹 Cookie：`buvid3`、`b_nut`、`buvid4`。

### 0.4 `buvid3` 设备指纹铁律（BiliPod 2026-11 实测结论，直接决定能否过 CDN）

1. **首次启动（本地无 `buvid3` 时）**：先 `GET https://www.bilibili.com/`（带默认移动端 UA + Referer）触发服务端 `Set-Cookie` 下发真正的 `buvid3` 和 `b_nut`，由 Cookie 拦截器接住。
2. **已有 `buvid3` 时绝不再刷首页**：首页的 Set-Cookie 会覆盖成新 `buvid3`，设备指纹一变，之前登录的 `SESSDATA` 可能被服务端判失效。只有缺 `buvid4` 时用 `spi` 接口单独补 `b_4` 为 `buvid4`。
3. **严禁手动把 `spi` 的 `b_3` 当 `buvid3` 使用**：BiliPod 实测这种自拼的 `buvid3` 属于「未激活设备指纹」，会导致 `playurl` 直链中 `buvid` 参数为空 → CDN 一律 403，搜索返回风控包。
4. **登录成功后检查一次设备指纹**：若仍缺 `buvid3` 才执行第 1 步预热；缺 `buvid4` 则补 `spi`。

### 0.5 统一响应体与错误码

所有 JSON 接口结构：`{ "code": int, "message"|"msg": string, "data": object|null }`，**业务成功看 `code == 0`，不是 HTTP 200**（部分风控返回 HTTP 412 纯文本/HTML，dio 需按非 200 也读 body 并映射异常，不能直接把 HTML 当 JSON 解析崩溃）。

| code | 含义与处理 |
|---|---|
| `0` | 成功（注意搜索仍可能 `code=0` 但带 `v_voucher` 风控包，见 2.1） |
| `-101` | 未登录 / 账号未登录（`nav` 未登录时也返回 -101，但 `data.wbi_img` 仍可用！） |
| `-111` | csrf 校验失败（写接口需带 `bili_jct` 作 `csrf`） |
| `-352` / `-403`（含 `/wbi/` 接口） | 风控校验失败 / 权限或签名密钥过期 → 强制刷新 WBI key 后**最多重试 1 次**，仍失败返回错误给 UI |
| `-400` | 请求参数错误 |
| `-404` | 稿件不存在或已删除 |
| `-412`（或 HTTP 412） | 请求被风控/防盗链拦截 → 提示稍后重试，禁止立即循环重试 |
| `-1200` | 搜索请求被降级过滤（如 `search_type` 传了非法值，见 2.2） |
| 应用内自定义 `-1001` | 搜索命中风控包（`data.v_voucher` 非空且去 buvid3 重试后仍是） |

请求超时建议：connect 15s、receive 30s（与 BiliPod OkHttp 一致）。

### 0.6 WBI 签名（核心，有测试向量）

来源：BiliPod `WbiSigner.kt`、`WbiKeyStore.kt`、`WbiSignInterceptor.kt`（2026-12-26 实测通过）。

**哪些请求需要签名**：
- 仅 `host == "api.bilibili.com"` 且路径包含 `/wbi/`（本文件用到的 `/x/web-interface/wbi/view`、`/x/player/wbi/playurl`、`/x/web-interface/wbi/search/type` 均在其中）。
- 已带 `w_rid` 的请求不重复签名；`nav`、扫码、`spi` 路径不含 `/wbi/`，**不签名**。
- POST 表单接口（v0.1 基本不用，登录只走扫码 GET）按 query 参数签名规则不适用，v0.1 不实现写接口。

**密钥获取与缓存（`WbiKeyStore`）**：
- 来源 `GET https://api.bilibili.com/x/web-interface/nav`。
- 注意：**未登录时 `nav` 返回 `code=-101`、`isLogin=false`，但 `data.wbi_img` 完全有效**，所以取 key 不能要求 `code==0`，只要 `data.wbi_img.img_url` 与 `sub_url` 非空即可。
- 从 `img_url` / `sub_url` 的 URL 最后一段去掉 `.png` 等后缀，得到 `imgKey` / `subKey`（各 32 位）。
- 内存缓存 12 小时；接口返回 `-403` / `-352` 时调用 `invalidate()` 强制重取 key 并重试 1 次；并发请求共享同一次取 key Future（防并发打爆 nav）。

**签名算法步骤**：

1. 混排索引表（64 个数，写死常量）：
   ```text
   [46,47,18,2,53,8,23,32,15,50,10,31,58,3,45,35,27,43,5,49,
    33,9,42,19,29,28,14,39,12,38,41,13,37,48,7,16,24,55,40,
    61,26,17,0,1,60,51,30,4,22,25,54,21,56,59,6,63,57,62,11,
    36,20,34,44,52]
   ```
2. `mixinKey`：把 `imgKey + subKey` 按上面索引取字符，取前 **32** 个字符。
3. 参数处理：
   - 丢弃 value 为 `null` 的参数；key 转字符串，value 转字符串（如 int 直接转十进制字符串）；
   - 对每个**参数的 value** 删除正则 `[!'()*]` 匹配的字符（`! ' ( ) *`；key 不删，不做递归）；
   - 加入 `wts` = 当前 Unix 秒级时间戳字符串（可注入参数便于测试）。
4. 按 key **升序**排序（按字符串码元字典序），拼成 `k1=v1&k2=v2...`。
5. 键与值都按 **Kotlin `URLEncoder.encode(s, "UTF-8").replace("+", "%20")`** 编码（见下方 Dart 等价写法）。
6. `w_rid` = 小写十六进制 `md5(query + mixinKey)`。
7. 最终发给接口的参数 = 清洗后参数 + `wts` + `w_rid`。

**Dart 编码精确写法（与 Kotlin URLEncoder 对齐）**：

Dart 的 `Uri.encodeComponent(s)` 保留 `!'()*-._~` 而 Kotlin URLEncoder 对 `~` 编码为 `%7E`。业务值的 `!'()*` 已在上一步删除，因此等价写法为：

```dart
String wbiEncode(String value) =>
    Uri.encodeComponent(value).replaceAll('~', '%7E');
```

（特征：空格是 `%20` 不是 `+`；中文为 UTF-8 大写百分号编码；`&`、`+`、`/` 编码为 `%26`、`%2B`、`%2F`。）

**测试向量（必须用它们写单测，全部已实算验证）**：

公共输入：
- `imgKey = "7cd084941338484aae1ad9425b84077c"`
- `subKey = "4932caff0ff746eab6f01bf08b70ac45"`
- 期望 `mixinKey = "ea1db124af3c7062474693fa704f4ff8"`

| 用例 | 输入参数（Map） | `wts` | 期望 `query`（不含 `w_rid`） | 期望 `w_rid` |
|---|---|---|---|---|
| V0 最简 | `{'mid': '2'}` | `1766736000` | `mid=2&wts=1766736000` | `a4b9c659abd413b4aa29789aaa7b404a` |
| V1 含 null 丢弃与 key 排序 | `{'bvid': 'BV1xx411c7mD', 'cid': '12345678', 'fnval': '16', 'platform': 'pc', 'null_param': null}` | `1766736000` | `bvid=BV1xx411c7mD&cid=12345678&fnval=16&platform=pc&wts=1766736000` | `4670ddb3614b13ab2feff9634cc746a5` |
| V2 特殊字符剔除与编码 | `{'keyword': "a!b'c(d)*~ 中文 &+/", 'search_type': 'video', 'page': '1'}` | `1766736000` | `keyword=abcd%7E%20%E4%B8%AD%E6%96%87%20%26%2B%2F&page=1&search_type=video&wts=1766736000` | `93364901245fea63b9dca2a3cbe6981c` |

（V2 的 `keyword` 清洗后为 `abcd~ 中文 &+/`。）

---

## 1. 设备指纹与登录（passport）

### 1.1 网页首页预热（拿 buvid3）

- **URL**：`GET https://www.bilibili.com/`
- **签名**：否
- **用途**：获取 `Set-Cookie` 中的 `buvid3`、`b_nut`（非 JSON，200 HTML 忽略 body 只收 Cookie）。
- **约束**：仅在本地无 `buvid3` 时调用一次，见 0.4 铁律。

### 1.2 设备指纹 SPI（补 buvid4）

- **URL**：`GET https://api.bilibili.com/x/frontend/finger/spi`
- **参数**：无 | **签名**：否
- **响应 `data`**：`b_3`（string）、`b_4`（string）。
- **用途**：只取 `b_4` 补 `buvid4`；**禁止把 `b_3` 直接当 `buvid3` 写库**（见 0.4）。

### 1.3 导航信息（登录态 + WBI 密钥 + 用户昵称头像）

- **URL**：`GET https://api.bilibili.com/x/web-interface/nav`
- **参数**：无 | **签名**：否（路径不含 `/wbi/`）
- **响应 `data`**（字段参考 `NavData`）：

| 字段 | 类型 | 说明 |
|---|---|---|
| `isLogin` | bool | 是否登录（判断登录态以此为准） |
| `uname` | string? | 昵称（未登录可能无） |
| `mid` | int? | 用户 UID（`mid` 在 Dart 里用 `int`，防 32 位溢出） |
| `face` | string? | 头像 URL（可能 `http://` 或 `//` 开头，按第 6 节规范化） |
| `wbi_img` | object | `img_url`（string）、`sub_url`（string） |

- **注意**：未登录 HTTP 200、JSON `code=-101`、`data.isLogin=false`，`data.wbi_img` 有效。
- **Fixture**：`test/fixtures/nav.json`。

### 1.4 扫码登录：生成二维码

- **URL**：`GET https://passport.bilibili.com/x/passport-login/web/qrcode/generate`
- **签名**：否 | **不要带 `Origin`**
- **响应 `data`**（`QrGenerateData`）：`url`（string，用 `qr_flutter` 渲染成二维码的内容）、`qrcode_key`（string，轮询凭据）。
- 二维码有效期约 **180 秒**，超时停止轮询并提示刷新二维码。
- **Fixture**：`test/fixtures/qr_generate.json`。

### 1.5 扫码登录：轮询状态

- **URL**：`GET https://passport.bilibili.com/x/passport-login/web/qrcode/poll`
- **参数**：`qrcode_key`（string） | **签名**：否 | **不要带 `Origin`**
- **响应**：外层 `code == 0` 时，扫码状态看 **`data.code`**（不是外层 code！），`data.message` 为提示文案（`QrPollData`）：

| `data.code` | 状态 | UI 处理 |
|---|---|---|
| `0` | 登录成功 | **该次响应的 `Set-Cookie` 头里已下发 `SESSDATA` 等 Cookie**，Cookie 拦截器自动落库；**不要再请求 `data.url`**；随后执行「无 buvid3 则首页预热 + 补 buvid4 + 调 nav 校验」 |
| `86101` | 未扫码（Waiting） | 继续轮询 |
| `86090` | 已扫码待确认（Scanning） | 显示“已扫码，请在手机上确认” |
| `86038` | 二维码已过期（Expired） | 停止轮询，提示点击刷新 |
| 其他 | 未知异常 | 停止或提示 `data.message` |

- **节奏铁律**：间隔 **2000ms** 串行轮询（上一次响应回来再算下一次定时，不并发轮询）；总时长上限 **180s**；页面关闭/切走时取消轮询 Timer/Future（防孤儿轮询）。

### 1.6 退出登录

- v0.1 只做**本地登出**：清除内存与加密存储中的所有 Cookie、停止播放器，不调 B 站服务端 logout。

---

## 2. 搜索

### 2.1 稿件视频搜索（唯一内容搜索入口）

> **重要事实**：B 站音频区（au 号）接口已于 **2026-11-15 停运**（BiliPod `PlayUrlRepository` 注释明确记录）。**不存在独立的“音频搜索”或 au 号详情接口**，音乐内容全部以「稿件（视频）」形式存在，播放其音频流。UI 不要设计 au 号入口。

- **URL**：`GET https://api.bilibili.com/x/web-interface/wbi/search/type`
- **WBI 签名**：是
- **参数**：

| 参数 | 类型 | 值 |
|---|---|---|
| `keyword` | string | 搜索词（原样传入，签名时会自动清洗特殊字符；提交 HTTP 时参数同样走 `wbiEncode` 编码后的 query） |
| `search_type` | string | BiListen 固定传 `video`（v0.1 只搜视频稿件，不做 UP 主搜索） |
| `page` | int/string | 页码，从 `1` 开始 |

- **不传 `page_size`**：BiliPod 实测不传，B 站默认每页 20 条；分页是否还有下一页：`data.numPages > page || result.length >= 20`。
- **响应 `data`**（`SearchData` / `SearchItem`）：

| 字段 | 类型 | 说明 |
|---|---|---|
| `result` | list | 结果列表，可能为 null |
| `numPages` | int? | 总页数（可能缺省为 0） |
| `page` | int? | 当前页 |
| `v_voucher` | string? | **风控包标志**：非空表示命中风控（此时通常没有 `result`） |
| `result[].bvid` | string | 稿件 BV 号 |
| `result[].title` | string | 标题，**含 `<em class="keyword">` HTML 高亮标签**，需去标签并反转义常见实体（`&quot;`→`"`、`&amp;`→`&`、`&lt;`→`<`、`&gt;`→`>`） |
| `result[].pic` | string? | 封面 URL，可能以 `//` 开头（补 `https:`） |
| `result[].duration` | string? | 时长字符串 `"mm:ss"` 或 `"hh:mm:ss"`，需自行解析成秒；解析失败按 `0` 处理（`0` 表示未知，不据此过滤） |
| `result[].author` | string? | UP 主昵称 |
| `result[].play` | int? | 播放量 |

- **重要：协议层不做内容过滤**。BiliPod 在 `ContentRepository.search` 里做了「小于 10 分钟过滤」与分类过滤，那是它的播客业务规则。**BiListen 的协议层原样返回全部解析结果，不做时长过滤、不做分区/标题过滤**；过滤如需要应由上层业务显式开关控制，默认全部放行。
- **风控包处理流程（必须按此实现）**：
  1. 若响应 `code == 0` 且 `data.v_voucher != null` → 等待 **600ms**，本次请求**临时不携带 `buvid3`**（其他 Cookie 照常携带）重试**一次**；
  2. 重试后仍带 `v_voucher` → 返回业务错误「搜索被风控，请稍后再试」（可映射自定义码 `-1001`），**禁止继续重试**；
  3. 若 `code == 0` 且没有 `v_voucher`，即使 `result` 为空/null，也视为**正常的空结果**（不能当成风控）。

- **Fixture**：`test/fixtures/search.json`。

### 2.2 UP 主搜索（v0.1 不实现，仅作协议调研留档）

- **URL / 签名**：同 2.1，`search_type` 必须传字符串 **`bili_user`**。
- **实测铁律**：BiliPod 实测 `bilibili_user` / `user` / `all` 都会被降级为 `code=-1200`（被降级过滤的请求），**只能传 `bili_user`**。
- **响应 `data`**：`result`（list），元素字段（`UserSearchItem`）：`mid`（int）、`uname`（string）、`upic`（string，头像，补 https）、`usign`（string，签名）、`fans`（int）、`videos`（int）；风控同样看 `v_voucher`。
- **2026-12-27 用户拍板**：v0.1 暂不开发搜索 UP 主功能，代码与 UI 均不实现 UP 主 Tab 和 `bili_user` 调用；本节仅留作未来重启该需求时的参数参考。

---

## 3. 详情与选集

### 3.1 稿件详情（含分 P / 合集 / 付费标记）

- **URL**：`GET https://api.bilibili.com/x/web-interface/wbi/view`
- **WBI 签名**：是
- **参数**：`bvid`（string，必填）
- **响应 `data`**（`VideoViewData`）：

| 字段 | 类型 | 说明 |
|---|---|---|
| `bvid` | string | BV 号 |
| `aid` | int | AV 号 |
| `title` | string | 标题 |
| `pic` | string | 封面 |
| `desc` | string | 简介 |
| `duration` | int | 总时长（秒，int） |
| `owner` | object | `mid`（int）、`name`（string）、`face`（string） |
| `pages` | list | 分 P 列表：`cid`（int）、`page`（int，从 1 开始）、`part`（string，分 P 标题）、`duration`（int 秒） |
| `ugc_season` | object? | 合集信息：`sections[].episodes[]`（`bvid` string、`cid` int、`title` string、`arc`{`title`,`pic`,`duration`}）。无合集时不返回 |
| `rights` | object? | 付费/权限标记：`pay`（int，1=整稿付费）、`arc_pay`（int，1=单稿付费）、`ugc_pay`（int，1=充电专属）、`ugc_pay_preview`（int） |
| `stat` | object? | `like`（int）等，浏览无需用 |

- **选集生成规则（沿用 BiliPod）**：
  - 若 `ugc_season` 的 `sections` 展开后有有效剧集（`bvid` 非空且 `cid > 0`）：使用合集剧集列表，标记 `isSeason = true`（跨稿件合集里每集有自己的 `bvid` + `cid`，UI 标“合集”）；
  - 否则使用 `pages` 列表：`bvid` 用详情 `bvid`（兜底入参 `bvid`），`cid` 用 `pages[i].cid`，标题用 `part`（空则用详情 `title`），标记 `isSeason = false`（UI 标“分 P”）；
  - 若两者都为空，兜底单集 `{bvid, cid: data.pages?.first?.cid ?? 0, title}`。
- **付费内容处理（合规红线）**：`rights.pay == 1 || rights.arc_pay == 1 || rights.ugc_pay == 1` 时，UI 标记「付费/充电专属」，**不提供绕过播放逻辑**；实际能否播放完全由当前登录账号的 `playurl` 权限决定。
- **补 `cid` 规则**：搜索接口返回的条目 `cid` 未知（为 null）。首次播放该 `bvid` 前先调一次详情拿 `cid`（默认取第一集 `cid`，单集选播除外），结果按 `bvid` 缓存在内存中复用，**禁止每次切歌/续播都重复请求 view**。
- **Fixture**：`test/fixtures/view.json`。

---

## 4. 取流与音频 CDN（播放核心）

### 4.1 获取 DASH 播放地址（playurl）

- **URL**：`GET https://api.bilibili.com/x/player/wbi/playurl`
- **WBI 签名**：是
- **请求参数（BiliPod 基线参数，已实测）**：

| 参数 | 值 | 说明 |
|---|---|---|
| `bvid` | string | 稿件 BV |
| `cid` | string/int | 分 P 的 cid（必填，不能传 0，先用 3.1 补全） |
| `fnval` | `16` | 只要 DASH，不要 FLV |
| `fnver` | `0` | 固定 |
| `fourk` | `1` | 固定（与音频关系不大） |
| `platform` | `pc` | 固定。**因为用 `pc`，CDN 必须配桌面 `MEDIA_UA`（见 0.2）** |

- 基线参数**不传 `qn`**（与 BiliPod `BiliApiService.playUrl` 一致）。`qn` 或额外 `fnval` 位对 FLAC/Hi-Res 获取的影响列入**第 8 节待登录态验证项**，未经验证不要写死假设。

- **响应 `data`**（`PlayUrlData` / `DashAudio`）：

| 字段 | 类型 | 说明 |
|---|---|---|
| `timelength` | int? | 总时长（毫秒） |
| `dash` | object? | DASH 信息；部分老稿件可能只有 `durl` |
| `dash.duration` | int? | 时长 |
| `dash.audio` | list? | 音频流数组（可能多个码率档位） |
| `dash.audio[].id` | int | **档位标识**（实测见下表） |
| `dash.audio[].base_url` / `baseUrl` | string | 音频直链（注意两种命名都要兼容解析！BiliPod 用 alternate 同时兼容） |
| `dash.audio[].bandwidth` | int | 带宽/码率（bps） |
| `dash.audio[].mime_type` | string? | 如 `audio/mp4` |
| `dash.audio[].codecid` | int? | 编码 id（本实现不强依赖，异常解码失败再处理） |
| `durl` | list? | 非 DASH 兜底：`url`（或 `base_url`）、`length`（毫秒）；只有无可用 `dash.audio` 时兜底取第一项 |

- **2026-12-26 实测响应（未登录，某音乐稿件）**：`dash.audio` 共 3 项：

| 实测 `id` | 实测 `bandwidth`（约） | 对应档位含义 | `mime_type` |
|---|---|---|---|
| `30216` | `51791`（≈52 kbps） | 64K 流畅档 | `audio/mp4` |
| `30232` | `93932`（≈94 kbps） | 132K 标准档 | `audio/mp4` |
| `30280` | `181055`（≈181 kbps） | 192K 较高档 | `audio/mp4` |

  说明：`bandwidth` 随具体稿件编码浮动，**不能拿 bandwidth 精确数值判断档位**；选择音质时优先按 `id` 匹配目标档，目标档不存在时按 `bandwidth` 排序取满足要求的最大值（`auto` 取 `bandwidth` 最大）。FLAC 与 Hi-Res 的 `id` 未在本次未登录响应中出现，**需在阶段 2 用登录 Cookie 实测后再补入映射表**（见第 8 节），禁止凭记忆写死未验证的 id。
- 若 `dash.audio` 为空且 `durl` 非空，使用 `durl[0].url` 兜底；两者都无 → 抛出「未取到可播放音频地址」（提示登录或稿件无权限/不存在）。
- **Fixture**：`test/fixtures/playurl.json`。

### 4.2 音频流请求与播放规则（实现层必读）

1. **请求头**：必须用 0.2 表的「音频流 CDN 请求」列：`MEDIA_UA`（桌面 UA）+ `Referer` + `Origin` + 已登录时的 `Cookie: SESSDATA=...`。Android 传给 `just_audio` 的 `AudioSource.http(..., headers: ...)`，Windows 传给 `media_kit` 的 `Media(url, httpHeaders: ...)`。不带的后果实测为 **HTTP 403**。
2. **直链时效**：`base_url` 携带时效 token（BiliPod 注释约 2 小时），**只允许内存缓存并记录 `expiresAt`（带至少 5 分钟安全余量），禁止把直链当永久地址存进数据库**。
3. **过期与 403/410 恢复**：播放中或起播时出现 HTTP 403 / 410 或链接临近过期 → 重新请求一次 `playurl`（若是 `-403`/`-352` 则同时刷新 WBI key）拿到新直链，**从上次播放进度 `position` 继续播放**（无缝续播），而不是从头重播。
4. **请求频率控制**：
   - 短时间高频请求 `playurl` 会触发 `-352`/`-412` 风控；
   - **预取下一首最多只预取紧邻的 1 首**，且只在当前首开始稳定播放后延迟预取；预取失败静默放弃，不在后台循环重试；
   - 预取仅作缓存当前 `StreamInfo`，真正出错仍走第 3 条的实时重解析。
5. **失败跳下一首**：非网络抖动的硬错误（如付费无权 `-404`、无权限）不要死循环重试同一首，记录错误并尝试队列下一首。

---

## 5. 收藏与历史（本地存储为主 + 阶段 9A 云端只读）

- **产品约定（对应 PRD 与 AGENTS 铁律 12）**：BiListen 的「本地收藏 / 本地历史」始终是**应用本地功能**（本地 SQLite 存储 `bvid`/`cid`/标题/封面/UP主/时长/收藏或播放时间），**不调用 B 站写收藏接口、不上传本地记录**。
- **阶段 9A 已落地（2026-12-29 用户拍板）**：资料库新增第 3 个 Tab「云端」，在登录态下**只读**调用以下 3 个接口（全部 GET、路径不含 `/wbi/` 不签名、无需 csrf、由 `BiliClient` 自动携带 `CookieJar` 中的登录 Cookie）。**只在线展示与点击起播，不把云端列表写入本地 SQLite；协议层对 `list`/`medias` 完整解析不按时长/类型丢弃，非视频条目由 UI 显式标注并提示。**
- **未在客户端实现（仍不做）**：写入 B 站收藏、同步本地收藏到 B 站、删除 B 站云端历史等一切写接口。

### 5.1 用户创建的收藏夹列表（只读，需登录）

- `GET https://api.bilibili.com/x/v3/fav/folder/created/list-all`
- 参数：`up_mid`（int，用户 mid） | **签名**：否（路径不含 `/wbi/`） | **Cookie**：UI 仅登录态查询（查自己的全部收藏夹含私密夹需登录）；**2026-12-29 线上匿名实测**：传公开 UP 主 `up_mid` 未登录亦返回 `code=0`（样本返回 18 个公开收藏夹，`id=90917946` 与 `fid=909179` 确认不同）
- 响应 `data.list`（未创建收藏夹时可能为 null，客户端按空列表处理）：`id`（int，**收藏夹 media_id**，注意叫 `id` 不是 `fid`）、`fid`（int）、`title`（string）、`media_count`（int）、`mid`（int）。

### 5.2 收藏夹内容（只读，需登录）

- `GET https://api.bilibili.com/x/v3/fav/resource/list`
- 参数：`media_id`（int，传上一接口的 `id`）、`pn`（int，默认 1）、`ps`（int，默认 20）、`platform`（`web`） | **签名**：否 | **Cookie**：UI 仅登录态查询（**2026-12-29 线上匿名实测**：公开收藏夹 `media_id=90917946` 未登录返回 `code=0`）
- 响应 `data`：`medias`（list，可能 null）、`has_more`（bool，是否还有下一页）。
- `medias[]`：`id`（int）、`bvid`（string?）、`title`（string?）、`cover`（string?，不是 pic，线上实测为 `http://i*.hdslb.com/...` 由客户端规范化 `https://`）、`duration`（int 秒，2026-12-29 线上实测为 `int` 如 `229`）、`type`（int，**2 表示视频稿件**）、`upper`（object，`name` string）。
- **协议与 UI 职责边界（铁律 12）**：协议层保留 `type` 并原样返回所有条目；列表无 `cid`，`TrackRef.cid` 传 `null` 由播放前详情补全并缓存；UI 对 `type != 2` 或 `bvid` 为空的条目标注「非视频收藏（类型 X）」并在点击时给出提示、不强行起播、不静默丢弃。

### 5.3 B 站云端播放历史（只读，需登录）

- `GET https://api.bilibili.com/x/web-interface/history/cursor`
- 参数：`max`（int，首次 0）、`view_at`（int，首次 0）、`business`（string，默认空串） | **签名**：否 | **需登录 Cookie**（**2026-12-29 线上匿名实测**：未登录返回 `code=-101`，客户端 `friendlyMessage` 映射为「账号未登录」）
- 响应 `data`：`list`（list，可能 null）、`cursor`（object：`max` int、`view_at` int、`business` string，**`cursor.max == 0` 表示没有下一页**，下一页传 `max = cursor.max`、`view_at = cursor.view_at`、`business = cursor.business`）。
- `list[]`：`title`、`cover`、`duration`（int 秒）、`author_name`、`view_at`（int 秒级时间戳）、`progress`（int 秒，上次观看进度，部分条目可能为 0 或缺省，客户端按 0 兜底）、`history`（object：`bvid`、`cid` int、`oid` int、`business` string）。
- 客户端行为：点击条目用 `history.bvid` + `history.cid` 构造 `TrackRef` 直接起播；`progress > 0` 且距结尾超过 3 秒时通过 `playTrack(initialPosition:)` 断点续播。分页合并按 `bvid|cid|view_at` 去重防游标边界重复。

---

## 6. 图片 URL 处理（实测）

- 接口返回的 `pic` / `face` / `cover` / `upic` 常见两类非标准形式：
  - 协议相对：`//i1.hdslb.com/bfs/...` → 转为 `https://i1.hdslb.com/bfs/...`（补 `https:`）；
  - 明文 http：`http://i1.hdslb.com/...` → 替换为 `https://i1.hdslb.com/...`。
- **防盗链实测（2026-12-26）**：`hdslb.com` 封面图带或不带 `Referer` 均返回 `200 image/jpeg`。因此图片加载只需规范化 `https:`，**不需要特殊 Referer 拦截器**；如后续个别 CDN 域名 403 再加 `Referer`。
- **注意**：B 站 CDN 域名加入 Flutter 图片磁盘缓存时，URL 带 `http://` 会被 ATS/网络安全配置拦截，统一在入口处规范化成 `https://`。

---

## 7. 单测 fixture 清单（已入库 `test/fixtures/`，来源与脱敏方式逐份注明）

| fixture 文件 | 对应接口 | 内容与脱敏说明 |
|---|---|---|
| `test/fixtures/nav.json` | `x/web-interface/nav`（未登录） | `code=-101`、`isLogin=false`，含真实可用的 `wbi_img`（WBI key 为公开参数，保留原值供单测解析出 0.6 的两个 key） |
| `test/fixtures/qr_generate.json` | `x/passport-login/web/qrcode/generate` | 真实 `code`、`data.url`、`data.qrcode_key`（未扫码的一次性 key，早已过期，非凭证） |
| `test/fixtures/search.json` | `x/web-interface/wbi/search/type`（`search_type=video`） | `code=0`、`numPages`、`result` 前 3 条；标题/UP主已替换为 `<脱敏标题>`/`<脱敏UP主>`，字段名与类型为真实返回 |
| `test/fixtures/view.json` | `x/web-interface/wbi/view` | `code=0`，含 `bvid`、`aid`、`pic`、`rights` 全部真实布尔位字段、`owner`、`pages` 前 3 项；标题/简介/UP主脱敏 |
| `test/fixtures/playurl.json` | `x/player/wbi/playurl` | 未登录真实 3 个音频流（id `30216`/`30232`/`30280`，真实 `bandwidth`/`mime_type`/`codecid`），`base_url` 已脱敏为占位地址（避免写入真实时效直链） |
| `test/fixtures/fav_folder_list.json` | `x/v3/fav/folder/created/list-all` | 阶段 9A 按真实字段结构构造的脱敏样例：2 个收藏夹，覆盖 `id`≠`fid` 区分与 `media_count` |
| `test/fixtures/fav_resource_list.json` | `x/v3/fav/resource/list` | 阶段 9A 脱敏样例：含 1 条 `type=2` 视频（协议相对 `cover`）+ 1 条 `type=3` 非视频（空 `bvid`），用于验证协议层不丢弃非视频条目、`has_more` 分页 |
| `test/fixtures/history_cursor.json` | `x/web-interface/history/cursor` | 阶段 9A 脱敏样例：含 `cursor.max/view_at/business`、`list[].history.{bvid,cid,business}` 与 `progress` 续播字段 |
| `test/fixtures/cloud_fav_resource_online.json` | `x/v3/fav/resource/list` | **2026-12-29 真实线上匿名响应原样精简**：取洛天依官方公开默认收藏夹（`media_id=90917946`）前 4 条 `medias` 与真实 `has_more`（bool）字段原样保留，无任何当前用户隐私数据，用于锁定真实字段类型（`duration` int、`type` int、`http://` cover） |

协议层单测要求：
- 用 fixture 文件（`rootBundle` 或 `File` 读取，纯 Dart 测试用 `dart:io File`）做 JSON 反序列化测试；
- WBI 签名测试不依赖网络，直接断言 0.6 三组 `w_rid` 和 `mixinKey`；
- 网络行为测试用 `dio` 的自定义 `HttpClientAdapter` 注入假响应，验证：WBI 拦截器只对 `/wbi/` 生效、`nav` 返回 -101 时仍提取到 key、Cookie 会话不过期删除、`v_voucher` 触发「去 buvid3 重试一次」逻辑。

---

## 8. 待验证 / 待产品确认项（不得臆造）

1. **FLAC / Hi-Res 音质参数与 id 映射【待登录态实测】**：需一个已登录账号的 Cookie，在阶段 2 联调时确认：`playurl` 基线参数下 `dash.audio` 是否会返回 FLAC/Hi-Res 项及其 `id`，是否必须传 `qn` 或附加 `fnval` 位（如 `4048` 等候选值——**仅是候选假设，必须实测验证后才能写入正式映射**）。验证前 `AudioQuality.flac / hiRes` 若匹配不到 `dash.audio` 中对应项，一律降级到当前可用最高 `bandwidth`。
2. **搜索范围【已于 2026-12-27 拍板】**：音频区 au 接口已停运，UP 主搜索 v0.1 暂不开发；BiListen v0.1 搜索入口唯一且固定为 `search_type=video`（2.1 节）。
3. **云端收藏夹 / 云端历史线上登录态实测【匿名部分已线上实测通过，账号登录态待用户亲手验收】**：
   - **已线上实测通过（2026-12-29 匿名只读）**：游客 buvid 暖机后，`list-all`（`up_mid=36081646`）匿名返回 `code=0` 共 18 个收藏夹，`id`≠`fid` 验证属实；`resource/list`（`media_id=90917946`）匿名返回 `code=0`，`has_more`（bool）、`duration`（int 秒）、`type`（int）、`cover`（`http://`）、`upper.name` 与 `bvid` 全部经项目 `BiliClient` + `CloudLibraryRepository` 真实解析正确（对应 fixture `cloud_fav_resource_online.json`）；`history/cursor` 匿名返回 `code=-101` 正确提示「账号未登录」。
   - **未执行项（如实标注）**：真实账号 `SESSDATA` 下的**自己的全部收藏夹（含私密收藏夹）可见性、登录后收藏夹详情翻页、云端历史 `cursor` 游标分页与 `progress` 断点续播**尚未在阶段 9A 本轮做线上登录态联调，留待用户扫码登录后实机验收，不写成已通过。

---

## 9. 二期 9B：Windows 原生 SMTC 接口契约与实机验收记录（本地实测，2026-12-29）

### 9.1 原生与 FFI 契约（`windows/bilisten_smtc/bilisten_smtc.cpp` ↔ `native_smtc_bridge.dart`）
- 交付物：自研 C++/WinRT 动态库 `bilisten_smtc.dll`（CMake 独立 SHARED target `bilisten_smtc`，链接 `WindowsApp.lib` 与 `ole32`，C++20 + `/EHsc`，**零新增 pub 依赖**，Dart 侧仅用内置 `dart:ffi` + 系统 `msvcrt.dll` 的 `malloc/free` 成对分配释放 UTF-8 缓冲，不依赖未授权的 `package:ffi`）。
- 线程与 COM 模型：
  - 通过 `ISystemMediaTransportControlsInterop::GetForWindow(hwnd, IID_ISystemMediaTransportControls, ...)` 绑定 BiListen 主窗口 HWND（Win32 桌面无 UWP CoreWindow，不能用 `GetForCurrentView`）；
  - 所有 WinRT 对象仅在专用 STA 工作线程创建和操作，线程运行标准消息泵（`MsgWaitForMultipleObjects` + `PeekMessage`），下行 FFI 仅拷贝参数进 mutex 保护的队列立即返回；
  - 上行 WinRT 事件回调只写整数事件码进内存队列，Dart `Timer.periodic`（默认 200ms）主动轮询拉取，**绝不在非 Dart 线程执行 FFI 回调**；
  - `bilisten_smtc_stop()` 幂等置停、唤醒并 `join` 工作线程、注销订阅、释放 SMTC 对象并 `RoUninitialize`/`CoUninitialize` 平衡公寓初始化。
- 导出函数（纯 C ABI，`extern "C"`）：
  - `uint32_t bilisten_smtc_start(int64_t hwnd)`：启动工作线程并异步初始化 SMTC（幂等）；
  - `uint32_t bilisten_smtc_set_enabled(int32_t enabled)`：开启/暂停上行事件与面板展示；关闭时置 `MediaPlaybackStatus::Stopped` 并清理显示状态，使系统会话从会话列表关闭；
  - `void bilisten_smtc_set_metadata(const char* title, const char* artist, const char* coverUrl, int64_t durationMs, int32_t canNext, int32_t canPrevious, const char* coverPath)`：更新标题、UP 主（Artist）、封面与前后曲按钮可用性。**只更新元数据，不写 `TimelineProperties`**（防止补封面/补标题把播放位置清零）；封面优先用本地文件 `StorageFile::GetFileFromPathAsync` + `RandomAccessStreamReference::CreateFromFile`，失败回退 `CreateFromUri(coverUrl)`；
  - `void bilisten_smtc_set_playback(int32_t statusCode, int64_t positionMs, int64_t durationMs)`：更新 `PlaybackStatus` 与 `TimelineProperties`（`statusCode`：`1`=Playing、`2`=Paused、`0`/其它=Stopped；`positionMs`、`durationMs` 单位毫秒，内部乘 10000 转 WinRT 100ns tick）；
  - `int32_t bilisten_smtc_poll_event(int64_t* outValue)`：非阻塞弹出一个事件，返回 `0` 表示空队列；返回非零 `code` 时 `*outValue` 为附加值：
    - `1` Play、`2` Pause、`3` Next、`4` Previous、`5` Stop（对应 `PlaybackStatusChanged` 按钮事件与 `ButtonPressed`）；
    - `6` Seek：`outValue` 为目标毫秒（C++ 合并连续拖动产生的尾部多个 Seek，只派发最终落点，避免播放引擎抖动）；
    - `7` 初始化结果：`outValue == 0` 表示 SMTC 成功获取，非 0 为 HRESULT 错误码。
  - `void bilisten_smtc_stop()`：幂等停止并 join 工作线程、销毁 SMTC 会话。

### 9.2 Dart 策略层契约（`lib/src/desktop/smtc/`）
- `SmtcBridge`（纯 Dart 抽象）与 `NoopSmtcBridge`（`const` 构造）：测试与 Android / 非桌面环境使用 Noop；`NativeSmtcBridge.tryOpen()` 仅在 `Platform.isWindows && FLUTTER_TEST != 'true'` 时实例化（`desktop_shell_providers.dart`），DLL 缺失安全回退 Noop。
- `SmtcController` 状态映射与节流：
  - `mapStatusCode`：`playing → 1`，`paused / loading → 2`，`idle / completed / error → 0`；`idle` 无曲目时清空标题并 Stopped。
  - 曲目唯一身份：`trackKey = '$bvid:${cid ?? 0}'`（不含易后补的封面/分集标题字段，避免起播补全时误判切歌）。
  - 时间线刷新条件：`force || trackChanged || statusChanged || seekDetected || durationChanged`（`durationChanged` 比较当前 `s.duration` 与上次推送值，**不使用 `TrackRef.durationSec` 整稿总时长兜底**——多 P 稿件整稿 `durationSec` 远大于当前分集时长，首帧估值修正为真实分集时长时必须立即刷新）。
  - 封面补发：`coverFileLoader`（生产为 `SmtcCoverCache.instance.load`）异步下载完成后补发一次纯 `setMetadata(coverPath: ...)`，校验 `_coverRequestSeq` 与 `trackKey` 确保切歌后旧封面作废不串图；元数据补发绝不携带 `setPlayback`，不干扰进度。
- 热键互斥（`DesktopShellService` + `DesktopHotkeyGateway.register(includePhysicalMediaKeys: ...)`）：
  - 默认 `smtcEnabled = true`（持久化键 `biting.desktop.smtc_enabled`）；
  - 仅在收到 `initResult` 且 `value == 0` 后回调 `onSmtcActiveChanged(true)` → 桌面壳重注册热键时 `includePhysicalMediaKeys = false`（跳过 `NativeKey179/176/177`，只保留 `Ctrl+Alt` 三组备用键）；
  - init 失败、超时（默认 1800ms）或用户在设置页关闭 SMTC → 回调/执行恢复 `includePhysicalMediaKeys = true`（恢复物理媒体键热键）；
  - 托盘退出 / 关闭清理 / `dispose` 先释放 `SmtcController` 与热键，回调受 `_disposed || _isQuitting || _resourcesCleaned` 守卫，绝不产生退出后幽灵热键重注册。

### 9.3 Windows 实机系统级验收实测记录（2026-12-29，本机 Win11 x64 Release 包）
- 验收工具：独立编译的 C++/WinRT 外部探针 `smtc_probe.exe`（位于 `.refs/win_acceptance/` 临时目录、gitignore 不入库；使用 `GlobalSystemMediaTransportControlsSessionManager.RequestAsync()` 枚举系统真实会话、读取元数据/时间线并真实打开封面流读字节魔数，支持 `TryPlayAsync/TryPauseAsync/TrySkipNextAsync/TrySkipPreviousAsync/TryChangePlaybackPositionAsync` 模拟系统面板按键与拖动）。
- **状态枚举实测说明**：探针读到的 `GlobalSystemMediaTransportControlsSessionPlaybackInfo.PlaybackStatus` 数值实测 **Playing = 4、Paused = 5**（与 `MediaPlaybackStatus` 枚举数值不同，与 `IsPlayEnabled`/`IsPauseEnabled` 互斥翻转交叉验证一致），勿误判为常量宏混用。
- 实测通过项（全部实机执行）：
  - **元数据与封面流**：起播后 `ID=bilisten.exe`，`TITLE=夜に駆ける - From THE FIRST TAKE - YOASOBI` / `Video_1793868048939_667第2版`，`ARTIST` 正确；封面 `THUMB=BYTES(412098, JPEG, FF D8 FF E0 ...)` 与 `BYTES(359794, JPEG, ...)` 真实可读，切歌后封面流随曲目精准切换；
  - **真实分集时长**：第 1 首 `EndMs=248546`（≈4:08 分集真实时长，非整稿 11732s）、第 2 首 `EndMs=159957`；首帧估值修正后 SMTC 时间线自动更新为真实时长；
  - **SMTC 面板反向控制**：系统 `TryPauseAsync` → 播放器暂停且间隔 2s 两次读取 `PosMs` 保持不变；`TryChangePlaybackPositionAsync(20000ms)` → `PosMs=20000` 精确落点；`TryPlayAsync` → 恢复播放；`TrySkipNextAsync` / `TrySkipPreviousAsync` → 在多首队列中真实切换至另一首/切回原曲并更新标题与封面；
  - **物理媒体键互斥**：SMTC 确认接管后发送物理扫描码 `VK_MEDIA_PLAY_PAUSE (0xB3)` 两次，依次精确单次切换 `Playing → Paused → Playing`（无 App 热键抢触发导致的双跳）；
  - **设置页 SMTC 开关实窗点击**：关闭开关后探针 `TOTAL_SESSIONS=0`（BiListen 系统会话释放消失），再发物理媒体键由 App 原有全局媒体键热键成功接管单次暂停；重开开关后 `TOTAL_SESSIONS=1` 恢复，标题、封面、当前暂停态正确同步；
  - **托盘与退出清理**：真实鼠标点击标题栏 X 后窗口隐藏（`IsWindowVisible=False`）、进程继续驻留、音频与 SMTC 播放不中断；外部直接 `WM_CLOSE`（不可取消关闭路径）后 `bilisten.exe` 进程数为 0、`TOTAL_SESSIONS=0`、无任何残留 `smtc`/`biting` 孤儿进程。
- **未执行项（按验收诚信铁律如实标注）**：
  - 用户在本机 Win11 定制 XAML 任务栏上用鼠标亲手右键点击托盘图标并点「退出 BiListen」菜单项的物理点击动作未自动执行（`ToolbarWindow32` 不存在于该定制任务栏）；其内部 `quitApplication()` 调用的 `_cleanupResourcesBeforeExit()` 与原生 `requestClose/postNativeCloseMessage` 清理路径已在退出测试中验证进程退出与 SMTC 会话清零。留待用户亲手右键托盘点一次「退出 BiListen」做最终手感确认。
  - 本机尚未做干净 Windows 全新解压 CI 绿色包的双击启动体验（本地已用临时 zip 通过 `release_tool.py verify-win-zip` 包含 `bilisten_smtc.dll` 校验）；远端 CI / Build Windows 因遵守「未经确认不 push」尚未触发。

---

## 10. 二期 9C：歌词展示与 Windows 桌面悬浮歌词契约（2026-12-29 实现与实测）

> **边界铁律**：歌词仅拉取**歌词文本与元信息**，绝不下载或播放任何第三方音频，BiListen 播放音频 100% 来自 B 站 `playurl`；歌词是**行级 LRC**（不做逐字卡拉 OK 时间戳）；Android 不做系统级悬浮窗。本阶段**零新增 pub 依赖**。

### 10.1 B 站 CC / AI 字幕接口（经 `BiliClient`，仅登录态尝试）

- **轨道列表接口**：`GET https://api.bilibili.com/x/player/wbi/v2`
  - 必须走协议层 `BiliClient` 并带 WBI 签名（`WbiSignInterceptor` 自动处理 `/wbi/` 路径），自动带 CookieJar 下发的登录 Cookie（绝不手动拼 Cookie 字符串）。
  - 参数：`bvid`、`cid`（当前分集真实 cid）。
  - 响应路径：`data.subtitle.subtitles[]`，轨道元素字段（已按实测/契约解析）：
    - `id`（int）、`lan`（如 `zh-CN` / `ai-zh`）、`lan_doc`（展示名）、`subtitle_url`（带 `//` 前缀需补 `https:`）、`type`、`ai_type`、`ai_status`。
  - **登录态差异（2026-12-29 实测）**：游客（无 `SESSDATA`）请求 `subtitles` 恒为空数组，因此歌词仓库**只在 `authState` 为已登录态时**请求 `x/player/wbi/v2` 字幕；游客直接走网易云 LRC，避免无效 WBI 调用。
  - `subtitle_url` 带 `auth_key` 时效签名（约 30 分钟过期），**只存内存会话缓存，绝不持久化到磁盘或日志**。
- **CC 字幕轨道优先级**：人工中文（`lan` 以 `zh` 开头且非 AI） > 其它人工字幕 > AI 中文（`ai_type`/`ai_status` 标识或 `lan` 以 `ai-` 开头且中文） > 其它 AI 字幕；最多尝试前 **2** 轨（某轨拉取失败或解析有效行 `< 3` 行时自动换下一轨，避免单行广告字幕误判成功）。
- **字幕 JSON（BCC）拉取与安全白名单**：
  - 使用独立 Dio（不带 B 站 Cookie 拦截器）GET `subtitle_url`（`//` 自动补 `https:`）。
  - **Host 白名单**：仅允许 `hdslb.com` / `bilibili.com` 及其子域（`host == domain || host.endsWith('.$domain')`），防接口被污染指向任意第三方地址。
  - BCC JSON 结构：`body[]`，每项 `from`（秒，double/int）、`to`（秒，double/int）、`content`（文本字符串）；转换为毫秒时间轴 `LyricLine`，有效行 `< 3` 视为无效轨。

### 10.2 网易云公开 LRC 兜底接口（独立 dio，绝不携带 B 站 Cookie）

- **独立 `Dio` 实例**：不复用 `BiliClient`，不使用 B 站 Cookie 拦截器，并显式剥离 `Cookie` 请求头（线上冒烟 `cookieLeak=false` 已验证）；固定请求头：
  - `User-Agent`: `Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36`
  - `Referer`: `https://music.163.com/`
- **限流与超时**：全局串行节流队列 `_scheduleNetease`（相邻请求起始间隔 ≥ **450ms**），`connectTimeout` / `receiveTimeout` 均为 **6s**。
- **搜索接口**：`POST https://music.163.com/api/cloudsearch/pc`
  - `Content-Type: application/x-www-form-urlencoded`，表单字段：`s=<关键词>`、`type='1'`（单曲）、`limit=<条数，自动链路默认 8、手动重搜 10>`、`offset='0'`。
  - 返回：`code == 200` 且 `result.songCount == 0` 时 `result.songs` **缺省为 null**——这是**真实空结果**，正常返回空列表 `[]`，**绝不重试**。
  - 候选字段：`result.songs[].id`（int 歌曲 id）、`name`（歌名）、`artists[].name`（歌手，多歌手以 ` / ` 拼接展示）、`duration`（**毫秒**，double/int）。
  - **异常重试（实机修复 #7 收敛在仓库层）**：网络超时 / Dio 异常 / `code != 200` 等非真空异常时，最多尝试 **2** 次：第 1 次失败后**在节流队列外**退避 `searchRetryDelay`（默认 **350ms**，不阻塞其它排队请求），第 2 次请求 `Options.headers` 强制加 `'Connection': 'close'`（不复用可能半开的 keep-alive 连接——实测冷连接偶发 6163ms 超时、新连接 125~188ms 即恢复）。2 次均异常时：`throwOnError=true`（手动重搜）抛 `LyricsSearchException`；`throwOnError=false`（自动链路）返回 `[]` 继续尝试下一关键词或交候选态。UI 层 `searchManually` 只调一次仓库，**绝不嵌套重试放大请求**（避免 2×2=4 次请求）。
- **歌词接口**：`GET https://music.163.com/api/song/lyric?id=<songId>&lv=1&kv=1&tv=-1`
  - 解析 `lrc.lyric`（LRC 原文，含 `[mm:ss.xx]` 时间标签）；`nolyric == true` 或无 `lrc.lyric` 视为该曲无文本歌词（跳过尝试下一候选）。
  - 只取 `lrc`（行级 LRC），不取逐字 `yrc`。
- **关键词清洗与时长防错配（`LyricsRepository.resolveLyrics`）**：
  - 标题清洗：剥离 `【...】`、`[Official Video]`、`MV`、`4K`、`Hi-Res` 等噪声括号/标签（保留歌名核心，如 `夜に駆ける`）；分 P 标题为 `P1`/`1`/`01` 等纯序号或纯噪音标题时跳过无意义 `partTitle`，优先用 `track.title`（主标题，往往带歌名与版本）+ 清洗后副标题组合检索。
  - 多关键词降级：完整关键词 → 去掉尾部修饰的短关键词（`fallbackShortKeyword`）等有序尝试。
  - **时长容差护栏**：优先比较候选 `duration`（ms）与**当前分集真实播放时长**（引擎解析出的 `state.duration`，**严禁用 `TrackRef.durationSec` 多 P 整稿总时长兜底**——实机曾出现整稿 11732s 污染匹配的问题）；容差 `durationToleranceMs = 30000`（30s）。
    - 容差内最多按相关度/时长接近度试前 **3** 个候选拉歌词；匹配成功缓存 `LyricBundle` 到 `_sessionCache`（`bvid:cid` → bundle），**空结果/候选态不写 `_sessionCache`**。
    - 全部候选超容差：返回 `LyricResolveType.candidates`（`ranked.take(8)` 个候选），UI 提示「找到同名歌曲但版本时长差距较大，请手动确认歌词版本」，**不盲目上屏错配歌词、不发 lyric 请求**。当前播放时长未解析出来（≤0）时不以整稿时长卡容差。
  - **手动匹配记忆（仅本地）**：持久化于 `shared_preferences` 键 `biting.lyrics.manual_matches`（JSON map：`"bvid:cid"` → `{songId, name, artist}`，最多保留 **200** 条，淘汰最旧；不含 Cookie、不上传）。手动选择候选后立即拉歌词命中并记忆；「恢复自动匹配」清除该分集记忆与 `_sessionCache[key]` 并强制 `forceRefresh` 重新走自动链路。
- **联网冒烟**：`dart run tool/smoke_lyrics.dart`（只拉歌词文本，检查清洗/TAKE 版时长优选/普通版匹配/超容差候选护栏/手动记忆命中/网易云零 Cookie 6 项，成功打印 `LYRICS_SMOKE_ALL_PASSED`）。

### 10.3 Windows 桌面悬浮歌词原生 FFI 契约（`windows/bilisten_lyrics/bilisten_lyrics.cpp` ↔ `native_desktop_lyrics_bridge.dart`）

- **交付物**：自研 C++ Win32 GDI+ 分层置顶小窗 DLL `bilisten_lyrics.dll`（CMake `bilisten_lyrics` SHARED target，C++17 + GDI+ `gdiplus.lib`），纯 C ABI `__stdcall` 导出，**零新增 pub 依赖**，Dart 侧用内置 `dart:ffi` + `msvcrt.dll` 分配释放 UTF-8 参数。
- **窗口与线程模型（安全无孤儿）**：
  - **全部窗口操作在 Flutter 主平台线程同步执行**（与 Win32 UI 线程一致），无自建工作线程、无自建消息循环、无跨线程 FFI 回调；
  - 窗口类名 `BiListenDesktopLyricsWindow`，样式 `WS_POPUP`，扩展样式 `WS_EX_LAYERED | WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE`（不抢焦点、不出现在 Alt+Tab/任务栏按钮）；基尺寸 `920×116` 像素（按 `fontScale` 80~160% 等比缩放，`920*scale × 116*scale`），圆角分层半透明深绿黑胶囊，绘制当前行 + 下一行。
  - **隐藏代理 Owner（Proxy Owner）**：`owner` 不绑主窗 HWND（避免 Win32 在主窗最小化/`SW_HIDE` 进托盘时连带隐藏 owned 窗口清掉 `WS_VISIBLE`），也不留空 owner（避免置顶歌词窗成为 Z 序最前无 owner 可见窗，被 `.NET Process.MainWindowHandle` 误识别为进程主窗）。改为 DLL 内自建一个 `WS_POPUP`、0×0、类名 `Static`、带 `WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE` 且**从不 `ShowWindow` 的隐藏辅助窗口 `proxyOwner`** 作为歌词窗 owner。
  - `WndProc` 拦截 `WM_SYSCOMMAND` 的 `SC_MINIMIZE` / `SC_MAXIMIZE`（返回 0 不执行默认最小化，防止悬浮窗被系统缩成屏幕角落遗留小条）；拖动结束与鼠标滚轮缩放后调用 `ClampFullyIntoWorkArea` 把整个窗口完整夹取在当前显示器工作区内（滚轮以中心为锚点缩放后重新夹取右/下边缘，防超出屏幕）。
  - 锁定态在扩展样式中置位 `WS_EX_TRANSPARENT`（`0x20`，未锁定 `exStyle=0x08080088`、锁定 `0x080800A8`）实现**真实鼠标穿透**；未锁定时支持按住正文拖动位置、滚轮缩放字号、右上角「锁定」与「关闭」小按钮。
- **导出函数（FFI 签名）**：
  - `uint32_t bilisten_lyrics_show(int64_t ownerHwnd, int64_t x, int64_t y, int32_t fontScalePercent)`：幂等创建窗口（首次创建 `proxyOwner`）并 `SW_SHOWNOACTIVATE` 显示；`fontScalePercent` 合法范围 80~160；返回 `0` 成功、非 0 失败码。`ownerHwnd` 仅兼容保留入参（C++ 内部实际使用 `proxyOwner` 并注释说明原因）。
  - `void bilisten_lyrics_update(const char* currentLine, const char* nextLine, int32_t hasLyric)`：更新 UTF-8 当前行/下一行文本与是否有歌词标记并重绘。
  - `void bilisten_lyrics_set_locked(int32_t locked)`：设置锁定（鼠标穿透）状态并应用扩展样式与重绘（解锁时清 hover 高亮）。
  - `void bilisten_lyrics_set_visible(int32_t visible)`：`SW_SHOWNOACTIVATE` 或 `SW_HIDE` 切换可见性（不销毁窗口）。
  - `int32_t bilisten_lyrics_poll_event(int64_t* outValue)`：非阻塞从 mutex 保护的事件队列弹出一个 `(code, value)`，空队列返回 `0` 且 `*outValue=0`。事件码：
    - `1`（`kEvtCloseRequested`）：用户点了原生窗「关闭」按钮（`outValue=0`）→ Dart `setEnabled(false)` 并同步持久化 `lyrics_enabled=false`、刷新歌词面板/设置页开关 UI；
    - `2`（`kEvtLockRequested`）：用户点了原生窗「锁定」按钮（`outValue=1`）→ Dart `setLocked(true)` 并同步持久化与 UI；
    - `3`（`kEvtPlacementChanged`）：用户拖动窗口结束或滚轮缩放完成（`outValue` 为缩放百分比或 0）→ Dart 统一调用 `getBounds()` 读取真实窗口矩形与字号并持久化。
  - `uint32_t bilisten_lyrics_get_bounds(int64_t* outX, int64_t* outY, int32_t* outScale)`：读取当前屏幕左上角 `(x, y)` 与字号百分比，返回 `1` 成功、`0` 窗口未创建。
  - `void bilisten_lyrics_destroy()`：先将全局 `g_state.hwnd` 与 `g_state.proxyOwner` 置空（防 `WM_DESTROY` 重入），再依次 `DestroyWindow` 歌词窗与 `proxyOwner` 并清空事件队列（GDI+ token 进程级只启动一次不在此 Shutdown，避免局部 GDI+ 对象析构顺序问题）；幂等，App 退出时歌词窗与代理窗口全部销毁，**零孤儿窗口/进程**。
- **持久化与解锁路径**（`shared_preferences`，JSON 键带 `flutter.` 前缀）：
  - `biting.desktop.lyrics_enabled`（bool，默认 `false`）、`biting.desktop.lyrics_locked`（bool，默认 `false`）、`biting.desktop.lyrics_window_x` / `biting.desktop.lyrics_window_y`（int 屏幕像素）、`biting.desktop.lyrics_font_scale`（int，默认 100，80~160）。
  - 锁定穿透态下**三条独立解锁路径**：① 设置页「锁定桌面歌词（鼠标穿透）」开关（`settings_desktop_lyrics_lock_switch`）；② 系统托盘右键「解锁桌面歌词（鼠标穿透中）」（未开启时点击会先开启再切换锁定，保证必有可见反馈）；③ 全屏播放页歌词面板右上角解锁图标（`lyric_desktop_lock_button`）。

## 11. 二期 9D：账号密码与短信验证码登录契约（2026-12-30 线上只读实测核实）

> 红线：扫码登录仍是默认主入口；极验只走官方 GT3 `gt.js` 滑块（`https: true`），不逆向滑块算法；密码、短信验证码、账号手机号绝不落盘、绝不写日志或 prefs；`web/key` 与 `captcha` 参数（`token/challenge`）每次点击前现取现用、禁止跨次缓存；成功 Cookie 由 `CookieJar` 自动收集并加密持久化，绝不请求响应中的 `data.url`。

### 11.1 公共请求头与域名约定（`passport.bilibili.com` 严禁带 `Origin`）

- 所有接口经 `BiliClient` 发出，`BiliHeaderInterceptor` 对非 `api.bilibili.com` 主机强制移除 `Origin`；`BiliCookieInterceptor` 自动携带/收集 `Set-Cookie`（响应返回前已 `await` 落进 `CookieJar`）。
- 9D 登录相关接口（`captcha`、`web/key`、`web/login`、`web/sms/send`、`web/login/sms`）请求头显式使用桌面 UA `BiliConstants.mediaUa` + `Referer: https://passport.bilibili.com/login`（已线上只读 GET 实测 200 `code=0`）。
- `country/list`（`passport.bilibili.com/web/generic/country/list`）同样不带 `Origin`，`Referer` 为 `https://passport.bilibili.com/login`。
- POST 表单编码由 `BiliClient.postFormEnvelope` 手工编码为 `application/x-www-form-urlencoded`（标准库 `Uri.encodeQueryComponent`：空格 `+`、保留字符 `%XX`），body 为原始 `String` 不经 JSON transformer。

### 11.2 申请极验参数与密码加密公钥（无副作用 GET，已线上实测）

| 接口 | URL | 响应关键字段（`code=0` 时 `data`） | 实测备注 |
|---|---|---|---|
| 申请极验 | `GET https://passport.bilibili.com/x/passport-login/captcha?source=main_web` | `token`（32 字符）、`type`（实测 `'geetest'`）、`geetest.gt`（实测 `ac597a4506fee079629df5d8b66dd4fe`）、`geetest.challenge`（32 字符） | `type != 'geetest'` 或字段缺失视为非滑块风控，UI 提示回退扫码，绝不猜其它验证类型参数 |
| 密码公钥 | `GET https://passport.bilibili.com/x/passport-login/web/key` | `hash`（16 字符盐，**有效期仅约 20 秒**）、`key`（`-----BEGIN PUBLIC KEY-----` X.509 PEM RSA-1024，272 字符） | `hash` 必须拼在明文密码**前面**；公钥与 hash 每次提交密码登录前现取，绝不缓存复用 |
| 国际冠字码 | `GET https://passport.bilibili.com/web/generic/country/list` | `common[]` 与 `others[]`，每项 `{id: num, cname: str, country_id: str}` | **`sms/send` 与 `login/sms` 的 `cid` 参数传 `id`（中国大陆为 `'1'`），不是 `country_id`（`'86'`）**；`+86` 仅展示用 `country_id` |

### 11.3 密码登录 `POST https://passport.bilibili.com/x/passport-login/web/login`

- `Content-Type: application/x-www-form-urlencoded` 表单字段：
  - `username`：手机号或邮箱（外层去首尾空格）
  - `password`：`base64(RSA_PKCS1_v1_5_encrypt(utf8(hash + password)))`（密码原样不 trim；使用 `encrypt` 5.0.3 的 `RSA(encoding: RSAEncoding.PKCS1)`，源码内部即 PointyCastle `PKCS1Encoding(RSAEngine())` 非 OAEP；RSA-1024 PKCS1 单块最大明文 117 字节，加密前按 UTF-8 字节数预检超限抛友好错误；公钥用 `RSAKeyParser().parse(pem)` 解析 `-----BEGIN PUBLIC KEY-----`）
  - `keep: '0'`、`source: 'main_web'`
  - `token`、`challenge`（取 `captcha` 接口 `data.token` 与 `data.geetest.challenge`）、`validate`（极验 `getValidate().geetest_validate`）、`seccode`（极验 `getValidate().geetest_seccode`，形如 `validate|jordan`）
- 成功：`code=0` 且 `data.status` 为 `0`（或不存在），响应 `Set-Cookie` 下发 `SESSDATA` / `DedeUserID` / `DedeUserID__ckMd5` / `bili_jct` / `sid`（拦截器已收集）。判定：`data.status != 0` 优先判风险分支；否则需 `cookieJar.hasSessdata == true` 才算成功。
- **风险二次验证分支（`code=0` 但 `data.status != 0`，实测文档 `status=2`）**：`data.message` 如「本次登录环境存在风险, 需使用手机号进行验证或绑定」，`data.url` 含 `tmp_token`（如 `https://passport.bilibili.com/h5-app/passport/risk/verify?tmp_token=...`）。**绝不算登录成功，绝不自动请求 `data.url`，不打印 `tmp_token` 链接日志**；UI 展示提示并推荐扫码/短信登录，仅在用户主动点击按钮时打开链接，且打开前严格校验 `scheme == 'https'` 且 `host == 'bilibili.com' || host.endsWith('.bilibili.com')`，非官方域 `verifyUrl` 置 `null` 不展示。

### 11.4 短信验证码登录（web 端两步）

1. 发送验证码 `POST https://passport.bilibili.com/x/passport-login/web/sms/send`（form）：
   - 参数：`cid`（`country.id`，大陆 `'1'`）、`tel`、`source: 'main_web'`、`token`、`challenge`、`validate`、`seccode`（每次发送前现取 captcha 并做极验滑块）。
   - 成功 `code=0` 返回 `data.captcha_key`（**仅内存保存**，供下一步登录使用）；同号 CD 60s，验证码 5min 有效。
2. 短信登录 `POST https://passport.bilibili.com/x/passport-login/web/login/sms`（form）：
   - 必要参数：`cid`、`tel`、`code`、`source: 'main_web'`、`captcha_key`（**已绑定发短信时的极验结果，此步不再重复滑块**；不传非必要 `keep` 避免类型歧义）。
   - 成功 `code=0` 返回 `data.is_new`、`data.status`、`data.url` 并下发 `Set-Cookie`（`SESSDATA` 等），成功/风险判定同 11.3；绝不请求 `data.url`。

### 11.5 9D 专属错误码映射（优先展示明确中文引导，绝不把提交的账号/密码/手机号/验证码拼进异常消息）

| code | 含义 / 场景 | App 统一友好文案 |
|---|---|---|
| `-105` | 极验验证码错误或失效 | 滑块验证已失效，请重新完成验证 |
| `-400` | 请求参数错误（如手机号格式非法） | 优先用服务端 `msg`（非空）否则「请求参数有误，请检查后重试」 |
| `-629` | 账号或密码错误 | 账号或密码错误，请核对后重试 |
| `-653` | 用户名或密码为空 | 请输入账号和密码 |
| `-662` | 登录超时（hash 20s 过期） | 登录凭证已超时，请重新点击登录并完成验证 |
| `-2001` | 缺少必要参数 | 登录参数不完整，请重新完成滑块验证 |
| `-2100` | 需验证手机号或邮箱 | 当前账号需额外验证，建议使用短信验证码或扫码登录 |
| `2400` | token 失效 | 滑块凭证已失效，请重新验证后再试 |
| `2406` | 极验服务出错 | 滑块验证服务繁忙，请稍后重试或使用扫码登录 |
| `86000` | RSA 解密失败 | 密码加密校验失败，请重新提交 |
| `1002` | 手机号格式错误 | 手机号格式不正确，请检查后重试 |
| `1003` | 60s CD 内重复发送 | 验证码已发送，请稍后再重新获取 |
| `1006` | 短信验证码错误 | 短信验证码不正确，请核对后重试 |
| `1007` | 短信验证码过期 | 短信验证码已过期，请重新获取 |
| `1025` | 手机号有封禁记录 | 该手机号状态异常，请改用扫码登录 |
| `86203` | 短信次数达上限 | 今日短信发送次数已达上限，请改用扫码登录 |
| 其它 | 未列明 code | 优先使用服务端非空 `message`/`msg`，否则 `操作失败（错误码 $code）` |

### 11.6 极验 GT3 官方脚本契约与端形态（已核实源码与线上响应）

- 脚本地址：`https://static.geetest.com/static/js/gt.0.4.9.js`（2026-12-30 `curl.exe` 实测 HTTP 200、9.6 KB、含 `initGeetest`；`static.geetest.com/gt.js` 裸路径实测 **404 不可用**）。
- 初始化参数：`initGeetest({gt, challenge, offline: false, new_captcha: true, https: true, product: 'bind', width: '300px', lang: 'zh-cn'}, cb)`。其中 **`https: true` 为 gt.0.4.9.js 源码原生支持的参数**（源码 `if (userConfig.https) { config.protocol = 'https://'; }`），确保 `http://127.0.0.1` 回环页下极验 API 与静态资源也强制走 HTTPS、零降级。
- **关键强制约束：`product: 'bind'` + `captchaObj.appendTo('#gt_mount')`（2026-12-30 CDP 抓包与实机验证根因）**：B 站该 `gt`（`ac597a4506fee079629df5d8b66dd4fe`）在极验 `gettype.php` **固定下发无感优先组件 `fullpage.9.2.0-guwyxh.js`**（即便传 `new_captcha: false` 服务端仍下发 `fullpage`）。若使用 `product: 'popup'` 或不调用 `appendTo` 挂载容器，`verify()` 会完全空转（极验内部 DOM 数 `geetestElCount = 0`、不弹浮层也不发二次请求）。必须在 `initGeetest` 回调首行先执行 `captchaObj.appendTo('#gt_mount')`（DOM 内置 `<div id="gt_mount">`），之后无感优先流程才能正常工作：**信誉通过时直接无感 `onSuccess` 不弹窗；风控需要二次验证时自动弹出极验官方浮层（滑块拼图或汉字点选，由极验服务端动态决定，如 `click.3.1.2.js` 点选，绝不逆向或干预）**。
- 实例回调：`onReady`（启用底部「开始安全验证」按钮，并在 `setTimeout 300ms` 自动调用一次 `captchaObj.verify()` 实现无感优先/自动弹出验证浮层；按钮点击处理器亦调 `verify()` 供用户手动重试，验证浮层为极验 DOM 浮层不受 `window.open` 拦截影响）、`onSuccess`（读取 `captchaObj.getValidate()` 的 `geetest_validate` 与 `geetest_seccode`）、`onError`（显示错误并恢复重试按钮）、`onClose`（用户点掉浮层 `×` 时仅恢复状态文案与「重新安全验证」按钮可点，**不立即回传 cancel**，防止极验内部切换验证类型时误杀会话；用户明确放弃走卡片底部「暂不验证」链接回传 `{type: 'cancel'}` 并渲染完成提示）。`challenge` 提交给 B 站时用 `captcha` 接口下发的 `data.geetest.challenge`。
- Referer 限制实测：`https://api.geetest.com/get.php?gt=...&challenge=...` 分别以 `Referer: http://127.0.0.1:<port>/`、`http://localhost:<port>/`、`https://passport.bilibili.com/login`（各自 fresh challenge、同网络路径）请求均返回 JSONP `({ "status": "success", "data": ... })`（~150ms）→ **极验服务端不限制 `127.0.0.1` / `localhost` 本地页 Referer**。
- **Android 形态（`webview_flutter` 4.14.1）**：独立 `AndroidGeetestDialog`（StatefulWidget）在 `initState` 内才 `WebViewController()` → `setJavaScriptMode(JavaScriptMode.unrestricted)` → `addJavaScriptChannel('BiListenGeetest', onMessageReceived: ...)`（Android 原生 Java 类仅暴露 `postMessage(String)`，JS 调 `window.BiListenGeetest.postMessage(jsonString)`）→ `setNavigationDelegate` → `loadHtmlString(html, baseUrl: 'https://passport.bilibili.com/login')`。只在 `Platform.isAndroid && Platform.environment['FLUTTER_TEST'] != 'true'` 且用户主动触发滑块时 `showDialog` 挂载，`WebViewWidget(controller: controller)` 展示，支持对话框内「关闭滑块」退出；滑块结果通过 `Navigator.pop` 返回发起页。
- **Windows 形态（2026-12-30 起优先软件内嵌，零 `url_launcher` 依赖、内存临时页不落文件）**：
  - **默认软件内嵌弹窗（`webview_win_floating` 3.0.4，`WinWebViewController`）**：`launchGeetest` 在 `Platform.isWindows && FLUTTER_TEST != 'true'` 分支弹出 `WindowsGeetestDialog`。页面仍由 `WindowsGeetestService` 绑定 `127.0.0.1` 随机端口回环提供（保证 Referer 为已实测通过的 `http://127.0.0.1:<port>/`，且 `/cb` 回传与 `sid` 防伪逻辑与单测完全复用），但通过 `start(..., openUrlOverride: ...)` 将 URL 交给**内嵌 `WinWebViewController.loadRequest` 加载而不调用浏览器**。内嵌就绪前显示 Flutter Loading，就绪后挂载 `WinWebViewWidget`（禁用状态栏/缩放/默认右键菜单，关闭左下 URL 预览）；因原生 WebView2 控件渲染在 Flutter 上层，「关闭滑块」（顶部）与「暂不验证」（底部）按钮均放在 WebView 矩形之外随时可点，极验官方滑块/点选浮层在 WebView 内部弹出。协调逻辑抽为纯 Dart `WindowsInlineGeetestSession`：**内嵌初始化 12s 超时/异常或内嵌页加载失败时自动回退下述系统浏览器方案**；用户主动关闭/「暂不验证」/超时/成功均原样返回，绝不二次弹浏览器。
  - **回退方案（系统浏览器回环）**：内嵌不可用时回退到原方案——`HttpServer.bind(InternetAddress.loopbackIPv4, 0)` 监听随机端口，`GET /` 返回内存 HTML（含官方 `gt.0.4.9.js` 与一次性防伪 `sid`），通过 `Process.run('rundll32', ['url.dll,FileProtocolHandler', ...])` 调系统默认浏览器打开，绝不 `taskkill` 浏览器进程。
  - **共用回传与清理纪律**：JS 结果统一回传 `GET /cb?sid=...&payload=<urlencoded JSON>`（`sid` 不符返回 404），`/cb` 响应处理包 `try/finally` 保证 `_finish` 必执行并关闭端口；总超时 90s 自动取消并关服务；关弹窗/切模式/退出 App 立即 `cancel()` 关 `HttpServer` 与 `Timer`；弹窗销毁时先 `setVisibility(false)` 再 `controller.dispose()`，若底层初始化异常导致 `dispose` 内部 `await _initFuture` 跳过释放，则按平台 `webviewMap` 反查 `webviewId` 强制调 `platform.dispose(id)` 兜底，杜绝孤儿原生窗口；不强行 kill 系统共享的 `msedgewebview2.exe`（微软 WebView2 运行时进程由系统按引用计数回收）。登录提交用代数令牌防慢响应覆盖新状态；滑块结束后本次 `token/challenge` 与公钥不复用，再次点击重新获取。
- **安全说明**：真实账号密码提交、真实滑块拖动与真实发短信只能由用户本人亲手验收；自动化测试与线上冒烟只测 `captcha`、`web/key`、`country/list` 等无副作用 GET 与纯离线 Fake 响应，绝不使用假手机号触发真实 `sms/send` 或用假密码触发真实 `web/login`。
