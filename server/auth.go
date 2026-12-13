package main

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"net"
	"net/http"
	"strings"
	"sync"
	"time"

	"golang.org/x/crypto/bcrypt"
)

type authUser struct {
	ID       int64
	Identity string
}

type ctxKey int

const userKey ctxKey = iota

func (a *app) createUser(identity, password string) error {
	hash, err := bcrypt.GenerateFromPassword([]byte(password), bcrypt.DefaultCost)
	if err != nil {
		return err
	}
	_, err = a.db.Exec(
		`INSERT INTO users (identity, password_hash, created_at) VALUES (?, ?, ?)
		 ON CONFLICT (identity) DO UPDATE SET password_hash = excluded.password_hash`,
		identity, string(hash), time.Now().Unix(),
	)
	if err != nil {
		return err
	}
	// 重置密码后，旧 token 全部作废。
	_, _ = a.db.Exec(
		`UPDATE tokens SET revoked = 1
		 WHERE user_id = (SELECT id FROM users WHERE identity = ?)`, identity,
	)
	return nil
}

func (a *app) requireAuth(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		raw := bearerToken(r)
		if raw == "" {
			writeErr(w, http.StatusUnauthorized, "unauthorized", "未登录")
			return
		}

		var (
			user    authUser
			expires int64
			revoked int
		)
		err := a.db.QueryRowContext(r.Context(),
			`SELECT u.id, u.identity, t.expires_at, t.revoked
			 FROM tokens t JOIN users u ON u.id = t.user_id
			 WHERE t.token_hash = ?`,
			hashToken(raw),
		).Scan(&user.ID, &user.Identity, &expires, &revoked)
		if err != nil || revoked != 0 || expires < time.Now().Unix() {
			writeErr(w, http.StatusUnauthorized, "unauthorized", "登录状态已失效")
			return
		}

		next(w, r.WithContext(context.WithValue(r.Context(), userKey, user)))
	}
}

func userFrom(r *http.Request) authUser {
	user, _ := r.Context().Value(userKey).(authUser)
	return user
}

type loginRequest struct {
	Identity string `json:"identity"`
	Password string `json:"password"`
}

type loginResponse struct {
	Token     string `json:"token"`
	ExpiresAt int64  `json:"expiresAt"`
	Identity  string `json:"identity"`
}

func (a *app) handleLogin(w http.ResponseWriter, r *http.Request) {
	var req loginRequest
	if !decodeJSON(w, r, &req) {
		return
	}
	req.Identity = strings.TrimSpace(req.Identity)
	if req.Identity == "" || req.Password == "" {
		writeErr(w, http.StatusBadRequest, "invalid_request", "请输入账号和密码")
		return
	}

	key := clientIP(r) + "|" + strings.ToLower(req.Identity)
	if !a.limiter.allow(key) {
		writeErr(w, http.StatusTooManyRequests, "locked", "尝试次数过多，请 10 分钟后再试")
		return
	}

	var (
		userID int64
		hash   string
	)
	err := a.db.QueryRow(`SELECT id, password_hash FROM users WHERE identity = ?`, req.Identity).
		Scan(&userID, &hash)
	if err != nil || bcrypt.CompareHashAndPassword([]byte(hash), []byte(req.Password)) != nil {
		a.limiter.fail(key)
		writeErr(w, http.StatusUnauthorized, "invalid_credentials", "账号或密码不正确")
		return
	}
	a.limiter.reset(key)

	raw, hashed, err := newToken()
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal", "登录失败，请稍后重试")
		return
	}
	expires := time.Now().Add(a.cfg.tokenTTL).Unix()
	if _, err := a.db.Exec(
		`INSERT INTO tokens (user_id, token_hash, expires_at, created_at) VALUES (?, ?, ?, ?)`,
		userID, hashed, expires, time.Now().Unix(),
	); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal", "登录失败，请稍后重试")
		return
	}

	writeJSON(w, http.StatusOK, loginResponse{
		Token:     raw,
		ExpiresAt: expires,
		Identity:  req.Identity,
	})
}

func (a *app) handleLogout(w http.ResponseWriter, r *http.Request) {
	if raw := bearerToken(r); raw != "" {
		_, _ = a.db.Exec(`UPDATE tokens SET revoked = 1 WHERE token_hash = ?`, hashToken(raw))
	}
	writeJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (a *app) handleMe(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, map[string]string{"identity": userFrom(r).Identity})
}

