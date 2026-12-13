package main

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"io"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"
	"time"
)

func newTestApp(t *testing.T) *app {
	t.Helper()

	dir := t.TempDir()
	db, err := openDB(dir)
	if err != nil {
		t.Fatalf("openDB: %v", err)
	}
	t.Cleanup(func() { db.Close() })

	cfg := config{
		addr:      "127.0.0.1:0",
		dataDir:   dir,
		tokenTTL:  time.Hour,
		maxUpload: 1 << 20,
	}
	a := newApp(cfg, db)
	if err := a.createUser("k@example.com", "password123"); err != nil {
		t.Fatalf("createUser: %v", err)
	}
	return a
}

func doJSON(t *testing.T, handler http.Handler, method, path, token string, body any) *httptest.ResponseRecorder {
	t.Helper()

	var reader io.Reader
	if body != nil {
		payload, err := json.Marshal(body)
		if err != nil {
			t.Fatalf("marshal: %v", err)
		}
		reader = bytes.NewReader(payload)
	}
	req := httptest.NewRequest(method, path, reader)
	if body != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	return rec
}

func login(t *testing.T, handler http.Handler, identity, password string) (string, int) {
	t.Helper()

	rec := doJSON(t, handler, http.MethodPost, "/api/login", "", map[string]string{
		"identity": identity,
		"password": password,
	})
	if rec.Code != http.StatusOK {
		return "", rec.Code
	}
	var resp loginResponse
	if err := json.Unmarshal(rec.Body.Bytes(), &resp); err != nil {
		t.Fatalf("decode login: %v", err)
	}
	if resp.Token == "" {
		t.Fatal("登录没有返回 token")
	}
	return resp.Token, rec.Code
}

func TestHealthz(t *testing.T) {
	handler := newTestApp(t).routes()
	rec := doJSON(t, handler, http.MethodGet, "/healthz", "", nil)
	if rec.Code != http.StatusOK {
		t.Fatalf("healthz = %d", rec.Code)
	}
}

func TestLoginAndMe(t *testing.T) {
	handler := newTestApp(t).routes()

	token, code := login(t, handler, "k@example.com", "password123")
	if code != http.StatusOK {
		t.Fatalf("login = %d", code)
	}

	rec := doJSON(t, handler, http.MethodGet, "/api/me", token, nil)
	if rec.Code != http.StatusOK {
		t.Fatalf("me = %d", rec.Code)
	}
	var me map[string]string
	if err := json.Unmarshal(rec.Body.Bytes(), &me); err != nil {
		t.Fatalf("decode me: %v", err)
	}
	if me["identity"] != "k@example.com" {
		t.Fatalf("identity = %q", me["identity"])
	}
}

func TestLoginRejectsWrongPassword(t *testing.T) {
	handler := newTestApp(t).routes()

	_, code := login(t, handler, "k@example.com", "wrong-password")
	if code != http.StatusUnauthorized {
		t.Fatalf("wrong password = %d, want 401", code)
	}
}

func TestLoginRejectsEmptyFields(t *testing.T) {
	handler := newTestApp(t).routes()

	rec := doJSON(t, handler, http.MethodPost, "/api/login", "", map[string]string{})
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("empty login = %d, want 400", rec.Code)
	}
}

func TestLoginLocksAfterFiveFailures(t *testing.T) {
	handler := newTestApp(t).routes()

	for i := 0; i < 5; i++ {
		login(t, handler, "k@example.com", "wrong-password")
	}

	rec := doJSON(t, handler, http.MethodPost, "/api/login", "", map[string]string{
		"identity": "k@example.com",
		"password": "password123",
	})
	if rec.Code != http.StatusTooManyRequests {
		t.Fatalf("after five failures = %d, want 429", rec.Code)
	}
}

func TestLogoutRevokesToken(t *testing.T) {
	handler := newTestApp(t).routes()
	token, _ := login(t, handler, "k@example.com", "password123")

	rec := doJSON(t, handler, http.MethodPost, "/api/logout", token, nil)
	if rec.Code != http.StatusOK {
		t.Fatalf("logout = %d", rec.Code)
	}

	rec = doJSON(t, handler, http.MethodGet, "/api/me", token, nil)
	if rec.Code != http.StatusUnauthorized {
		t.Fatalf("me after logout = %d, want 401", rec.Code)
	}
}

