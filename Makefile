CC      = gcc
CFLAGS  = -Wall -Wno-unused-function -g
BUILD   = build
TARGET  = koshary

all: $(TARGET)

$(BUILD):
	mkdir -p $(BUILD)

$(BUILD)/parser.tab.c $(BUILD)/parser.tab.h: src/parser.y | $(BUILD)
	bison -d -v -Werror=conflicts-sr -Werror=conflicts-rr \
	      -o $(BUILD)/parser.tab.c src/parser.y

$(BUILD)/lex.yy.c: src/lexer.l $(BUILD)/parser.tab.h | $(BUILD)
	flex -o $(BUILD)/lex.yy.c src/lexer.l

$(TARGET): $(BUILD)/parser.tab.c $(BUILD)/lex.yy.c src/messages.h
	$(CC) $(CFLAGS) -I$(BUILD) -Isrc -o $@ $(filter %.c,$^)

test: $(TARGET)
	./run_tests.sh

clean:
	rm -rf $(BUILD) $(TARGET)

.PHONY: all test clean