type passwordRequest struct {
	OldPassword string `json:"oldPassword"`
	NewPassword string `json:"newPassword"`
}

func (a *app) handlePassword(w http.ResponseWriter, r *http.Request) {
	var req passwordRequest
	if !decodeJSON(w, r, &req) {
		return
	}
	if len(req.NewPassword) < 8 {
		writeErr(w, http.StatusBadRequest, "weak_password", "新密码至少 8 位")
		return
	}

	user := userFrom(r)
	var hash string
	if err := a.db.QueryRow(`SELECT password_hash FROM users WHERE id = ?`, user.ID).Scan(&hash); err != nil {
		writeErr(w, http.StatusUnauthorized, "unauthorized", "登录状态已失效")
		return
	}
	if bcrypt.CompareHashAndPassword([]byte(hash), []byte(req.OldPassword)) != nil {
		writeErr(w, http.StatusUnauthorized, "invalid_password", "旧密码不正确")
		return
	}

	newHash, err := bcrypt.GenerateFromPassword([]byte(req.NewPassword), bcrypt.DefaultCost)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal", "修改失败，请稍后重试")
		return
	}
	if _, err := a.db.Exec(`UPDATE users SET password_hash = ? WHERE id = ?`, string(newHash), user.ID); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal", "修改失败，请稍后重试")
		return
	}

	// 当前 token 保留，其它设备上的登录全部作废。
	if raw := bearerToken(r); raw != "" {
		_, _ = a.db.Exec(
			`UPDATE tokens SET revoked = 1 WHERE user_id = ? AND token_hash <> ?`,
			user.ID, hashToken(raw),
		)
	}
	writeJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func bearerToken(r *http.Request) string {
	header := r.Header.Get("Authorization")
	if strings.HasPrefix(header, "Bearer ") {
		return strings.TrimSpace(strings.TrimPrefix(header, "Bearer "))
	}
	return ""
}

func newToken() (raw, hashed string, err error) {
	buf := make([]byte, 32)
	if _, err = rand.Read(buf); err != nil {
		return "", "", err
	}
	raw = base64.RawURLEncoding.EncodeToString(buf)
	return raw, hashToken(raw), nil
}

func hashToken(raw string) string {
	sum := sha256.Sum256([]byte(raw))
	return hex.EncodeToString(sum[:])
}

func randomHex(n int) string {
	buf := make([]byte, n)
	if _, err := rand.Read(buf); err != nil {
		return hex.EncodeToString([]byte(time.Now().String()))
	}
	return hex.EncodeToString(buf)
}

func clientIP(r *http.Request) string {
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		host = r.RemoteAddr
	}
	if !isTrustedProxy(host) {
		return host
	}
	if xff := r.Header.Get("X-Forwarded-For"); xff != "" {
		parts := strings.Split(xff, ",")
		if candidate := strings.TrimSpace(parts[0]); net.ParseIP(candidate) != nil {
			return candidate
		}
	}
	return host
}

// isTrustedProxy 仅在本机或内网反向代理（如 nginx）转发时采信
// X-Forwarded-For，避免公网客户端伪造 IP 绕过登录限流。
func isTrustedProxy(ip string) bool {
	parsed := net.ParseIP(ip)
	return parsed != nil && (parsed.IsLoopback() || parsed.IsPrivate())
}

type loginState struct {
	count        int
	blockedUntil time.Time
}

type loginLimiter struct {
	mu     sync.Mutex
	max    int
	window time.Duration
	items  map[string]*loginState
}

func newLoginLimiter(max int, window time.Duration) *loginLimiter {
	return &loginLimiter{max: max, window: window, items: make(map[string]*loginState)}
}

func (l *loginLimiter) allow(key string) bool {
	l.mu.Lock()
	defer l.mu.Unlock()
	state := l.items[key]
	if state == nil {
		return true
	}
	return !state.blockedUntil.After(time.Now())
}

func (l *loginLimiter) fail(key string) {
	l.mu.Lock()
	defer l.mu.Unlock()
	state := l.items[key]
	if state == nil {
		state = &loginState{}
		l.items[key] = state
	}
	if state.blockedUntil.After(time.Now()) {
		return
	}
	state.count++
	if state.count >= l.max {
		state.blockedUntil = time.Now().Add(l.window)
		state.count = 0
	}
}

func (l *loginLimiter) reset(key string) {
	l.mu.Lock()
	delete(l.items, key)
	l.mu.Unlock()
}
