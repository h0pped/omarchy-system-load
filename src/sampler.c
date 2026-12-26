// Watches the load for the bar. Every two seconds it reads three small kernel
// files, kept open, and prints a line only when the bar should change, so the
// shell sleeps through all the other times.
//
//   tick cpu% memory% watts hot      (watts is -1 without a sensor)
//
// `hot` adds up 1 for CPU, 2 for memory and 4 for power. Where each of them
// starts comes as arguments: CPU %, memory %, watts. BarWidget.qml builds this
// on first use.
#include <fcntl.h>
#include <math.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <time.h>
#include <unistd.h>

enum { CPU, MEM, POW, COUNT };

// A smaller change than this isn't worth a redraw: percent, percent, watts.
static const double band[COUNT] = { 4, 2, 2 };
// One this many times larger shows at once; the ones in between wait until the
// last redraw is a few samples old.
enum { LARGE = 3, PATIENCE = 4 };
// How far below its limit something hot has to fall to calm down.
static const double slack[COUNT] = { 5, 5, 1.5 };

static char buffer[4096];

// The start of the file, as far as `size` goes.
static const char *fetch(int fd, size_t size) {
  ssize_t n = fd < 0 ? -1 : pread(fd, buffer, size, 0);
  buffer[n > 0 ? n : 0] = 0;
  return buffer;
}

static double field(const char *text, const char *name) {
  const char *at = strstr(text, name);
  return at ? strtod(at + strlen(name), NULL) : 0;
}

// Sensors are numbered anew at each boot, so this one is found by its name.
static int find_power(void) {
  char path[80];
  for (int h = 0; h < 24; h++)
    for (int p = 1; p <= 4; p++) {
      snprintf(path, sizeof path, "/sys/class/hwmon/hwmon%d/power%d_label", h, p);
      int fd = open(path, O_RDONLY | O_CLOEXEC);
      if (fd < 0) continue;
      int found = !strcmp(fetch(fd, 64), "Total System Power\n");
      close(fd);
      if (!found) continue;
      snprintf(path, sizeof path, "/sys/class/hwmon/hwmon%d/power%d_input", h, p);
      return open(path, O_RDONLY | O_CLOEXEC);
    }
  return -1;
}

static void rest(long ms) {
  struct timespec t = { ms / 1000, ms % 1000 * 1000000 };
  nanosleep(&t, NULL);
}

int main(int count, char **args) {
  if (count != 1 + COUNT) return 2;
  double limit[COUNT];
  for (int i = 0; i < COUNT; i++) limit[i] = strtod(args[1 + i], NULL);

  // Go when the shell goes, and let the kernel wake this together with others.
  prctl(PR_SET_PDEATHSIG, SIGTERM);
  prctl(PR_SET_TIMERSLACK, 50000000);

  int stat = open("/proc/stat", O_RDONLY | O_CLOEXEC);
  int memory = open("/proc/meminfo", O_RDONLY | O_CLOEXEC);
  int power = find_power();
  double before_total = 0, before_idle = 0, shown[COUNT] = { -100, -100, -100 };
  int over[COUNT] = { 0 }, was_hot = -1;
  long spoke = 0;

  for (long tick = 0;; tick++) {
    // user nice system idle iowait irq softirq steal
    const char *at = fetch(stat, 256) + 3;
    double total = 0, idle = 0;
    for (int i = 0; i < 8; i++) {
      char *end;
      double part = strtod(at, &end);
      at = end;
      total += part;
      if (i == 3 || i == 4) idle += part;
    }
    double span = total - before_total, still = idle - before_idle;
    before_total = total;
    before_idle = idle;
    // CPU use is the change between two samples, so the second comes quickly.
    if (tick == 0) { rest(100); continue; }

    double now[COUNT] = { span > 0 ? 100 * (span - still) / span : 0, 0, 0 };
    const char *text = fetch(memory, 256);
    double all = field(text, "MemTotal:");
    if (all > 0) now[MEM] = 100 * (all - field(text, "MemAvailable:")) / all;
    if (power >= 0) now[POW] = strtod(fetch(power, 32), NULL) / 1e6;

    int hot = 0, moved = 0;
    for (int i = 0; i < COUNT; i++) {
      // Three samples in a row, so that a short spike doesn't flash.
      over[i] = now[i] >= limit[i] ? over[i] + 1 : 0;
      int stays = was_hot > 0 && was_hot & 1 << i && now[i] >= limit[i] - slack[i];
      if (over[i] >= 3 || stays) hot |= 1 << i;
      double change = fabs(now[i] - shown[i]);
      if (change >= band[i] * (tick - spoke >= PATIENCE ? 1 : LARGE)) moved = 1;
    }
    if (moved || hot != was_hot) {
      // One moved, so the redraw is due anyway: bring all of them up to date.
      memcpy(shown, now, sizeof shown);
      was_hot = hot;
      spoke = tick;
      char line[80];
      int n = snprintf(line, sizeof line, "%ld %.0f %.0f %.0f %d\n", tick, now[CPU], now[MEM],
                       power < 0 ? -1 : now[POW], hot);
      if (write(STDOUT_FILENO, line, n) != n) return 1;
    }
    rest(2000);
  }
}
