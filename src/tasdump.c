// tasdump: read (and optionally write) TAS5782M registers over /dev/i2c-N
// usage:
//   tasdump dump  [bus] [addr]            -> prints "book page reg value" (hex) for known books/pages
//   tasdump apply <file> [bus] [addr]     -> writes "book page reg value" lines from file
// Always restores book 0 / page 0 at the end.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <linux/i2c.h>
#include <linux/i2c-dev.h>

static int fd;
static int addr = 0x49;

static int wr(unsigned char reg, unsigned char val) {
    unsigned char buf[2] = {reg, val};
    struct i2c_msg msg = {(unsigned short)addr, 0, 2, buf};
    struct i2c_rdwr_ioctl_data d = {&msg, 1};
    return ioctl(fd, I2C_RDWR, &d) < 0 ? -1 : 0;
}

static int rd(unsigned char reg, unsigned char *val) {
    struct i2c_msg msgs[2] = {
        {(unsigned short)addr, 0, 1, &reg},
        {(unsigned short)addr, I2C_M_RD, 1, val},
    };
    struct i2c_rdwr_ioctl_data d = {msgs, 2};
    return ioctl(fd, I2C_RDWR, &d) < 0 ? -1 : 0;
}

static int select_bp(int book, int page) {
    if (wr(0x00, 0x00)) return -1;          // page 0
    if (wr(0x7f, (unsigned char)book)) return -1; // book
    if (wr(0x00, (unsigned char)page)) return -1; // page
    return 0;
}

static void restore(void) { select_bp(0, 0); }

static int dump_page(int book, int page) {
    if (select_bp(book, page)) { fprintf(stderr, "select %02x/%02x failed\n", book, page); return -1; }
    for (int r = 1; r < 0x80; r++) {
        if (r == 0x7f && page == 0) continue; // book select lives on page 0 only
        unsigned char v;
        if (rd((unsigned char)r, &v)) { fprintf(stderr, "read %02x/%02x/%02x failed\n", book, page, r); return -1; }
        printf("%02x %02x %02x %02x\n", book, page, r, v);
    }
    return 0;
}

int main(int argc, char **argv) {
    if (argc < 2) { fprintf(stderr, "usage: tasdump dump|apply ...\n"); return 1; }
    int apply = !strcmp(argv[1], "apply");
    const char *file = NULL;
    int ai = 2;
    if (apply) { if (argc < 3) { fprintf(stderr, "apply needs file\n"); return 1; } file = argv[2]; ai = 3; }
    int bus = argc > ai ? atoi(argv[ai]) : 1;
    if (argc > ai + 1) addr = (int)strtol(argv[ai + 1], NULL, 16);
    char dev[32];
    snprintf(dev, sizeof dev, "/dev/i2c-%d", bus);
    fd = open(dev, O_RDWR);
    if (fd < 0) { perror(dev); return 1; }

    int rc = 0;
    if (!apply) {
        // Book 0: control registers (pages 0,1). Book 0x8C: DSP coefficient RAM (pages 0x00-0x3F).
        if (dump_page(0x00, 0x00)) rc = 2;
        if (!rc && dump_page(0x00, 0x01)) rc = 2;
        for (int p = 0; !rc && p < 0x40; p++) if (dump_page(0x8c, p)) rc = 2;
    } else {
        FILE *f = fopen(file, "r");
        if (!f) { perror(file); return 1; }
        unsigned b, p, r, v; int cb = -1, cp = -1, n = 0;
        char line[128];
        while (fgets(line, sizeof line, f)) {
            if (sscanf(line, "%x %x %x %x", &b, &p, &r, &v) != 4) continue;
            if ((int)b != cb || (int)p != cp) {
                if (select_bp((int)b, (int)p)) { fprintf(stderr, "select failed\n"); rc = 2; break; }
                cb = (int)b; cp = (int)p;
            }
            if (wr((unsigned char)r, (unsigned char)v)) { fprintf(stderr, "write %02x/%02x/%02x failed\n", b, p, r); rc = 2; break; }
            n++;
        }
        fclose(f);
        fprintf(stderr, "%d registers written\n", n);
    }
    restore();
    close(fd);
    return rc;
}
