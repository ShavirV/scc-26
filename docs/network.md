# Network: full mesh without a switch

## Design
Each node has two SFP+ ports (at least) and the head has a separate uplink port. Three DAC cables connect every pair:

```
        uplink (venue, DHCP)
              |
          [headnode] ---- 10.77.1.0/30 ---- [compute1]
              \                                /
         10.77.2.0/30                    10.77.3.0/30
                \                          /
                      [compute2]
```
- **Per-cable /30** (`network_mesh_links` in `group_vars/all/main.yml`). MTU `network_mtu` (9000; set 1500 if jumbo fails).
- **Identity address** `cluster_ip` (/32, interface `scc0`, a dummy device) per node. Slurm, NFS, chrony, Prometheus and `/etc/hosts` use
  it, so nothing depends on which cable carries the traffic. Routes (NetworkManager, metric 100) send each peer's identity address over
  the direct cable. If a cable fails, metric-200 routes go via the third node (it forwards; `rp_filter` is loose). Silent link failures
  without carrier loss are not detected: this is not a routing protocol.
- **Internet:** compute nodes use the head as default gateway (direct cable; failover via the other compute node); the head masquerades
  the cluster subnet (`10.77.0.0/16`) out of its uplink. The uplink itself is configured by the OS installer (DHCP), not by Ansible.
- **MPI:** Open MPI pairs TCP interfaces by subnet, so each pair uses its own cable. `/etc/profile.d/hpc-mpi-net.sh` restricts it to the
  mesh subnets (`OMPI_MCA_btl_tcp_if_include`). Jobs submitted from a login shell inherit it. Verify with `mpi-pingpong` between each pair.
- **Addressing:** 10.77.0.0/16 is an example chosen to avoid common venue ranges. If the venue network uses 10.77.x, change
  `network_mesh_links`, `cluster_ip` (host_vars) and `cluster_subnet` consistently. Nothing else is address-specific.
- Costs/limits: one 10G cable per pair; a 3-rank job uses all three cables at once. The head's CPU is not in the compute1<->compute2 path.
  Aggregate bandwidth for collectives is limited by the cable count, and there is no RDMA. Verify with `iperf3` per pair.

## On Sunday: finding NIC names and cable mapping
1. Install Rocky 9.9 on all three nodes. Head: enable the uplink NIC with DHCP in the installer, create the sudo user (e.g. `deploy`).
   Compute nodes: no network configuration is needed at install time. They must be running with sshd enabled (default).
2. Plug in all three DAC cables and the uplink. Boot everything.
3. On the head: `python3 scripts/discover-links.py auto --user deploy`. It brings all physical NICs up, finds neighbours with IPv6
   link-local multicast, logs in to each directly connected compute node (password prompts) and prints, per node, the
   `network_mesh_ports` and `network_wan_ifname` values to paste into `host_vars/<node>.yml`. Add `--apply` to also give each compute
   node its head-cable address (so Ansible can reach it).
4. If `auto` reports an incomplete mesh: `discover-links.py ports` lists the NICs, `ports --blink IFNAME` flashes a port LED for 10 s,
   so you can identify the physical port. Typical cause: a cable in the wrong port or a missing/slow link: `ethtool IFNAME`.
5. Check the hardware: `lsblk` (disks, type), `free -m`, `dmidecode -t memory`, `ethtool -i IFNAME` (NIC driver).
Manual alternative: `ip -br link` on each node, `ethtool -p IFNAME` to find a port, and edit `network_mesh_ports` by hand.

## Troubleshooting
`ip -br addr` (link and identity addresses), `ip route` (metric 100/200 routes), `ip route get <peer cluster_ip>` (must show the direct
`dev`), `ping -M do -s 8972 <peer>` (jumbo), `nft list ruleset` on the head (NAT), `nmcli connection show`. `validate.yml --tags infra`
checks routing and MTU.
