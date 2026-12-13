package main

import (
	"bufio"
	"context"
	"database/sql"
	"errors"
	"fmt"
	"log"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"golang.org/x/term"
)

type app struct {
	cfg     config
	db      *sql.DB
	limiter *loginLimiter
}

func newApp(cfg config, db *sql.DB) *app {
	return &app{
		cfg:     cfg,
		db:      db,
		limiter: newLoginLimiter(5, 10*time.Minute),
	}
}

func (a *app) routes() http.Handler {
	mux := http.NewServeMux()

	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	})
	mux.HandleFunc("POST /api/login", a.handleLogin)
	mux.HandleFunc("POST /api/logout", a.requireAuth(a.handleLogout))
	mux.HandleFunc("GET /api/me", a.requireAuth(a.handleMe))
	mux.HandleFunc("POST /api/password", a.requireAuth(a.handlePassword))
	mux.HandleFunc("POST /api/backups", a.requireAuth(a.handleUpload))
	mux.HandleFunc("GET /api/backups", a.requireAuth(a.handleList))
	mux.HandleFunc("GET /api/backups/{id}", a.requireAuth(a.handleDownload))
	mux.HandleFunc("DELETE /api/backups/{id}", a.requireAuth(a.handleDelete))

	return logRequests(recoverPanic(mux))
}

func logRequests(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		recorder := &statusRecorder{ResponseWriter: w, status: http.StatusOK}
		next.ServeHTTP(recorder, r)
		log.Printf("%s %s %d %s", r.Method, r.URL.Path, recorder.status, time.Since(start).Round(time.Millisecond))
	})
}

type statusRecorder struct {
	http.ResponseWriter
	status int
}

func (r *statusRecorder) WriteHeader(code int) {
	r.status = code
	r.ResponseWriter.WriteHeader(code)
}

func recoverPanic(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		defer func() {
			if v := recover(); v != nil {
				log.Printf("panic: %v", v)
				writeErr(w, http.StatusInternalServerError, "internal", "服务器内部错误")
			}
		}()
		next.ServeHTTP(w, r)
	})
}

func main() {
	log.SetFlags(log.LstdFlags | log.Lmsgprefix)
	log.SetPrefix("[shootlog] ")

	if len(os.Args) >= 2 && os.Args[1] == "user" {
		os.Exit(runUserCommand(os.Args[2:]))
	}

	cfg := loadConfig()
	db, err := openDB(cfg.dataDir)
	if err != nil {
		log.Fatalf("启动失败: %v", err)
	}
	defer db.Close()

	server := &http.Server{
		Addr:              cfg.addr,
		Handler:           newApp(cfg, db).routes(),
		ReadHeaderTimeout: 10 * time.Second,
		WriteTimeout:      5 * time.Minute,
		IdleTimeout:       2 * time.Minute,
		MaxHeaderBytes:    1 << 20,
	}

	go func() {
		signals := make(chan os.Signal, 1)
		signal.Notify(signals, os.Interrupt, syscall.SIGTERM)
		<-signals
		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		_ = server.Shutdown(ctx)
	}()

	log.Printf("listening on %s", cfg.addr)
	if err := server.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
		log.Fatalf("服务退出: %v", err)
	}
}

var stdinReader = bufio.NewReader(os.Stdin)

func runUserCommand(args []string) int {
	if len(args) != 2 || args[0] != "upsert" {
		fmt.Println("用法: shootlogd user upsert <邮箱或用户名>")
		return 2
	}
	identity := strings.TrimSpace(args[1])
	if identity == "" {
		fmt.Println("账号不能为空")
		return 2
	}

	password, err := readPassword("设置密码: ")
	if err != nil {
		fmt.Printf("读取密码失败: %v\n", err)
		return 1
	}
	if len(password) < 8 {
		fmt.Println("密码至少 8 位")
		return 1
	}
	confirm, err := readPassword("再次输入: ")
	if err != nil {
		fmt.Printf("读取密码失败: %v\n", err)
		return 1
	}
	if password != confirm {
		fmt.Println("两次输入不一致")
		return 1
	}

	cfg := loadConfig()
	db, err := openDB(cfg.dataDir)
	if err != nil {
		fmt.Printf("打开数据库失败: %v\n", err)
		return 1
	}
	defer db.Close()

	if err := newApp(cfg, db).createUser(identity, password); err != nil {
		fmt.Printf("保存账号失败: %v\n", err)
		return 1
	}
	fmt.Printf("账号 %s 已保存，旧登录全部失效\n", identity)
	return 0
}

func readPassword(prompt string) (string, error) {
	fmt.Print(prompt)
	if term.IsTerminal(int(os.Stdin.Fd())) {
		raw, err := term.ReadPassword(int(os.Stdin.Fd()))
		fmt.Println()
		return string(raw), err
	}
	line, err := stdinReader.ReadString('\n')
	if err != nil && line == "" {
		return "", err
	}
	return strings.TrimRight(line, "\r\n"), nil
}
