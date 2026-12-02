#!/usr/bin/env bash
set -euo pipefail

echo "=== Установка зависимостей для setup.sh ==="

# --- Установка системных пакетов ---
sudo apt update

sudo apt install -y \
    git curl unzip tar xz-utils python3 python3-venv \
    pkg-config ninja-build glslang-tools \
    clang lld llvm \
    mingw-w64 mingw-w64-tools \
    flex bison \
    libdrm-dev libxcb1-dev libx11-dev libx11-xcb-dev \
    libxrandr-dev libxshmfence-dev libwayland-dev wayland-protocols \
    libxcb-randr0-dev libxcb-dri3-dev libxcb-present-dev \
    libxcb-shm0-dev libxcb-sync-dev libxcb-xfixes0-dev

# --- Установка Clang 19 (требуется Windows SDK для сборки victory) ---
# Ошибка STL1000: Windows SDK требует Clang 19.0.0 или новее.
CLANG_CL_19="$(ls /usr/bin/clang-cl-19 2>/dev/null || true)"
if [[ -z "$CLANG_CL_19" ]]; then
    echo "Установка Clang 19 (требуется для Windows SDK)..."
    # Добавить репозиторий LLVM для Ubuntu 24.04 (noble)
    if ! grep -q "apt.llvm.org" /etc/apt/sources.list.d/llvm.list 2>/dev/null; then
        wget -qO- https://apt.llvm.org/llvm-snapshot.gpg.key | sudo tee /etc/apt/trusted.gpg.d/apt.llvm.org.asc >/dev/null
        echo "deb http://apt.llvm.org/noble/ llvm-toolchain-noble-19 main" | sudo tee /etc/apt/sources.list.d/llvm.list
        sudo apt update
    fi
    sudo apt install -y clang-19
fi

# --- Проверка наличия clang-cl-XX ---
CLANG_CL="$(ls /usr/bin/clang-cl-* 2>/dev/null | head -1 || true)"
if [[ -z "$CLANG_CL" ]]; then
    echo "ОШИБКА: clang-cl не найден. Попробуйте установить clang-tools-18:"
    echo "  sudo apt install clang-tools-18"
    exit 1
fi

# --- Создание симлинков ---
echo "Создание симлинков..."

# clang-cl (приоритет — версия 19, если есть)
if [[ -f /usr/bin/clang-cl-19 ]]; then
    sudo ln -sf /usr/bin/clang-cl-19 /usr/bin/clang-cl
    echo "  /usr/bin/clang-cl -> /usr/bin/clang-cl-19"
elif [[ ! -e /usr/bin/clang-cl ]]; then
    sudo ln -s "$CLANG_CL" /usr/bin/clang-cl
    echo "  /usr/bin/clang-cl -> $CLANG_CL"
fi

# widl
if [[ ! -e /usr/bin/widl ]]; then
    sudo ln -s /usr/bin/x86_64-w64-mingw32-widl /usr/bin/widl
    echo "  /usr/bin/widl -> /usr/bin/x86_64-w64-mingw32-widl"
fi

# --- Проверка всех инструментов ---
echo ""
echo "=== Проверка инструментов ==="

MISSING=()
for t in git curl unzip tar xz python3 pkg-config ninja glslangValidator \
         clang-cl lld-link llvm-lib \
         x86_64-w64-mingw32-gcc x86_64-w64-mingw32-g++ x86_64-w64-mingw32-strip \
         widl cargo rustup make flex bison systemd-run unshare; do
    if command -v "$t" >/dev/null 2>&1; then
        echo "  OK: $t"
    else
        echo "  MISSING: $t"
        MISSING+=("$t")
    fi
done

# --- Проверка версии clang-cl ---
echo ""
echo "=== Проверка версии clang-cl ==="
CLANG_CL_VERSION="$(clang-cl --version 2>/dev/null | head -1 || true)"
echo "  $CLANG_CL_VERSION"
if [[ "$CLANG_CL_VERSION" =~ clang\ version\ (1[0-8])\.[0-9] ]]; then
    echo "  ВНИМАНИЕ: Clang 18 или старее. Windows SDK требует Clang 19.0.0+ (ошибка STL1000)."
    echo "  Установите Clang 19: sudo apt install clang-19"
fi

# --- Проверка pkg-config зависимостей для Mesa ---
echo ""
echo "=== Проверка pkg-config зависимостей для Mesa ==="

PC_MISSING=()
for p in "libdrm >= 2.4.133" "libdrm_amdgpu >= 2.4.133" xcb xcb-randr x11-xcb \
         "xcb-dri3 >= 1.13" "xcb-present >= 1.13" xcb-shm xcb-sync \
         "xshmfence >= 1.1" xcb-xfixes "xrandr >= 1.3" \
         "wayland-client >= 1.18" "wayland-server >= 1.18" \
         "wayland-protocols >= 1.49"; do
    if pkg-config --exists "$p" 2>/dev/null; then
        echo "  OK: $p"
    else
        echo "  MISSING: $p"
        PC_MISSING+=("$p")
    fi
done

# --- Итог ---
echo ""
if (( ${#MISSING[@]} )); then
    echo "НЕ ХВАТАЕТ инструментов: ${MISSING[*]}"
    exit 1
fi

if (( ${#PC_MISSING[@]} )); then
    echo "НЕ ХВАТАЕТ pkg-config пакетов: ${PC_MISSING[*]}"
    echo "  Debian/Ubuntu: libdrm-dev libxcb1-dev libx11-dev libx11-xcb-dev libxrandr-dev libxshmfence-dev libwayland-dev wayland-protocols"
    echo "  Также: libxcb-randr0-dev libxcb-dri3-dev libxcb-present-dev libxcb-shm0-dev libxcb-sync-dev libxcb-xfixes0-dev"
    exit 1
fi

echo "ВСЁ ГОТОВО! Запускайте: ./setup.sh"