func TestPasswordChange(t *testing.T) {
	handler := newTestApp(t).routes()
	token, _ := login(t, handler, "k@example.com", "password123")

	rec := doJSON(t, handler, http.MethodPost, "/api/password", token, map[string]string{
		"oldPassword": "password123",
		"newPassword": "password456",
	})
	if rec.Code != http.StatusOK {
		t.Fatalf("change password = %d", rec.Code)
	}

	if _, code := login(t, handler, "k@example.com", "password123"); code != http.StatusUnauthorized {
		t.Fatalf("old password = %d, want 401", code)
	}
	if _, code := login(t, handler, "k@example.com", "password456"); code != http.StatusOK {
		t.Fatalf("new password = %d, want 200", code)
	}
}

func TestPasswordRejectsShortPassword(t *testing.T) {
	handler := newTestApp(t).routes()
	token, _ := login(t, handler, "k@example.com", "password123")

	rec := doJSON(t, handler, http.MethodPost, "/api/password", token, map[string]string{
		"oldPassword": "password123",
		"newPassword": "short",
	})
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("short password = %d, want 400", rec.Code)
	}
}

func TestBackupsRequireAuth(t *testing.T) {
	handler := newTestApp(t).routes()

	for _, tc := range []struct {
		method string
		path   string
	}{
		{http.MethodGet, "/api/backups"},
		{http.MethodPost, "/api/backups"},
		{http.MethodGet, "/api/backups/1"},
		{http.MethodDelete, "/api/backups/1"},
	} {
		rec := doJSON(t, handler, tc.method, tc.path, "", nil)
		if rec.Code != http.StatusUnauthorized {
			t.Fatalf("%s %s = %d, want 401", tc.method, tc.path, rec.Code)
		}
	}
}

func multipartFile(t *testing.T, filename string, content []byte) (*bytes.Buffer, string) {
	t.Helper()

	body := &bytes.Buffer{}
	writer := multipart.NewWriter(body)
	part, err := writer.CreateFormFile("file", filename)
	if err != nil {
		t.Fatalf("CreateFormFile: %v", err)
	}
	if _, err := part.Write(content); err != nil {
		t.Fatalf("write part: %v", err)
	}
	if err := writer.Close(); err != nil {
		t.Fatalf("close writer: %v", err)
	}
	return body, writer.FormDataContentType()
}

func uploadBackup(t *testing.T, handler http.Handler, token string, content []byte) backupItem {
	t.Helper()
	return uploadBackupNamed(t, handler, token, "backup.zip", content)
}

func uploadBackupNamed(t *testing.T, handler http.Handler, token, filename string, content []byte) backupItem {
	t.Helper()

	body, contentType := multipartFile(t, filename, content)
	req := httptest.NewRequest(http.MethodPost, "/api/backups", body)
	req.Header.Set("Content-Type", contentType)
	req.Header.Set("Authorization", "Bearer "+token)
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusCreated {
		t.Fatalf("upload = %d, body = %s", rec.Code, rec.Body.String())
	}

	var item backupItem
	if err := json.Unmarshal(rec.Body.Bytes(), &item); err != nil {
		t.Fatalf("decode upload: %v", err)
	}
	return item
}

func TestBackupFlow(t *testing.T) {
	handler := newTestApp(t).routes()
	token, _ := login(t, handler, "k@example.com", "password123")

	content := []byte("PK\x03\x04shootlog-backup")
	item := uploadBackup(t, handler, token, content)

	want := sha256.Sum256(content)
	if item.SHA256 != hex.EncodeToString(want[:]) {
		t.Fatalf("sha256 = %s", item.SHA256)
	}
	if item.Size != int64(len(content)) {
		t.Fatalf("size = %d", item.Size)
	}
	if item.Filename != "backup.zip" {
		t.Fatalf("filename = %q, want backup.zip", item.Filename)
	}
	if item.Auto {
		t.Fatal("手动备份不应标记为自动备份")
	}

	rec := doJSON(t, handler, http.MethodGet, "/api/backups", token, nil)
	if rec.Code != http.StatusOK {
		t.Fatalf("list = %d", rec.Code)
	}
	var list struct {
		Items []backupItem `json:"items"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &list); err != nil {
		t.Fatalf("decode list: %v", err)
	}
	if len(list.Items) != 1 || list.Items[0].ID != item.ID {
		t.Fatalf("list = %+v", list.Items)
	}

	rec = doJSON(t, handler, http.MethodGet, "/api/backups/"+strconv.FormatInt(item.ID, 10), token, nil)
	if rec.Code != http.StatusOK {
		t.Fatalf("download = %d", rec.Code)
	}
	if !bytes.Equal(rec.Body.Bytes(), content) {
		t.Fatal("下载内容与上传不一致")
	}

	rec = doJSON(t, handler, http.MethodDelete, "/api/backups/"+strconv.FormatInt(item.ID, 10), token, nil)
	if rec.Code != http.StatusOK {
		t.Fatalf("delete = %d", rec.Code)
	}
	rec = doJSON(t, handler, http.MethodGet, "/api/backups/"+strconv.FormatInt(item.ID, 10), token, nil)
	if rec.Code != http.StatusNotFound {
		t.Fatalf("download after delete = %d, want 404", rec.Code)
	}
}

func TestUploadPreservesAutoFilename(t *testing.T) {
	handler := newTestApp(t).routes()
	token, _ := login(t, handler, "k@example.com", "password123")

	content := []byte("PK\x03\x04auto")
	item := uploadBackupNamed(t, handler, token, "auto-shootlog-20261213-150000.zip", content)
	if item.Filename != "auto-shootlog-20261213-150000.zip" {
		t.Fatalf("filename = %q", item.Filename)
	}
	if !item.Auto {
		t.Fatal("auto- 前缀应标记为自动备份")
	}

	rec := doJSON(t, handler, http.MethodGet, "/api/backups", token, nil)
	var list struct {
		Items []backupItem `json:"items"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &list); err != nil {
		t.Fatalf("decode list: %v", err)
	}
	if len(list.Items) != 1 || !list.Items[0].Auto {
		t.Fatalf("list = %+v", list.Items)
	}

	// 同名再传一份时回退随机名，但仍记为自动备份。
	second := uploadBackupNamed(t, handler, token, "auto-shootlog-20261213-150000.zip", content)
	if second.Filename == item.Filename {
		t.Fatal("同名文件应回退为随机文件名")
	}
	if !second.Auto {
		t.Fatal("同名回退后仍应保留自动标记")
	}
}

