CC = gcc
CFLAGS = -O2 -Wall -Wextra -fopenmp

SRCS = 2_1.c 2_2.c 2_3.c
PROGS = 2_1 2_2 2_3

all: $(PROGS)

%: %.c
	$(CC) $(CFLAGS) $< -o $@

.PHONY: run-%
run-%: %
	./$(patsubst run-%,%,$@) $(ARGS)

.PHONY: clean
clean:
	rm -f $(PROGS) *.o
