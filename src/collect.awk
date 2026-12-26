# Details for the open card. Runs only while the card is open or about to be,
# and stays up in between: each line on stdin asks for one report, ended by a
# line with a dot. Keeping the previous sample here means that the shell gets
# a handful of lines instead of every process.
@load "readdir"

function first(path,   line) {
  line = ""
  if ((getline line < path) < 0) return ""
  close(path)
  return line
}

# What the batteries give, as in sampler.c, or -1 while none does.
function drain(   i, dir, micro, watts) {
  for (i = 1; i <= batteries; i++) {
    dir = battery[i]
    if (first(dir "status") != "Discharging") continue
    micro = first(dir "power_now") + 0
    if (!micro) micro = first(dir "current_now") * first(dir "voltage_now") / 1e6
    watts += (micro < 0 ? -micro : micro) / 1e6
  }
  return watts > 0 ? watts : -1
}

BEGIN {
  OFS = "\t"
  while ((getline line < "/proc/self/smaps") > 0)
    if (line ~ /^KernelPageSize:/) { split(line, part); page = part[2]; break }
  close("/proc/self/smaps")
  if (!page) page = 4

  want["NAND Flash Temperature"] = want["Composite"] = "storage"
  want["Battery Hotspot"] = "battery"
  want["WiFi/BT Module Temp"] = "wifi"
  want["Tctl"] = want["Package id 0"] = "cpu"
  for (h = 0; h < 16; h++) {
    dir = "/sys/class/hwmon/hwmon" h "/"
    if (first(dir "name") == "") continue
    for (t = 1; t <= 8; t++) {
      if ((label = first(dir "temp" t "_label")) == "") break
      kind = want[label]
      if (kind != "" && !(kind in sensor)) { sensor[kind] = dir "temp" t "_input"; order[++sensors] = kind }
    }
    for (t = 1; t <= 3 && !power; t++)
      if (first(dir "power" t "_label") == "Total System Power") power = dir "power" t "_input"
  }
  while (!power && (getline entry < "/sys/class/power_supply") > 0) {
    split(entry, part, "/")
    dir = "/sys/class/power_supply/" part[2] "/"
    if (part[2] !~ /^\./ && first(dir "type") == "Battery" && first(dir "scope") != "Device") battery[++batteries] = dir
  }
}

{
  gen++

  # The whole and each core, in percent.
  row = 0; line = "cpu"
  while ((getline stat < "/proc/stat") > 0 && stat ~ /^cpu/) {
    split(stat, part)
    total = part[2] + part[3] + part[4] + part[5] + part[6] + part[7] + part[8] + part[9]
    idle = part[5] + part[6]
    delta = total - lastTotal[row]
    line = line OFS (delta > 0 ? int(1000 * (1 - (idle - lastIdle[row]) / delta) + 0.5) / 10 : 0)
    if (!row) span = delta
    lastTotal[row] = total; lastIdle[row++] = idle
  }
  close("/proc/stat")
  if (gen > 1) print line

  while ((getline line < "/proc/meminfo") > 0) {
    split(line, part)
    size[part[1]] = part[2]
    if (part[1] == "SwapFree:") break
  }
  close("/proc/meminfo")
  print "mem", size["MemTotal:"] - size["MemAvailable:"], size["MemTotal:"], size["SwapTotal:"] - size["SwapFree:"], size["SwapTotal:"]
  print "pow", power ? first(power) / 1e6 : drain()

  delete cpu; delete rss; delete pids
  while ((getline entry < "/proc") > 0) {
    split(entry, part, "/")
    if (!(pid = part[2] + 0)) continue
    seen[pid] = gen
    # Kernel threads aren't apps; once known, they aren't read again.
    if (pid in kernel) continue
    line = first("/proc/" pid "/stat")
    if (line == "") continue
    # Most processes sleep, and then the line is the same as last time.
    if (line == was[pid]) spent = 0
    else {
      if (!match(line, /\(.*\)/)) continue
      name = substr(line, RSTART + 1, RLENGTH - 2)
      split(substr(line, RSTART + RLENGTH + 1), part, " ")
      if (part[2] == 2 || pid == 2) { kernel[pid]; continue }
      was[pid] = line
      ticks = part[12] + part[13]
      # One that wasn't there last time spent all of its time since.
      spent = pid in before && ticks >= before[pid] ? ticks - before[pid] : ticks
      before[pid] = ticks
      pages[pid] = part[22]
      gsub(/[[:cntrl:]]/, " ", name)
      # A path goes by its last part, "worker/3" by its first.
      short = name
      if (!sub(/^\/.*\//, "", short) && !sub(/^\//, "", short)) sub(/\/.*/, "", short)
      if (short != "") name = short
      called[pid] = name
    }
    name = called[pid]
    if (name == "") continue
    cpu[name] += spent
    rss[name] += pages[pid]
    if (pages[pid] > 0) pids[name] = pids[name] " " pid
  }
  close("/proc")
  for (pid in seen) if (seen[pid] != gen) {
    delete seen[pid]; delete was[pid]; delete before[pid]; delete pages[pid]; delete called[pid]; delete kernel[pid]
  }

  split(first("/proc/loadavg"), part, " ")
  print "load", part[1]

  split(first("/proc/uptime"), part, " ")
  now = part[1]
  iface = ""
  while ((getline line < "/proc/net/route") > 0) {
    split(line, part)
    if (part[2] == "00000000") { iface = part[1]; break }
  }
  close("/proc/net/route")
  # On a network with IPv6 only, the way out is listed elsewhere.
  if (iface == "") {
    while ((getline line < "/proc/net/ipv6_route") > 0) {
      split(line, part)
      if (part[1] ~ /^0+$/ && part[2] == "00" && part[10] != "lo") { iface = part[10]; break }
    }
    close("/proc/net/ipv6_route")
  }
  if (iface != "") {
    dir = "/sys/class/net/" iface "/statistics/"
    rx = first(dir "rx_bytes"); tx = first(dir "tx_bytes")
    if (iface == lastIface && now > lastNow)
      print "net", (rx - lastRx) / (now - lastNow) / 1024, (tx - lastTx) / (now - lastNow) / 1024
    lastRx = rx; lastTx = tx
  }
  lastIface = iface; lastNow = now

  for (i = 1; i <= sensors; i++) {
    value = first(sensor[order[i]])
    if (value != "") print "temp", order[i], value / 1000
  }

  # The top five by processor time, then by memory. The first sample has
  # nothing to compare with, so it goes by memory alone.
  for (n = 0; n < 5; n++) {
    best = ""
    for (name in cpu) {
      share = gen > 1 && span > 0 ? int(cpu[name] / span * 1000 + 0.5) / 10 : 0
      if (best == "" || share > top || (share == top && rss[name] > rss[best])) { best = name; top = share }
    }
    if (best == "") break
    # Only for the ones shown: memory that isn't shared with other processes.
    own = 0
    count = split(pids[best], list, " ")
    for (i = 1; i <= count; i++) {
      split(first("/proc/" list[i] "/statm"), part, " ")
      own += part[2] - part[3]
    }
    print "app", best, (gen > 1 ? top : -1), own * page
    delete cpu[best]
  }
  print "."
  fflush()
}
