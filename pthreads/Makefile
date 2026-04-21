CC = gcc
CFLAGS = -O2 -Wall -Wextra -pthread

SRCS = 1_1.c 1_2.c 1_3.c 1_4.c
PROGS = 1_1 1_2 1_3 1_4

all: $(PROGS)

%: %.c
	$(CC) $(CFLAGS) $< -o $@

.PHONY: run-%
run-%: %
	./$(patsubst run-%,%,$@) $(ARGS)

.PHONY: clean
clean:
	rm -f $(PROGS) *.o