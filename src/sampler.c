// Watches the load for the bar. Every two seconds it reads three small kernel
// files, kept open, and prints a line only when the bar should change, so the
// shell sleeps through all the other times.
//
//   tick cpu% memory% watts hot      (watts is -1 when nothing measures them)
//
// `hot` adds up 1 for CPU, 2 for memory and 4 for power. Where each of them
// starts comes as arguments: CPU %, memory %, watts. sampler.sh builds this
// at each start.
#include <dirent.h>
#include <fcntl.h>
#include <math.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <time.h>
#include <unistd.h>

// The tests look elsewhere.
#ifndef SYS
#define SYS "/sys/class/"
#endif

enum { CPU, MEM, POW, COUNT };

// A smaller change than this isn't worth a redraw: percent, percent, watts.
static const double band[COUNT] = { 4, 2, 2 };
// One this many times larger shows at once; the ones in between wait until the
// last redraw is a few samples old.
enum { LARGE = 3, PATIENCE = 4 };
// Batteries measure slowly, and asking one can take the kernel a while, so they
// are only asked at every so many samples.
enum { SELDOM = 3 };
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

static int look(const char *dir, const char *name) {
  char path[600];
  snprintf(path, sizeof path, "%s/%s", dir, name);
  return open(path, O_RDONLY | O_CLOEXEC);
}

static int says(const char *dir, const char *name, const char *text) {
  int fd = look(dir, name);
  int same = !strcmp(fetch(fd, 64), text);
  if (fd >= 0) close(fd);
  return same;
}

// Apple silicon Macs measure all they draw. Sensors are numbered anew at each
// boot, so this one is found by its name.
static int find_power(void) {
  char dir[80], name[20];
  for (int h = 0; h < 24; h++)
    for (int p = 1; p <= 4; p++) {
      snprintf(dir, sizeof dir, SYS "hwmon/hwmon%d", h);
      snprintf(name, sizeof name, "power%d_label", p);
      if (!says(dir, name, "Total System Power\n")) continue;
      snprintf(name, sizeof name, "power%d_input", p);
      return look(dir, name);
    }
  return -1;
}

// Other laptops tell only what their batteries give, some as watts and some as
// amperes and volts.
enum { BATTERIES = 4 };
static struct { int status, power, current, voltage; } battery[BATTERIES];
static int batteries;

static void find_batteries(void) {
  DIR *all = opendir(SYS "power_supply");
  if (!all) return;
  for (struct dirent *entry; batteries < BATTERIES && (entry = readdir(all));) {
    char dir[512];
    snprintf(dir, sizeof dir, SYS "power_supply/%s", entry->d_name);
    // A mouse or a headset has one too, and that isn't ours.
    if (entry->d_name[0] == '.' || !says(dir, "type", "Battery\n") || says(dir, "scope", "Device\n")) continue;
    battery[batteries].status = look(dir, "status");
    battery[batteries].power = look(dir, "power_now");
    battery[batteries].current = look(dir, "current_now");
    battery[batteries++].voltage = look(dir, "voltage_now");
  }
  closedir(all);
}

// What the batteries give, or -1 while none does: plugged in, they can't tell
// what the machine draws. Some drivers count what flows out as negative.
static double drain(void) {
  double watts = 0;
  for (int i = 0; i < batteries; i++) {
    if (strcmp(fetch(battery[i].status, 32), "Discharging\n")) continue;
    double micro = fabs(strtod(fetch(battery[i].power, 32), NULL));
    if (micro == 0) {
      micro = fabs(strtod(fetch(battery[i].current, 32), NULL));
      micro *= strtod(fetch(battery[i].voltage, 32), NULL) / 1e6;
    }
    watts += micro / 1e6;
  }
  return watts > 0 ? watts : -1;
}

static void rest(long ms) {
  struct timespec t = { ms / 1000, ms % 1000 * 1000000 };
  nanosleep(&t, NULL);
}

int main(int count, char **args) {
  // After an update the shell runs the old widget until it is restarted, and
  // that one may not pass what this one expects. So it has to do without too.
  double limit[COUNT] = { 85, 88, 24 };
  for (int i = 0; i < COUNT && i + 1 < count; i++) limit[i] = strtod(args[1 + i], NULL);

  // It is started by a number, see sampler.sh, which would be its name too.
  prctl(PR_SET_NAME, "sampler");
  // Go when the shell goes, and let the kernel wake this together with others.
  prctl(PR_SET_PDEATHSIG, SIGTERM);
  prctl(PR_SET_TIMERSLACK, 50000000);

  int stat = open("/proc/stat", O_RDONLY | O_CLOEXEC);
  int memory = open("/proc/meminfo", O_RDONLY | O_CLOEXEC);
  int power = find_power();
  double drained = -1;
  if (power < 0) find_batteries();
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
    if (power < 0 && tick % SELDOM == 1) drained = drain();
    now[POW] = power < 0 ? drained : strtod(fetch(power, 32), NULL) / 1e6;

    // Being unplugged or plugged in shows at once.
    int hot = 0, moved = (now[POW] < 0) != (shown[POW] < 0);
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
                       now[POW], hot);
      if (write(STDOUT_FILENO, line, n) != n) return 1;
    }
    rest(2000);
  }
}
