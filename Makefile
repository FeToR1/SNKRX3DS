# Minimal libctru bootstrap. Run with GNU make in the devkitPro shell.
.DEFAULT_GOAL := all
.SUFFIXES:

ifeq ($(strip $(DEVKITARM)),)
$(error DEVKITARM is missing. Install devkitPro 3ds-dev and use its shell)
endif

TARGET := snkrx3ds
BUILD := build
export APP_TITLE := SNKRX 3DS bootstrap
export APP_DESCRIPTION := Two screens and input test
export APP_AUTHOR := SNKRX3DS contributors

include $(DEVKITARM)/3ds_rules

ARCH := -march=armv6k -mtune=mpcore -mfloat-abi=hard -mtp=soft
CFLAGS := -g -O2 -Wall -Wextra -std=gnu11 -mword-relocations \
          -ffunction-sections -fdata-sections $(ARCH) $(INCLUDE) -D__3DS__
LDFLAGS = -specs=3dsx.specs -g $(ARCH) -Wl,-Map,$(OUTPUT).map
LIBS := -lctru -lm

ifneq ($(BUILD),$(notdir $(CURDIR)))
export TOPDIR := $(CURDIR)
export OUTPUT := $(CURDIR)/$(TARGET)
export DEPSDIR := $(CURDIR)/$(BUILD)
export VPATH := $(CURDIR)/source
export INCLUDE := -I$(CTRULIB)/include -I$(CURDIR)/$(BUILD)
export LIBPATHS := -L$(CTRULIB)/lib
export OFILES := $(notdir $(patsubst %.c,%.o,$(wildcard source/*.c)))
export LD := $(CC)
export _3DSXFLAGS := --smdh=$(OUTPUT).smdh

.PHONY: all clean
all: $(BUILD)
	@$(MAKE) --no-print-directory -C $(BUILD) -f $(TOPDIR)/Makefile

$(BUILD):
	@mkdir -p $(BUILD)

clean:
	rm -rf $(BUILD)
	rm -f $(TARGET).3dsx $(TARGET).smdh $(TARGET).elf $(TARGET).map $(TARGET).lst
else
.PHONY: all
all: $(OUTPUT).3dsx
$(OUTPUT).3dsx: $(OUTPUT).elf $(OUTPUT).smdh
$(OUTPUT).elf: $(OFILES)
-include $(DEPSDIR)/*.d
endif
