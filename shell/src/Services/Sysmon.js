.pragma library

// The system monitor's own sampler (it was the dms daemon's dgop): one `sh` run reads
// /proc, /sys and `ps`/`df` for the modules asked for, and parse() turns its sections into
// the data shape DgopService.parseData already reads. Rates (CPU, per-process CPU) come
// from the difference to the previous sample kept in `state`.

// $@ is the module list. Each section starts with a line "@@name".
const SCRIPT = `
has() { case " $MODS " in *" $1 "*|*" all "*) return 0 ;; esac; return 1; }
MODS="$*"
s() { printf '@@%s\\n' "$1"; }
if has cpu; then
  s stat; grep '^cpu' /proc/stat
  s cpuinfo; grep -m1 '^model name' /proc/cpuinfo; awk -F: '/^cpu MHz/{t+=$2;n++} END{if(n) printf "mhz:%d\\n", t/n}' /proc/cpuinfo
  s temp; for h in /sys/class/hwmon/hwmon*; do [ -r "$h/temp1_input" ] && printf '%s %s\\n' "$(cat "$h/name" 2>/dev/null)" "$(cat "$h/temp1_input" 2>/dev/null)"; done
fi
if has memory || has processes; then s meminfo; cat /proc/meminfo; fi
if has network; then s netdev; tail -n +3 /proc/net/dev; fi
if has disk; then s diskstats; cat /proc/diskstats; fi
if has diskmounts; then s df; df -kP 2>/dev/null | tail -n +2; fi
if has processes; then
  s procstat; cat /proc/[0-9]*/stat 2>/dev/null
  s ps; ps -eo pid=,user:32=,rss=,args= 2>/dev/null
fi
if has system || has processes; then
  s system; cat /proc/loadavg; grep '^btime' /proc/stat; ls -d /proc/[0-9]* 2>/dev/null | wc -l
fi
if has hardware; then
  s hardware
  printf 'hostname=%s\\n' "$(cat /proc/sys/kernel/hostname)"
  printf 'kernel=%s\\n' "$(cat /proc/sys/kernel/osrelease)"
  printf 'arch=%s\\n' "$(uname -m)"
  . /etc/os-release 2>/dev/null; printf 'distro=%s\\n' "\${PRETTY_NAME:-\${NAME:-Linux}}"
  printf 'bios=%s\\n' "$(cat /sys/class/dmi/id/bios_version 2>/dev/null)"
  printf 'board=%s %s\\n' "$(cat /sys/class/dmi/id/board_vendor 2>/dev/null)" "$(cat /sys/class/dmi/id/board_name 2>/dev/null)"
fi
if has gpu; then
  s gpu
  for c in /sys/class/drm/card[0-9]*; do
    case $c in *-*) continue ;; esac
    d=$(readlink -f "$c/device"); [ -e "$d/vendor" ] || continue
    pci=$(basename "$d"); drv=$(basename "$(readlink -f "$d/driver" 2>/dev/null)")
    t=$(cat "$d"/hwmon/hwmon*/temp1_input 2>/dev/null | head -1)
    name=$(lspci -mm -s "$pci" 2>/dev/null | awk -F'"' '{print $6}')
    printf '%s|%s|%s|%s\\n' "$pci" "$drv" "\${t:-0}" "$name"
  done
fi
`;

function command(modules) {
    return ["sh", "-c", SCRIPT, "sysmon"].concat(modules);
}

function sections(text) {
    const out = {};
    let cur = null;
    for (const line of String(text || "").split("\n")) {
        if (line.startsWith("@@")) {
            cur = line.substring(2).trim();
            out[cur] = [];
        } else if (cur !== null && line.length > 0) {
            out[cur].push(line);
        }
    }
    return out;
}

const CPU_SENSORS = ["coretemp", "k10temp", "zenpower", "cpu_thermal", "acpitz"];

function cpuTimes(line) {
    const f = line.trim().split(/\s+/).slice(1).map(Number);
    const idle = (f[3] || 0) + (f[4] || 0);
    const total = f.slice(0, 8).reduce((a, b) => a + (b || 0), 0);
    return { idle: idle, total: total };
}

function pct(prev, cur) {
    if (!prev)
        return 0;
    const dt = cur.total - prev.total;
    return dt > 0 ? Math.max(0, Math.min(100, (1 - (cur.idle - prev.idle) / dt) * 100)) : 0;
}

