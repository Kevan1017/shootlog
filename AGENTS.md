# shootlog 项目说明

个人使用的 Android 记录 App「拾光」：按天写日报、按项目记工时、待办提醒、月历与日志导出；回款、趋势图表、备份为后续阶段。（2026-11-02 更新）
单人使用，不做多人协作、不做实时多设备同步。

## 文档索引
| 文件 | 作用 |
|---|---|
| `AGENTS.md`（本文件） | 技术规则与架构边界，AI 每次会话必读，保持简短 |
| `开发方案.md` | 产品目标、范围与非目标、功能分期、验收标准与当前进度（2026-11-01 更新） |
| `功能清单.md` | 已实现功能的唯一清单，只写功能内容；末尾另列未实施的「后续阶段」；功能增删改后必须同步更新（2026-11-01 新增，2026-12-13 补充后续阶段说明） |
| `本地开发命令.md` | 本地后端启动、flutter run、adb reverse 等常用命令（2026-12-13 新增） |

---

## 1. 技术栈（已锁定，不要更换）

| 项 | 版本/选择 |
|---|---|
| Flutter | 3.47.9 stable |
| Dart | 3.13.7 |
| 本地数据库 | Drift（SQLite），业务数据唯一主库 |
| 状态管理 | Riverpod |
| 认证与备份 | 自建 Go 服务（`server/`，仅账号认证 + 备份文件上传） |
| Token 存储 | flutter_secure_storage（禁止用 SharedPreferences） |
| 图表 | fl_chart |
| 农历与节日 | lunar（6tail，纯 Dart） |
| AI 日报生成 | OpenAI 兼容接口（默认 DeepSeek），Key 存 flutter_secure_storage |
| 本地通知 | flutter_local_notifications + timezone + flutter_timezone |
| Word 导出 | 自建 .docx（archive 打包 WordprocessingML）+ share_plus 系统分享 |
| PDF 导出（后续） | pdf / printing |

---

## 2. 架构边界（最高优先级，违反即返工）

1. 所有业务数据（项目、日报、工时、金额、回款）**只存 Drift**。
2. 服务端（`server/`）**只做账号认证和备份文件上传**。禁止在服务端存业务数据。
3. 禁止把业务数据写入服务端。
4. 必须支持**免登录进入**：没有 token 也能进入首页并使用全部本地功能；只有备份等服务器操作要求登录。
5. token 只能存 flutter_secure_storage。
6. 认证失败或 token 过期，**不得阻断本地读写**，只禁止备份。

---

## 3. 工程标识

| 项 | 值 |
|---|---|
| 工程名 | `shootlog` |
| 显示名（桌面 / 任务栏 / 登录页） | `拾光` |
| 包名 / applicationId / namespace | `top.lrevan.shootlog` |
| 域名来源 | `lrevan.top` 反写 |

**包名已定，不得修改。** 改包名等于换一个 App，本地数据、附件、登录状态全部读不回来。显示名可改，但要同步 `android:label`、`MaterialApp.title`、登录页标题三处；库文件 `shootlog.sqlite` 与 secure storage 键名保持原样。

---

## 4. 本机开发环境（2026-10-31 实测）

| 项 | 路径/值 |
|---|---|
| Flutter SDK | `D:\dev\flutter` |
| Android SDK | `D:\dev\sdk` |
| Platform | `android-36`（另有 `android-37.0`，不使用） |
| Build-Tools | 36.0.0 |
| cmdline-tools | `D:\dev\sdk\cmdline-tools\latest` |
| Android Studio | `D:\dev\android-sdk`（自带 JBR 25.0.4） |
| pub 缓存 | `D:\dev\pub-cache`（Windows 用户级 `PUB_CACHE`） |
| Gradle 缓存 | `D:\dev\gradle-home` |
| Go | `D:\dev\go`（1.27.5，未加入系统 PATH，命令前需 `$env:PATH = "D:\dev\go\bin;$env:PATH"`；`GOPROXY=https://goproxy.cn,direct`） |
| 工程目录 | `D:\dev\shootlog` |

Gradle 侧版本：AGP `9.1.0`、Gradle `9.3.1`、Kotlin `2.4.0`。
Android 侧配置：compileSdk `36`、targetSdk `36`、minSdk `24`。

### 网络（重要）

