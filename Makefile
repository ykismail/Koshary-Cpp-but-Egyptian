CC      = gcc
CFLAGS  = -Wall -Wno-unused-function -g
BUILD   = build
TARGET  = koshary

# macOS ships Bison 2.3, which cannot compile `%code requires`.
# Prefer Homebrew's Bison 3 when it is installed; Linux CI just has `bison`.
BISON3_BREW  := /opt/homebrew/opt/bison/bin/bison
BISON3_LOCAL := /usr/local/opt/bison/bin/bison
ifeq ($(wildcard $(BISON3_BREW)),)
  ifeq ($(wildcard $(BISON3_LOCAL)),)
    BISON ?= bison
  else
    BISON ?= $(BISON3_LOCAL)
  endif
else
  BISON ?= $(BISON3_BREW)
endif

all: $(TARGET)

$(BUILD):
	mkdir -p $(BUILD)

$(BUILD)/parser.tab.c $(BUILD)/parser.tab.h: src/parser.y | $(BUILD)
	$(BISON) -d -v -Werror=conflicts-sr -Werror=conflicts-rr \
	      -o $(BUILD)/parser.tab.c src/parser.y

$(BUILD)/lex.yy.c: src/lexer.l $(BUILD)/parser.tab.h | $(BUILD)
	flex -o $(BUILD)/lex.yy.c src/lexer.l

$(TARGET): $(BUILD)/parser.tab.c $(BUILD)/lex.yy.c
	$(CC) $(CFLAGS) -I$(BUILD) -o $@ $(filter %.c,$^)

test: $(TARGET)
	./run_tests.sh

# Optional GUI (Python 3 + tkinter); it runs ./koshary on the program in its editor.
gui: $(TARGET)
	python3 gui/koshary_gui.py

clean:
	rm -rf $(BUILD) $(TARGET)

.PHONY: all test gui clean
