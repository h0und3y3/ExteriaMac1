# Exteria for macOS — build for Mavericks (10.9) and later
#
# Prerequisites (once):
#   1. Get your own api_id / api_hash at https://my.telegram.org/apps (free, a few
#      minutes). Telegram requires every client to have its own - there is no
#      universal/shared one, and the engine deliberately never bakes one in.
#   2. Generate the credentials header:
#        EXTERIA_API_ID=123456 EXTERIA_API_HASH=0123456789abcdef0123456789abcdef \
#          ./scripts/gen_credentials.sh build/exteria_credentials.h
#   3. make app
#   4. open build/Exteria.app
#
# On Mavericks itself, Xcode's command line tools (Xcode 5.1.1) ship a clang that
# already understands everything used here. On a newer Mac cross-building for 10.9,
# set SDKROOT/MACOSX_DEPLOYMENT_TARGET below as needed - note the comment near
# CRYPTO_LIBS if your SDK no longer ships OpenSSL headers.

APP_NAME      := Exteria
BUILD_DIR     := build
OBJ_DIR       := $(BUILD_DIR)/obj
APP_DIR       := $(BUILD_DIR)/$(APP_NAME).app
CONTENTS_DIR  := $(APP_DIR)/Contents
MACOS_DIR     := $(CONTENTS_DIR)/MacOS
RESOURCES_DIR := $(CONTENTS_DIR)/Resources
CREDENTIALS_H := $(BUILD_DIR)/exteria_credentials.h

MACOSX_DEPLOYMENT_TARGET ?= 10.9

CORE_DIRS := $(shell find Engine/core -type d)
INCLUDES  := $(addprefix -I,$(CORE_DIRS)) -IEngine/net -IMac -I$(BUILD_DIR)

CORE_SRCS := $(shell find Engine/core -name '*.c')
NET_SRCS  := $(shell find Engine/net -name '*.m')
MAC_SRCS  := $(shell find Mac -name '*.m')

CORE_OBJS := $(patsubst Engine/core/%.c,$(OBJ_DIR)/core/%.o,$(CORE_SRCS))
NET_OBJS  := $(patsubst Engine/net/%.m,$(OBJ_DIR)/net/%.o,$(NET_SRCS))
MAC_OBJS  := $(patsubst Mac/%.m,$(OBJ_DIR)/mac/%.o,$(MAC_SRCS))

CC        := clang
OBJC      := clang

# The core engine (Engine/core, Engine/net) keeps Exteria's original manual-retain-
# release style, so it is compiled WITHOUT ARC; the new Mac/ UI layer is written with
# ARC. Both link into the same binary without conflict - ARC is a per-file compiler
# setting, not a whole-program one.
CFLAGS      := -std=c11 -O2 -Wall -Wno-unused-parameter -mmacosx-version-min=$(MACOSX_DEPLOYMENT_TARGET) $(INCLUDES)
OBJCFLAGS   := -fobjc-arc -fmodules -mmacosx-version-min=$(MACOSX_DEPLOYMENT_TARGET) $(INCLUDES)
NOARCFLAGS  := -fno-objc-arc -fmodules -mmacosx-version-min=$(MACOSX_DEPLOYMENT_TARGET) $(INCLUDES)

# Mavericks' SDK (Xcode 5.x) is one of the last to still ship OpenSSL's headers and
# dylib; the MTProto crypto layer (Engine/core/crypto/exteria_crypto.c) needs
# <openssl/bn.h|evp.h|hmac.h>. If you build against a newer SDK that removed them,
# install OpenSSL yourself (e.g. `brew install openssl@1.1`) and point these two at it:
#   CRYPTO_CFLAGS := -I/usr/local/opt/openssl@1.1/include
#   CRYPTO_LIBS   := -L/usr/local/opt/openssl@1.1/lib -lcrypto
CRYPTO_CFLAGS ?=
CRYPTO_LIBS   ?= -lcrypto

FRAMEWORKS := -framework Foundation -framework AppKit -framework Security -framework ImageIO -framework CoreGraphics
LIBS       := -lsqlite3 -lobjc -lz $(CRYPTO_LIBS)

.PHONY: all app credentials-check clean run

all: app

credentials-check:
	@if [ ! -f "$(CREDENTIALS_H)" ]; then \
		echo "Missing $(CREDENTIALS_H)."; \
		echo "Run: EXTERIA_API_ID=... EXTERIA_API_HASH=... ./scripts/gen_credentials.sh $(CREDENTIALS_H)"; \
		echo "(get an api_id/api_hash at https://my.telegram.org/apps)"; \
		exit 1; \
	fi

$(OBJ_DIR)/core/%.o: Engine/core/%.c
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) $(CRYPTO_CFLAGS) -c $< -o $@

$(OBJ_DIR)/net/%.o: Engine/net/%.m
	@mkdir -p $(dir $@)
	$(OBJC) $(NOARCFLAGS) -c $< -o $@

$(OBJ_DIR)/mac/%.o: Mac/%.m
	@mkdir -p $(dir $@)
	$(OBJC) $(OBJCFLAGS) -c $< -o $@

$(MACOS_DIR)/$(APP_NAME): credentials-check $(CORE_OBJS) $(NET_OBJS) $(MAC_OBJS)
	@mkdir -p $(MACOS_DIR)
	$(OBJC) $(OBJCFLAGS) $(CORE_OBJS) $(NET_OBJS) $(MAC_OBJS) $(FRAMEWORKS) $(LIBS) -o $@

app: $(MACOS_DIR)/$(APP_NAME)
	@mkdir -p $(RESOURCES_DIR)
	@cp Mac/Info.plist $(CONTENTS_DIR)/Info.plist
	@echo "APPL????" > $(CONTENTS_DIR)/PkgInfo
	@echo "Built $(APP_DIR)"

run: app
	open $(APP_DIR)

clean:
	rm -rf $(BUILD_DIR)