func TestUploadSanitizesFilename(t *testing.T) {
	handler := newTestApp(t).routes()
	token, _ := login(t, handler, "k@example.com", "password123")

	item := uploadBackupNamed(t, handler, token, "../../evil.zip", []byte("PK\x03\x04evil"))
	if strings.ContainsAny(item.Filename, `/\`) || strings.HasPrefix(item.Filename, ".") {
		t.Fatalf("非法文件名应回退，got %q", item.Filename)
	}
	if item.Auto {
		t.Fatal("回退文件名不应标记为自动备份")
	}
}

func TestUploadRejectsNonZip(t *testing.T) {
	handler := newTestApp(t).routes()
	token, _ := login(t, handler, "k@example.com", "password123")

	body, contentType := multipartFile(t, "backup.txt", []byte("hello"))
	req := httptest.NewRequest(http.MethodPost, "/api/backups", body)
	req.Header.Set("Content-Type", contentType)
	req.Header.Set("Authorization", "Bearer "+token)
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)

	if rec.Code != http.StatusBadRequest {
		t.Fatalf("non-zip upload = %d, want 400", rec.Code)
	}
}

func TestSafeJoin(t *testing.T) {
	base := t.TempDir()

	if _, ok := safeJoin(base, "../evil.zip"); ok {
		t.Fatal("路径穿越应被拒绝")
	}
	if _, ok := safeJoin(base, `..\evil.zip`); ok {
		t.Fatal("反斜杠路径穿越应被拒绝")
	}
	if _, ok := safeJoin(base, ""); ok {
		t.Fatal("空文件名应被拒绝")
	}
	if _, ok := safeJoin(base, "backup.zip"); !ok {
		t.Fatal("正常文件名应通过")
	}
}

func TestClientIPTrustsForwardedForOnlyFromProxy(t *testing.T) {
	viaProxy := httptest.NewRequest("POST", "/api/login", nil)
	viaProxy.RemoteAddr = "127.0.0.1:5555"
	viaProxy.Header.Set("X-Forwarded-For", "203.0.113.7, 10.0.0.2")
	if got := clientIP(viaProxy); got != "203.0.113.7" {
		t.Fatalf("loopback proxy clientIP = %q, want forwarded client", got)
	}

	direct := httptest.NewRequest("POST", "/api/login", nil)
	direct.RemoteAddr = "198.51.100.9:4433"
	direct.Header.Set("X-Forwarded-For", "203.0.113.7")
	if got := clientIP(direct); got != "198.51.100.9" {
		t.Fatalf("public client spoofed X-Forwarded-For = %q, want direct IP", got)
	}

	invalid := httptest.NewRequest("POST", "/api/login", nil)
	invalid.RemoteAddr = "127.0.0.1:5555"
	invalid.Header.Set("X-Forwarded-For", "not-an-ip")
	if got := clientIP(invalid); got != "127.0.0.1" {
		t.Fatalf("invalid X-Forwarded-For = %q, want proxy IP", got)
	}
}