- `pub.dev`、`maven.google.com`、`github.com` **直连超时**。
- `dl.google.com`（SDK 下载源）**只能直连，走代理会失败**。
- 镜像与环境变量是 **Windows 用户级**配置：`PUB_CACHE=D:\dev\pub-cache`、`PUB_HOSTED_URL=https://pub.flutter-io.cn`、`FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`。
- **AI 的 Git Bash 会话不继承这些用户级变量**。执行 `flutter` / `dart` 命令时必须显式带上，否则 pub 会落到默认缓存 `C:\Users\KEVAN-LTP\AppData\Local\Pub\Cache`，形成两份缓存：

```bash
export PUB_HOSTED_URL=https://pub.flutter-io.cn
export FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
export PUB_CACHE=/d/dev/pub-cache
```

- 本机有系统代理 `127.0.0.1:7890`，不要用它下载 SDK。

---

## 5. 常用命令

```bash
flutter pub get                                    # 拉依赖（已走国内镜像）
dart run build_runner build                        # 改表结构后必须执行（2.17 起 --delete-conflicting-outputs 已移除并自动忽略）
flutter analyze                                    # 改完代码必须零错误
flutter test                                       # 改完代码必须通过
```

服务端（`server/`，Go）：

```powershell
$env:PATH = "D:\dev\go\bin;$env:PATH"
$env:GOPROXY = "https://goproxy.cn,direct"
Set-Location "D:\dev\shootlog\server"
go test ./...                                      # 服务端测试
GOOS=linux GOARCH=amd64 go build -trimpath -ldflags "-s -w" -o dist\shootlogd-linux-amd64 .
```

`.g.dart` 文件**只能由 build_runner 生成，禁止手动编辑**。

---

## 6. 数据模型（2026-12-13 更新，schemaVersion = 13）

### 已落地结构

- `spaces`：id / name(唯一) / color(`#RRGGBB`) / kind(`work`|`personal`) / sort_order
- `projects`：id / name / space_id(外键，restrict) / client_name / start_date(可空) / end_date(可空) / location(可空) / contract_amount(可空) / status(`active`|`completed`|`archived`) / created_at（2026-11-02 起新增项目开始日期、结束日期和地点）
- `work_logs`：id / project_id(外键级联删除) / date / minutes / note / attachment_path / created_at（2026-11-01 起删除 log_type，工时不再分类）
- `income_records`：id / project_id(外键级联删除) / date / amount(分) / received / received_date(可空) / event(可空) / note(可空) / created_at（2026-11-01 新增，私活等收入按场记录金额与结款）
- `daily_reports`：id / date(唯一) / title(必填) / content(可空) / created_at
- `todos`：id / title / due_date(必填，精确到分钟) / project_id(可空，外键，项目删除时置空) / done / done_at(可空) / created_at
- 2026-12-13 删除 `overtime_rules`、`payments`、`backup_records` 三张表：从未有功能读写、始终为空，对应 Repository 与测试一并移除。

### 已拍板口径

1. 金额一律**整数存分**，显示时除 100；合同金额对所有项目可选填，不再和项目类型绑定。
2. 工时一律**整数存分钟**（`work_logs.minutes`），显示时换算小时。
3. 日报按天独立记录：一天一条、**标题必填、内容可选、不记工时、不挂项目**；工时仍挂在项目下，同一天可多条。（2026-11-01 更新）
4. `date` 由 Repository 归一化到当天 00:00。
5. 回款并入 `income_records`（`received` + `received_date`）；2026-12-13 删除从未使用的 `payments` 表，不再有 `overdue` 派生字段。
6. 审计时间按表需要设置：`projects`、`work_logs`、`daily_reports`、`todos` 均有 `created_at`；`todos` 另有 `done_at`。（2026-11-01 更新）
7. 附件不进云端备份（阶段 6 恢复时提示）。
8. 一周起始日为周一；加班暂不折算金额。
9. 空间由用户自建，带归属「工作 / 个人」；首建库预置空间「公司项目(工作) / 个人项目(个人)」；空间下有项目时禁止删除。类型不单独建表。
10. 记录优先：日报、工时、待办都是一条条记录，不依赖先建项目。**项目一律由用户手动选择**（按空间分组的列表里点，或在选择器里新建）；系统不做自动归类、不按输入自动建档、不预选空间。日报不挂项目；工时必须选一个项目。（2026-11-01 更新）
11. 迁移：开发期禁止增量迁移，任何版本不一致都整库重建（见第 7 节第 1 条）。
12. 工时不分类型，界面统一叫「工时」；私活收入走 `income_records`，按场记录金额与结款状态，不再使用「外部工时」。（2026-11-01 起取消「额外工时 / 外部工时」分类）
13. 待办必须设置到具体日期时间（精确到分钟），到点发系统通知：完成或删除时取消提醒，启动时重排未来未完成的待办；通知权限被拒只影响提醒，不影响保存与本地读写。
14. 项目可记录开始日期、结束日期和地点，均选填；日期只存到天，结束日期不得早于开始日期；地点为自由文本。（2026-11-02 新增）

