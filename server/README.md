# shootlog 服务端

只做两件事：账号认证、备份文件上传。业务数据只在手机本地。

## 本地跑通

```powershell
# 1. 创建账号（交互输入两次密码）
Set-Location "D:\dev\shootlog\server"
$env:PATH = "D:\dev\go\bin;$env:PATH"
$env:GOPROXY = "https://goproxy.cn,direct"
go run . user upsert k@example.com

# 2. 启动服务
go run .
```

### 手机连本机后端（2026-12-13）

debug 包默认请求 `http://127.0.0.1:8080`，需要用 adb 反向映射到电脑：

```powershell
D:\dev\sdk\platform-tools\adb.exe reverse tcp:8080 tcp:8080
D:\dev\sdk\platform-tools\adb.exe reverse --list   # 确认映射存在
```

每次重插 USB 或重连无线调试后都要重新执行。debug 的 AndroidManifest 已放行明文 HTTP；release 包仍连线上地址。

```powershell
# 3. 验证
curl.exe -i http://127.0.0.1:8080/healthz

curl.exe -s -X POST http://127.0.0.1:8080/api/login `
  -H "Content-Type: application/json" `
  -d '{\"identity\":\"k@example.com\",\"password\":\"你的密码\"}'
```

## 构建 Linux 版本

```powershell
Set-Location "D:\dev\shootlog\server"
$env:PATH = "D:\dev\go\bin;$env:PATH"
$env:GOPROXY = "https://goproxy.cn,direct"
$env:GOOS = "linux"
$env:GOARCH = "amd64"
go build -trimpath -ldflags "-s -w" -o dist\shootlogd-linux-amd64 .
```

产物：`dist\shootlogd-linux-amd64`，上传到服务器站点目录并改名 `shootlogd`。

## 部署（AcePanel）

1. 网站 → 新建站点 `pb.lrevan.top`（静态站点），记下站点根目录；
2. 上传 `shootlogd` 到站点根目录，`chmod +x shootlogd`；
3. 把 `deploy/shootlogd.service` 里的 `WorkingDirectory` / `ExecStart` / `SHOOTLOG_DATA` 改成实际路径，保存为 `/etc/systemd/system/shootlogd.service`；
4. `systemctl daemon-reload && systemctl enable --now shootlogd`；
5. 站点 → 反向代理 → 目标 `http://127.0.0.1:8080`；
6. 站点 → SSL → Let's Encrypt，开启强制 HTTPS；
7. 建账号：`cd 站点根目录 && ./shootlogd user upsert 邮箱`。

## 环境变量

| 变量                       | 默认             | 说明                     |
| -------------------------- | ---------------- | ------------------------ |
| `SHOOTLOG_ADDR`            | `127.0.0.1:8080` | 监听地址，不要绑 0.0.0.0 |
| `SHOOTLOG_DATA`            | `./data`         | 数据库与备份目录         |
| `SHOOTLOG_TOKEN_TTL_HOURS` | `720`            | token 有效期（小时）     |
| `SHOOTLOG_MAX_UPLOAD_MB`   | `200`            | 单个备份上限             |

## 接口

| 方法   | 路径                | 说明                                                 |
| ------ | ------------------- | ---------------------------------------------------- |
| GET    | `/healthz`          | 健康检查                                             |
| POST   | `/api/login`        | `{identity,password}` → `{token,expiresAt,identity}` |
| POST   | `/api/logout`       | 作废当前 token                                       |
| GET    | `/api/me`           | 当前账号                                             |
| POST   | `/api/password`     | `{oldPassword,newPassword}`                          |
| POST   | `/api/backups`      | multipart，字段名 `file`，只收 `.zip`                |
| GET    | `/api/backups`      | 备份列表                                             |
| GET    | `/api/backups/{id}` | 下载                                                 |
| DELETE | `/api/backups/{id}` | 删除                                                 |

除 `login` 和 `healthz` 外，都要带 `Authorization: Bearer <token>`。

## 安全口径

- 密码 bcrypt 存储，重置密码后旧 token 全部作废；
- 登录失败 5 次锁定 10 分钟；
- 上传只收 zip、保留客户端文件名（`[A-Za-z0-9._-]` 的扁平名，冲突回退时间戳随机名）、`auto-` 前缀记为自动备份（列表返回 `auto`）、200 MB 上限、路径穿越校验；（2026-12-13 更新）
- 服务只监听 `127.0.0.1`，对外只走反向代理 HTTPS；
- 日志不打印密码和 token。

## 备份服务器自身

每天定时打包 `SHOOTLOG_DATA` 目录（`app.db` + `backups/`），保留 7 天。
