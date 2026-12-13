package main

import (
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"time"
)

type backupItem struct {
	ID        int64  `json:"id"`
	Filename  string `json:"filename"`
	Size      int64  `json:"size"`
	SHA256    string `json:"sha256"`
	CreatedAt int64  `json:"createdAt"`
	Auto      bool   `json:"auto"`
}

var backupNamePattern = regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9._-]{0,99}\.zip$`)

// safeBackupName 只接受扁平的 ascii zip 文件名，其余一律丢弃、回退随机名。
func safeBackupName(raw string) (string, bool) {
	name := strings.TrimSpace(raw)
	if !backupNamePattern.MatchString(name) {
		return "", false
	}
	return name, true
}

func (a *app) handleUpload(w http.ResponseWriter, r *http.Request) {
	user := userFrom(r)

	r.Body = http.MaxBytesReader(w, r.Body, a.cfg.maxUpload+(1<<20))
	if err := r.ParseMultipartForm(32 << 20); err != nil {
		writeErr(w, http.StatusBadRequest, "invalid_upload", "上传内容无效")
		return
	}
	file, header, err := r.FormFile("file")
	if err != nil {
		writeErr(w, http.StatusBadRequest, "missing_file", "缺少备份文件")
		return
	}
	defer file.Close()

	if !strings.EqualFold(filepath.Ext(header.Filename), ".zip") {
		writeErr(w, http.StatusBadRequest, "invalid_file", "只支持 zip 备份文件")
		return
	}
	if header.Size > a.cfg.maxUpload {
		writeErr(w, http.StatusRequestEntityTooLarge, "too_large", "备份文件超过大小限制")
		return
	}

	dir := filepath.Join(a.cfg.dataDir, "backups")
	if err := os.MkdirAll(dir, 0o750); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal", "保存失败，请稍后重试")
		return
	}

	requested, hasName := safeBackupName(header.Filename)
	isAuto := hasName && strings.HasPrefix(requested, "auto-")

	var (
		name string
		path string
		dst  *os.File
	)
	if hasName {
		if candidate, ok := safeJoin(dir, requested); ok {
			file, err := os.OpenFile(candidate, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0o640)
			if err == nil {
				name, path, dst = requested, candidate, file
			}
		}
	}
	if dst == nil {
		// 同名已存在（含换名兜底）时退回时间戳随机名。
		name = fmt.Sprintf("%s-%s.zip", time.Now().Format("20060102-150405"), randomHex(4))
		candidate, ok := safeJoin(dir, name)
		if !ok {
			writeErr(w, http.StatusInternalServerError, "internal", "保存失败，请稍后重试")
			return
		}
		file, err := os.OpenFile(candidate, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0o640)
		if err != nil {
			writeErr(w, http.StatusInternalServerError, "internal", "保存失败，请稍后重试")
			return
		}
		path, dst = candidate, file
	}

	hasher := sha256.New()
	written, copyErr := io.Copy(io.MultiWriter(dst, hasher), file)
	closeErr := dst.Close()
	if copyErr != nil || closeErr != nil {
		_ = os.Remove(path)
		writeErr(w, http.StatusInternalServerError, "internal", "保存失败，请稍后重试")
		return
	}

	digest := hex.EncodeToString(hasher.Sum(nil))
	now := time.Now().Unix()
	autoFlag := 0
	if isAuto {
		autoFlag = 1
	}
	result, err := a.db.Exec(
		`INSERT INTO backups (user_id, filename, size, sha256, created_at, is_auto) VALUES (?, ?, ?, ?, ?, ?)`,
		user.ID, name, written, digest, now, autoFlag,
	)
	if err != nil {
		_ = os.Remove(path)
		writeErr(w, http.StatusInternalServerError, "internal", "保存失败，请稍后重试")
		return
	}
	id, _ := result.LastInsertId()

	writeJSON(w, http.StatusCreated, backupItem{
		ID:        id,
		Filename:  name,
		Size:      written,
		SHA256:    digest,
		CreatedAt: now,
		Auto:      isAuto,
	})
}

func (a *app) handleList(w http.ResponseWriter, r *http.Request) {
	user := userFrom(r)
	rows, err := a.db.Query(
		`SELECT id, filename, size, sha256, created_at, is_auto FROM backups
		 WHERE user_id = ? ORDER BY id DESC`,
		user.ID,
	)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal", "读取失败，请稍后重试")
		return
	}
	defer rows.Close()

	items := make([]backupItem, 0)
	for rows.Next() {
		var (
			item   backupItem
			autoID int
		)
		if err := rows.Scan(&item.ID, &item.Filename, &item.Size, &item.SHA256, &item.CreatedAt, &autoID); err != nil {
			writeErr(w, http.StatusInternalServerError, "internal", "读取失败，请稍后重试")
			return
		}
		item.Auto = autoID != 0
		items = append(items, item)
	}
	if err := rows.Err(); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal", "读取失败，请稍后重试")
		return
	}

	writeJSON(w, http.StatusOK, map[string]any{"items": items})
}

func (a *app) handleDownload(w http.ResponseWriter, r *http.Request) {
	user := userFrom(r)
	id, ok := parseID(r.PathValue("id"))
	if !ok {
		writeErr(w, http.StatusBadRequest, "invalid_id", "备份编号无效")
		return
	}

	var name string
	err := a.db.QueryRow(
		`SELECT filename FROM backups WHERE id = ? AND user_id = ?`, id, user.ID,
	).Scan(&name)
	if err == sql.ErrNoRows {
		writeErr(w, http.StatusNotFound, "not_found", "备份不存在")
		return
	}
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal", "读取失败，请稍后重试")
		return
	}

	path, ok := safeJoin(filepath.Join(a.cfg.dataDir, "backups"), name)
	if !ok {
		writeErr(w, http.StatusInternalServerError, "internal", "备份文件异常")
		return
	}
	file, err := os.Open(path)
	if err != nil {
		writeErr(w, http.StatusNotFound, "not_found", "备份文件不存在")
		return
	}
	defer file.Close()

	w.Header().Set("Content-Type", "application/zip")
	w.Header().Set("Content-Disposition", fmt.Sprintf(`attachment; filename="%s"`, name))
	http.ServeContent(w, r, name, time.Time{}, file)
}

func (a *app) handleDelete(w http.ResponseWriter, r *http.Request) {
	user := userFrom(r)
	id, ok := parseID(r.PathValue("id"))
	if !ok {
		writeErr(w, http.StatusBadRequest, "invalid_id", "备份编号无效")
		return
	}

	var name string
	err := a.db.QueryRow(
		`SELECT filename FROM backups WHERE id = ? AND user_id = ?`, id, user.ID,
	).Scan(&name)
	if err == sql.ErrNoRows {
		writeErr(w, http.StatusNotFound, "not_found", "备份不存在")
		return
	}
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal", "删除失败，请稍后重试")
		return
	}

	if _, err := a.db.Exec(`DELETE FROM backups WHERE id = ? AND user_id = ?`, id, user.ID); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal", "删除失败，请稍后重试")
		return
	}
	if path, ok := safeJoin(filepath.Join(a.cfg.dataDir, "backups"), name); ok {
		_ = os.Remove(path)
	}

	writeJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func parseID(value string) (int64, bool) {
	id, err := strconv.ParseInt(value, 10, 64)
	return id, err == nil && id > 0
}
