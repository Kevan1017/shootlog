#!/usr/bin/env bash
set -eu
set -o pipefail
set +x

# 以仓库根目录为工作目录执行
cd "$(dirname "$0")/.."

export PUB_HOSTED_URL=https://pub.flutter-io.cn
export FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
export ANDROID_SDK_ROOT=/root/android-sdk
export ANDROID_HOME=/root/android-sdk
export PATH=/root/flutter-sdk/bin:/root/android-sdk/cmdline-tools/latest/bin:/root/android-sdk/platform-tools:$PATH

MSG=$(git log -1 --pretty=%B)
case "$MSG" in
  release:*)
    echo "检测到发版提交"
    ;;
  *)
    echo "非 release: 提交，跳过构建"
    exit 0
    ;;
esac

pick() { if [ -n "$1" ]; then printf '%s' "$1"; else printf '%s' "$2"; fi; }
KEYSTORE_B64=$(pick "${1:-}" "${2:-}")
STORE_PWD=$(pick "${3:-}" "${4:-}")
KEY_ALIAS=$(pick "${5:-}" "${6:-}")
KEY_PWD=$(pick "${7:-}" "${8:-}")
TOKEN=$(pick "${9:-}" "${10:-}")

echo "参数长度: keystore=${#KEYSTORE_B64} storePwd=${#STORE_PWD} alias=${#KEY_ALIAS} keyPwd=${#KEY_PWD} token=${#TOKEN}"
echo "探查 .system 目录:"
find /root/workspace/.system -maxdepth 4 -printf '%y %p %s\n' 2>/dev/null | head -100 || true
for f in "$(printenv SYSTEM_PARAMETER_RESULT_DIR || true)" "$(printenv SYSTEM_FILE_PARAMETER_CACHE || true)"; do
  echo "== $f"
  if [ -d "$f" ]; then
    ls -la "$f" 2>/dev/null || true
  elif [ -f "$f" ]; then
    echo "文件大小: $(wc -c < "$f")"
    echo "开头20字符: $(head -c 20 "$f" 2>/dev/null | tr -d '\0')"
    echo "键名: $(head -c 4000 "$f" 2>/dev/null | grep -o -E '^[A-Za-z_][A-Za-z0-9_]*=' | head -20 | tr '\n' ' ')"
    echo "JSON键名: $(head -c 4000 "$f" 2>/dev/null | grep -o -E '"[A-Za-z_][A-Za-z0-9_]*":' | head -20 | tr '\n' ' ')"
  else
    echo "路径不存在"
  fi
done
echo "引用参数名的文件:"
grep -rl 'ANDROID_KEYSTORE_BASE64' /root/workspace/.system /opt 2>/dev/null | head -10 || true
missing=""
[ -n "$KEYSTORE_B64" ] || missing="$missing ANDROID_KEYSTORE_BASE64"
[ -n "$STORE_PWD" ] || missing="$missing ANDROID_STORE_PASSWORD"
[ -n "$KEY_ALIAS" ] || missing="$missing ANDROID_KEY_ALIAS"
[ -n "$KEY_PWD" ] || missing="$missing ANDROID_KEY_PASSWORD"
[ -n "$TOKEN" ] || missing="$missing RELEASE_TOKEN"
if [ -n "$missing" ]; then
  echo "缺少流水线变量:$missing"
  echo "请检查流水线「参数设置」中是否已添加，且 Yml 命令里用 \${参数名} 引用"
  exit 1
fi

if [ "${#KEYSTORE_B64}" -lt 1000 ]; then
  echo "keystore 参数长度不足（${#KEYSTORE_B64}），占位符未被替换成实际值，提前退出"
  exit 1
fi

echo "=== 1/7 基础工具与 JDK 17 ==="
apt-get update -qq
apt-get install -y -qq openjdk-17-jdk-headless xz-utils unzip curl
export JAVA_HOME=$(dirname "$(dirname "$(readlink -f "$(which javac)")")")
java -version