枚举（`ProjectStatus`|`SpaceKind`）在库里存 snake_case 字符串（可读的备份 JSON），Dart 侧用 `lib/core/database/converters.dart` 转换。（2026-11-01 起删除 `WorkLogType`；2026-12-13 起删除 `PaymentStatus`）

---

## 7. 协作规则
1. **数据库变更策略（开发期强制）**：禁止写增量迁移（`addColumn`、改名、回填等）。任何表结构变化只升 `schemaVersion`，启动发现版本不一致时**清空旧库并按当前代码定义重建**，数据可丢。库文件始终是同一个 `shootlog.sqlite`，不换文件名。
2. **一实体一张表**：日报、项目、空间、工时、待办、收入各自独立；多对多关系单独建关联表，不塞 JSON、不合并表。（2026-12-13 更新）
3. **先计划后编码**。超过一个文件的改动，必须先输出计划：改哪些文件、新增哪些文件、如何验证。
4. **切片交付**。每次只做一个可验收的功能切片，不要一次性生成整个 App。
5. **功能完成定义**：`flutter analyze` 零错误 + `flutter test` 通过。
6. **`flutter run` 与真机验证由用户手动执行**，AI 不自动运行。
7. AI 可以自动执行 `flutter analyze` 和 `flutter test`。
8. 遇到依赖冲突或版本问题，**停下来询问用户**，不自行升级或降级。
9. 涉及数据写入路径的修改，先出计划，用户确认后再执行。
10. UI 任务生成后需在模拟器/真机验证，根据实际渲染结果迭代。
11. **文档维护（2026-11-01 更新）**：功能增删改后必须同步更新 `功能清单.md`；修改任何文档时，必须在每处改动旁标注 `YYYY-MM-DD` 时间标签，不能只更新变更记录。

---

## 8. 已知风险

1. **首次 Gradle 构建可能失败**：工程使用 `google()` 仓库，而 `maven.google.com` 直连超时。若报 `Could not resolve com.android.tools.build:gradle:9.1.0`，写全局 `D:\dev\gradle-home\init.gradle` 指向阿里云镜像，**不要修改项目内的 gradle 文件**。
2. **NDK 已安装**：`D:\dev\sdk\ndk\28.2.13676358`（2026-10-31 手动安装，约 2.2 GB），CMake `3.22.1` 由首次构建自动装入。
3. **平台版本**：SDK 里同时存在 `android-36` 与 `android-37.0`，Flutter 3.47.9 只用 36，不要改成 37。
4. **Gradle 发行包**：`services.gradle.org` 会跳转 GitHub，直连超时。已把官方 `gradle-9.3.1-all.zip` 从腾讯镜像预置到 `D:\dev\gradle-home\wrapper\dists\gradle-9.3.1-all\` 下，缓存被清后需重新预置。
5. **sqlite3 原生库**：native assets 钩子默认从 GitHub Releases 下载并校验 SHA-256。本机已预置在工程 `.dart_tool/hooks_runner/shared/sqlite3/build/download-<sha256前8位>/libsqlite3.so`；`flutter clean` 会清掉，届时需开代理（`127.0.0.1:7890`，钩子读取 `HTTP(S)_PROXY`）重跑，或按同样哈希重新预置。
6. **schema 迁移**：开发期一律不做增量迁移；版本不一致时启动清空整库并按当前定义重建，数据可丢（见第 7 节）。
7. **构建与发布全在 GitHub（2026-12-13 更新）**：源码、CI、发行版统一在 GitHub 仓库 `shootlog`。`.github/workflows/release-apk.yml` 在 `release:` 开头的提交或手动触发时构建签名 APK 并创建 GitHub Release；签名密钥只存 GitHub Actions secrets，发版用内置 `GITHUB_TOKEN`（`permissions: contents: write`）。本地备用 `tools/release.ps1`。Gitee Go 已弃用并删除 `.workflow/`：社区版参数不会下发到构建步骤，yml `variables:` 明文且限 256 字符，无法安全传 keystore。构建在 GitHub 机器上执行，不受本机直连 GitHub 超时影响。