function parseCpu(sec, state) {
    const lines = sec.stat || [];
    if (lines.length === 0)
        return null;
    const total = cpuTimes(lines[0]);
    const cores = lines.slice(1).map(cpuTimes);
    const prev = state.cpu;
    state.cpu = { total: total, cores: cores };
    let model = "", mhz = 0;
    for (const l of sec.cpuinfo || []) {
        if (l.startsWith("model name"))
            model = l.split(":").slice(1).join(":").trim();
        else if (l.startsWith("mhz:"))
            mhz = Number(l.substring(4)) || 0;
    }
    let temp = 0;
    const temps = {};
    for (const l of sec.temp || []) {
        const i = l.lastIndexOf(" ");
        const v = Number(l.substring(i + 1));
        const name = l.substring(0, i);
        if (v > 0 && temps[name] === undefined)
            temps[name] = v / 1000;
    }
    for (const n of CPU_SENSORS) {
        if (temps[n] !== undefined) {
            temp = temps[n];
            break;
        }
    }
    return {
        usage: pct(prev?.total, total),
        coreUsage: cores.map((c, i) => pct(prev?.cores?.[i], c)),
        count: Math.max(1, cores.length),
        model: model,
        frequency: mhz,
        temperature: temp,
        cursor: "local"
    };
}

function parseMeminfo(lines) {
    if (!lines || lines.length === 0)
        return null;
    const m = {};
    for (const l of lines) {
        const r = /^(\w+(?:\(\w+\))?):\s+(\d+)/.exec(l);
        if (r)
            m[r[1]] = Number(r[2]);
    }
    const total = m.MemTotal || 0;
    const available = m.MemAvailable ?? m.MemFree ?? 0;
    return {
        total: total,
        free: m.MemFree || 0,
        available: available,
        used: total - available,
        usedPercent: total > 0 ? (total - available) / total * 100 : 0,
        swaptotal: m.SwapTotal || 0,
        swapfree: m.SwapFree || 0
    };
}

function parseNetdev(lines) {
    if (!lines)
        return null;
    const out = [];
    for (const l of lines) {
        const i = l.indexOf(":");
        if (i < 0)
            continue;
        const name = l.substring(0, i).trim();
        if (name === "lo")
            continue;
        const f = l.substring(i + 1).trim().split(/\s+/).map(Number);
        out.push({ name: name, rx: f[0] || 0, tx: f[8] || 0 });
    }
    return out;
}

function parseDiskstats(lines) {
    if (!lines)
        return null;
    return lines.map(l => l.trim().split(/\s+/)).filter(f => f.length >= 10).map(f => ({
                name: f[2],
                read: Number(f[5]) || 0,
                write: Number(f[9]) || 0
            }));
}

// Real filesystems only (a device path), each mount point once.
function parseDf(lines) {
    if (!lines)
        return null;
    const seen = {};
    const out = [];
    for (const l of lines) {
        const f = l.trim().split(/\s+/);
        if (f.length < 6 || !f[0].startsWith("/dev/"))
            continue;
        const mount = f.slice(5).join(" ");
        if (seen[mount])
            continue;
        seen[mount] = true;
        const total = Number(f[1]) * 1024, used = Number(f[2]) * 1024, avail = Number(f[3]) * 1024;
        out.push({
            device: f[0],
            mount: mount,
            mountpoint: mount,
            total: total,
            used: used,
            avail: avail,
            size: total,
            percent: f[4]
        });
    }
    return out;
}

// /proc/PID/stat: "pid (comm) state ppid ... utime(14) stime(15) ... nice(19) threads(20) ... starttime(22)"
function parseProcStat(line) {
    const open = line.indexOf("("), close = line.lastIndexOf(")");
    if (open < 0 || close < open)
        return null;
    const rest = line.substring(close + 2).split(" ");
    return {
        pid: Number(line.substring(0, open).trim()),
        comm: line.substring(open + 1, close),
        state: rest[0],
        ppid: Number(rest[1]) || 0,
        ticks: (Number(rest[11]) || 0) + (Number(rest[12]) || 0),
        nice: Number(rest[16]) || 0,
        threads: Number(rest[17]) || 0
    };
}