echo "=== 2/7 Flutter 3.47.9 ==="
if [ ! -x /root/flutter-sdk/bin/flutter ]; then
  curl -fL -o /tmp/flutter.tar.xz "$FLUTTER_STORAGE_BASE_URL/flutter_infra_release/releases/stable/linux/flutter_linux_3.47.9-stable.tar.xz"
  tar -xJf /tmp/flutter.tar.xz -C /root
  mv /root/flutter /root/flutter-sdk
fi
flutter --version

echo "=== 3/7 Android SDK 36 ==="
if [ ! -d /root/android-sdk/platforms/android-36 ]; then
  mkdir -p /root/android-sdk/cmdline-tools
  curl -fL -o /tmp/cmdline-tools.zip https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip
  unzip -q /tmp/cmdline-tools.zip -d /tmp
  mv /tmp/cmdline-tools /root/android-sdk/cmdline-tools/latest
  yes | sdkmanager --licenses > /dev/null || true
  sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.0.0" "ndk;28.2.13676358"
fi

echo "=== 4/7 还原签名 ==="
KS_SIZE=$(printf '%s' "$KEYSTORE_B64" | base64 -d 2>/dev/null | wc -c)
echo "keystore 解码后字节数: $KS_SIZE"
if [ "$KS_SIZE" -lt 1000 ]; then
  echo "keystore 数据异常：base64 可能被截断（参数值有长度限制）"
  exit 1
fi
printf '%s' "$KEYSTORE_B64" | base64 -d > /root/shootlog-release.jks
cat > android/key.properties <<EOF
storeFile=/root/shootlog-release.jks
storePassword=$STORE_PWD
keyAlias=$KEY_ALIAS
keyPassword=$KEY_PWD
EOF

echo "=== 5/7 国内镜像 ==="
sed -i 's#services.gradle.org/distributions#mirrors.cloud.tencent.com/gradle#' android/gradle/wrapper/gradle-wrapper.properties
mkdir -p /root/.gradle
cat > /root/.gradle/init.gradle <<'GRADLE'
allprojects {
  buildscript {
    repositories {
      maven { url 'https://maven.aliyun.com/repository/google' }
      maven { url 'https://maven.aliyun.com/repository/public' }
    }
  }
  repositories {
    maven { url 'https://maven.aliyun.com/repository/google' }
    maven { url 'https://maven.aliyun.com/repository/public' }
    maven { url 'https://maven.aliyun.com/repository/gradle-plugin' }
  }
}
GRADLE

echo "=== 6/7 构建 APK ==="
flutter pub get
flutter build apk --release
ls -lh build/app/outputs/flutter-apk/app-release.apk

echo "=== 7/7 发布发行版 ==="
VERSION=$(awk '/^version:/{print $2; exit}' pubspec.yaml)
NAME=${VERSION%%+*}
TAG="v$NAME"
echo "版本: $VERSION -> 发行版 $TAG"
CODE=$(curl -s -o /dev/null -w '%{http_code}' "https://gitee.com/api/v5/repos/lrevan/shootlog/releases/tags/$TAG?access_token=$TOKEN")
if [ "$CODE" = "200" ]; then
  echo "发行版 $TAG 已存在，跳过发布（需要重发请先删掉旧发行版）"
  exit 0
fi
cp build/app/outputs/flutter-apk/app-release.apk "/tmp/shootlog-$NAME.apk"
REL=$(curl -s -X POST "https://gitee.com/api/v5/repos/lrevan/shootlog/releases" \
  --data-urlencode "access_token=$TOKEN" \
  --data-urlencode "tag_name=$TAG" \
  --data-urlencode "target_commitish=master" \
  --data-urlencode "name=$TAG" \
  --data-urlencode "body=$(git log -1 --pretty=%B | tail -n +2)")
REL_ID=$(echo "$REL" | grep -o '"id":[0-9]*' | head -n 1 | cut -d: -f2)
if [ -z "$REL_ID" ]; then
  echo "创建发行版失败，返回内容:"
  echo "$REL"
  exit 1
fi
echo "release id: $REL_ID"
curl -sf -X POST "https://gitee.com/api/v5/repos/lrevan/shootlog/releases/$REL_ID/attach_files?access_token=$TOKEN" \
  -F "file=@/tmp/shootlog-$NAME.apk"
echo "发行版 $TAG 发布完成"
