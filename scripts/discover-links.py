#!/usr/bin/env python3
"""Find which NIC is cabled to which node (full-mesh cluster, no switch) and what the uplink port is.

Run on the HEAD node with sudo, after OS install; the compute nodes need passwordless sudo for the ssh user and with all DAC cables plugged in:

    python3 scripts/discover-links.py auto  [--inventory inventories/cluster] [--user deploy] [--apply]
    python3 scripts/discover-links.py ports                    # list NICs; --blink IFNAME flashes its LED 10 s
    python3 scripts/discover-links.py probe                    # JSON about THIS node (used by `auto` over ssh)

`auto` brings every physical NIC up, finds neighbours with IPv6 link-local multicast (no IPv4 setup needed), logs in to each
neighbour over its link-local address (ssh prompts for a password), runs `probe` there, and prints the `network_mesh_ports`
for host_vars. With --apply it also gives each compute node its head-link address so Ansible can reach it.
Needs only python3 + iproute2 + ping on the nodes (`match`/`--apply` additionally read the inventory: pyyaml on the head).
"""
from __future__ import annotations

import argparse
import json
import os
import re
import shlex
import subprocess
import sys
import time
from pathlib import Path


def sh(cmd: list[str], check: bool = False) -> str:
    return subprocess.run(cmd, capture_output=True, text=True, check=check).stdout


def physical_ifaces() -> list[str]:
    base = Path("/sys/class/net")
    return sorted(p.name for p in base.iterdir() if (p / "device").exists() and p.name != "lo")


def read(path: Path) -> str:
    try:
        return path.read_text().strip()
    except OSError:
        return ""


def has_ipv4(iface: str) -> bool:
    """Ports that already carry an IPv4 address (uplink, laptop link) are not mesh candidates."""
    return bool(sh(["ip", "-4", "-br", "addr", "show", "dev", iface]).split()[2:])


def default_route_iface() -> str:
    m = re.search(r"default .* dev (\S+)", sh(["ip", "-4", "route", "show", "default"]))
    return m.group(1) if m else ""


def probe(seconds: int) -> dict:
    ifs = physical_ifaces()
    for i in ifs:
        sh(["ip", "link", "set", i, "up"])
    time.sleep(3)
    info = {}
    for i in ifs:
        d = Path("/sys/class/net") / i
        drv = (d / "device" / "driver").resolve().name if (d / "device" / "driver").exists() else ""
        info[i] = {"mac": read(d / "address").lower(), "driver": drv, "speed": read(d / "speed"),
                   "carrier": read(d / "carrier") == "1", "neighbors": {}}
    end = time.time() + seconds
    while time.time() < end:
        for i, v in info.items():
            if not v["carrier"] or i == default_route_iface() or has_ipv4(i):
                continue
            # No -c: with -c 1 ping stops at our own looped-back echo reply and never hears the neighbours.
            out = sh(["ping", "-6", "-w", "2", "-I", i, "ff02::1"])
            for ll in set(re.findall(r"from (fe80[0-9a-f:]+)", out, flags=re.I)):
                sh(["ping", "-6", "-c", "1", "-w", "1", "-I", i, ll])      # fills the neighbour cache with its MAC
            for line in sh(["ip", "-6", "neigh", "show", "dev", i]).splitlines():
                m = re.match(r"(fe80\S+) lladdr (\S+)", line)
                if m and m.group(2).lower() != v["mac"] and "FAILED" not in line:
                    v["neighbors"][m.group(2).lower()] = m.group(1)
        time.sleep(1)
    return {"hostname": sh(["hostname", "-s"]).strip(), "default_route_iface": default_route_iface(), "ifaces": info}


def show(p: dict) -> None:
    print(f"== {p['hostname']} (default route via {p['default_route_iface'] or 'none'})")
    for i, v in p["ifaces"].items():
        print(f"  {i:12} {v['mac']}  {v['driver']:10} link={'up' if v['carrier'] else 'down':4} speed={v['speed'] or '?':>6}"
              f"  neighbours={', '.join(v['neighbors']) or '-'}")


def ports_from(probes: dict[str, dict]) -> dict[str, dict[str, str]]:
    mac_owner = {v["mac"]: h for h, p in probes.items() for v in p["ifaces"].values()}
    out: dict[str, dict[str, str]] = {h: {} for h in probes}
    for h, p in probes.items():
        for i, v in p["ifaces"].items():
            for nmac in v["neighbors"]:
                peer = mac_owner.get(nmac)
                if peer and peer != h:
                    out[h][peer] = i
    return out