function parseProcesses(sec, state, totalMemKB, now) {
    if (!sec.procstat)
        return null;
    const ps = {};
    for (const l of sec.ps || []) {
        const r = /^\s*(\d+)\s+(\S+)\s+(\d+)\s?(.*)$/.exec(l);
        if (r)
            ps[r[1]] = { user: r[2], rss: Number(r[3]) || 0, args: r[4] || "" };
    }
    const prev = state.proc || {};
    const elapsed = state.procTime ? (now - state.procTime) / 1000 : 0;
    const ticks = {};
    const children = {};
    const out = [];
    for (const l of sec.procstat) {
        const p = parseProcStat(l);
        if (!p || !p.pid)
            continue;
        ticks[p.pid] = p.ticks;
        children[p.ppid] = (children[p.ppid] || 0) + 1;
        const info = ps[p.pid] || { user: "", rss: 0, args: "" };
        const d = prev[p.pid] !== undefined ? p.ticks - prev[p.pid] : 0;
        out.push({
            pid: p.pid,
            ppid: p.ppid,
            cpu: elapsed > 0 ? Math.max(0, d / 100 / elapsed * 100) : 0,
            memoryKB: info.rss,
            rssKB: info.rss,
            memoryPercent: totalMemKB > 0 ? info.rss / totalMemKB * 100 : 0,
            command: p.comm,
            fullCommand: info.args,
            executablePath: "",
            username: info.user,
            pticks: p.ticks,
            status: p.state,
            threads: p.threads,
            nice: p.nice
        });
    }
    for (const p of out)
        p.childCount = children[p.pid] || 0;
    state.proc = ticks;
    state.procTime = now;
    // Not the sampler itself (this script and what it runs).
    const own = new Set(out.filter(p => p.fullCommand.includes('MODS="$*"')).map(p => p.pid));
    return own.size ? out.filter(p => !own.has(p.pid) && !own.has(p.ppid)) : out;
}

function parseSystem(lines) {
    if (!lines || lines.length === 0)
        return null;
    const la = (lines[0] || "").split(/\s+/);
    let boot = "";
    let count = 0;
    for (const l of lines.slice(1)) {
        if (l.startsWith("btime")) {
            const d = new Date(Number(l.split(/\s+/)[1]) * 1000);
            const p = n => String(n).padStart(2, "0");
            boot = d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate()) + " " + p(d.getHours()) + ":" + p(d.getMinutes()) + ":" + p(d.getSeconds());
        } else if (/^\d+$/.test(l.trim())) {
            count = Number(l.trim());
        }
    }
    return {
        loadavg: la.slice(0, 3).join(" "),
        processes: count,
        threads: Number((la[3] || "").split("/")[1]) || 0,
        boottime: boot
    };
}

function parseHardware(lines) {
    if (!lines)
        return null;
    const h = {};
    for (const l of lines) {
        const i = l.indexOf("=");
        if (i > 0)
            h[l.substring(0, i)] = l.substring(i + 1).trim();
    }
    return {
        hostname: h.hostname || "",
        kernel: h.kernel || "",
        distro: h.distro || "",
        arch: h.arch || "",
        initSystem: "systemd",
        bios: { version: h.bios || "", motherboard: h.board || "" }
    };
}

function parseGpus(lines) {
    if (!lines)
        return null;
    return lines.map(l => l.split("|")).filter(f => f.length >= 4).map(f => ({
                pciId: f[0],
                driver: f[1],
                temperature: (Number(f[2]) || 0) / 1000,
                name: f.slice(3).join("|") || f[1] || "GPU",
                displayName: f.slice(3).join("|") || (f[1] ? f[1].toUpperCase() : "GPU")
            }));
}

// Data in dgop's meta shape for DgopService.parseData.
function parse(text, state, now) {
    const sec = sections(text);
    const data = {};
    const cpu = parseCpu(sec, state);
    if (cpu)
        data.cpu = cpu;
    const mem = parseMeminfo(sec.meminfo);
    if (mem) {
        data.memory = mem;
        state.memTotal = mem.total;
    }
    const net = parseNetdev(sec.netdev);
    if (net)
        data.network = net;
    const disk = parseDiskstats(sec.diskstats);
    if (disk)
        data.disk = disk;
    const mounts = parseDf(sec.df);
    if (mounts)
        data.diskmounts = mounts;
    const procs = parseProcesses(sec, state, state.memTotal || 0, now);
    if (procs)
        data.processes = procs;
    const sys = parseSystem(sec.system);
    if (sys)
        data.system = sys;
    const hw = parseHardware(sec.hardware);
    if (hw)
        data.hardware = hw;
    const gpus = parseGpus(sec.gpu);
    if (gpus)
        data.gpus = gpus;
    return data;
}
