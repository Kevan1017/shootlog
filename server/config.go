package main

import (
	"os"
	"strconv"
	"time"
)

type config struct {
	addr      string
	dataDir   string
	tokenTTL  time.Duration
	maxUpload int64
}

func loadConfig() config {
	return config{
		addr:      envString("SHOOTLOG_ADDR", "127.0.0.1:8080"),
		dataDir:   envString("SHOOTLOG_DATA", "./data"),
		tokenTTL:  time.Duration(envInt("SHOOTLOG_TOKEN_TTL_HOURS", 720)) * time.Hour,
		maxUpload: int64(envInt("SHOOTLOG_MAX_UPLOAD_MB", 200)) << 20,
	}
}

func envString(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}

func envInt(key string, fallback int) int {
	v := os.Getenv(key)
	if v == "" {
		return fallback
	}
	n, err := strconv.Atoi(v)
	if err != nil || n <= 0 {
		return fallback
	}
	return n
}