def ssh_probe(user: str, addr: str, iface: str, seconds: int) -> dict | None:
    target = f"{user}@{addr}%{iface}"
    cmd = ["ssh", "-o", "StrictHostKeyChecking=accept-new", "-o", "UserKnownHostsFile=/dev/null", target,
           f"sudo -n python3 - probe --seconds {seconds}"]
    print(f"-> {target} (password prompt may follow)")
    r = subprocess.run(cmd, input=Path(__file__).read_text(), capture_output=False, stdout=subprocess.PIPE, text=True)
    try:
        return json.loads(r.stdout.strip().splitlines()[-1])
    except (ValueError, IndexError):
        print(f"   no usable answer from {target}", file=sys.stderr)
        return None


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("probe")
    p.add_argument("--seconds", type=int, default=15)
    p = sub.add_parser("ports")
    p.add_argument("--blink")
    p = sub.add_parser("auto")
    p.add_argument("--inventory", default="inventories/cluster")
    p.add_argument("--user", default=os.environ.get("USER", "root"))
    p.add_argument("--seconds", type=int, default=15)
    p.add_argument("--apply", action="store_true")
    a = ap.parse_args()

    if a.cmd == "probe":
        print(json.dumps(probe(a.seconds)))
        return 0
    if a.cmd == "ports":
        if a.blink:
            sh(["ethtool", "-p", a.blink, "10"])
            return 0
        for i in physical_ifaces():
            d = Path("/sys/class/net") / i
            print(f"{i:12} {read(d / 'address')}  driver={(d / 'device' / 'driver').resolve().name}  "
                  f"link={'up' if read(d / 'carrier') == '1' else 'down'}  speed={read(d / 'speed') or '?'}")
        return 0

    # auto
    here = probe(a.seconds)
    probes = {here["hostname"]: here}
    show(here)
    for i, v in here["ifaces"].items():
        if v["carrier"] and not v["neighbors"] and i != here["default_route_iface"] and not has_ipv4(i):
            print(f"HINT: {i} has a link but no neighbour answered. On the other node: bring its ports up "
                  f"(guide step 4.6), check `ip -br addr` shows an fe80:: address on it, and that firewalld/ICMPv6 "
                  f"is not blocking.", file=sys.stderr)
        for ll in v["neighbors"].values():
            if i == here["default_route_iface"] or has_ipv4(i):
                continue
            r = ssh_probe(a.user, ll, i, a.seconds)
            if r:
                probes[r["hostname"]] = r
                show(r)
    ports = ports_from(probes)
    print("\n# ---- paste into inventories/<inv>/host_vars/<host>.yml ----")
    for h, pp in sorted(ports.items()):
        print(f"# {h}.yml\nnetwork_mesh_ports: {{{', '.join(f'{k}: {v}' for k, v in sorted(pp.items()))}}}")
        if probes[h]["default_route_iface"]:
            print(f"network_wan_ifname: {probes[h]['default_route_iface']}")
    missing = [(h, q) for h in probes for q in probes if h != q and q not in ports[h]]
    if len(probes) < 3 or missing:
        print(f"\nWARNING: incomplete mesh, missing {missing or 'a node'}: check cables/LEDs (`ports --blink IFNAME`) and re-run.",
              file=sys.stderr)
    if a.apply and missing:
        print("--apply skipped: the mesh is incomplete. Fix the cables/ports and run again.", file=sys.stderr)
    elif a.apply:
        apply_bootstrap(a, probes, ports)
    return 0


def apply_bootstrap(a: argparse.Namespace, probes: dict, ports: dict) -> None:
    import yaml
    main_vars = yaml.safe_load(Path(a.inventory, "group_vars/all/main.yml").read_text())
    links, mtu = main_vars["network_mesh_links"], main_vars.get("network_mtu", 1500)
    head = next(h for h in probes if probes[h]["default_route_iface"])
    for ln in links:
        if head not in (ln["a"], ln["b"]):
            continue
        peer = ln["b"] if ln["a"] == head else ln["a"]
        ip, gw = (ln["b_ip"], ln["a_ip"]) if ln["a"] == head else (ln["a_ip"], ln["b_ip"])
        iface = ports.get(peer, {}).get(head)
        head_port = ports.get(head, {}).get(peer)
        ll = next(iter(probes[head]["ifaces"][head_port]["neighbors"].values()), None) if head_port else None
        if not iface or not ll or not head_port:
            print(f"skip {peer}: link not identified", file=sys.stderr)
            continue
        con = f"mesh-{peer}"
        cmds = (f"nmcli connection delete {shlex.quote(con)} 2>/dev/null; nmcli connection add type ethernet ifname {iface} "
                f"con-name {con} ipv4.method manual ipv4.addresses {ip}/30 ipv4.gateway {gw} ipv4.dns 1.1.1.1 "
                f"802-3-ethernet.mtu {mtu} && nmcli connection up {con}")
        print(f"applying head-link address {ip}/30 on {peer}:{iface}")
        subprocess.run(["ssh", "-t", "-o", "StrictHostKeyChecking=accept-new", "-o", "UserKnownHostsFile=/dev/null",
                        f"{a.user}@{ll}%{head_port}", f"sudo -n sh -c {shlex.quote(cmds)}"])


if __name__ == "__main__":
    sys.exit(main())
