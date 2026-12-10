<p align="center"><img src="assets/banner.png" alt="open-port-checker: Is my port open from the internet?" width="100%"></p>

# open-port-checker: is my port open from the internet?

A tiny bash script that checks whether **TCP ports on your own server or PC are reachable from the internet**, and tells you in plain words what to fix when they are not: firewall, a service that is not listening, or a router that does not forward the port (NAT, CGNAT).

It can also list every port your machine listens on, locally, with `ss`, so you can see what is exposed before you test it.

by VeloRDP ([velordp.cloud](https://velordp.cloud))

```bash
curl -fsSL https://velordp.cloud/port-check.sh | bash -s -- 22 443
```

<p align="center"><img src="assets/demo.png" alt="open-port-checker example" width="90%"></p>

No install, no account, no API key. Works on Linux and macOS with bash and curl (or wget).

## Why

"Connection refused", "connection timed out", a game server friends cannot join, an SSH port that works on the LAN but not from outside: the first question is always **is the port open from the internet at all?** You cannot answer that from the machine itself. Something outside has to try to connect back. This script asks a free checker on the internet to do exactly that, for your own address only, and explains the answer.

## Quick start

Check one or more ports (up to 5 per run):

```bash
curl -fsSL https://velordp.cloud/port-check.sh | bash -s -- 22
curl -fsSL https://velordp.cloud/port-check.sh | bash -s -- 22 80 443
```

Or just use curl, no script at all:

```bash
curl -4 "https://velordp.cloud/tools/port-checker?port=22"
curl -4 "https://velordp.cloud/tools/port-checker?ports=22,80,443&format=json"
```

List what this machine listens on (nothing is sent anywhere):

```bash
curl -fsSL https://velordp.cloud/port-check.sh | bash -s -- --self-test
```

Test every port this machine listens on publicly:

```bash
curl -fsSL https://velordp.cloud/port-check.sh | bash -s -- --listening
```

Prefer to read it first (good practice for any script from the internet):

```bash
curl -fsSLO https://velordp.cloud/port-check.sh
less port-check.sh
bash port-check.sh 22 443
```

There is also a web version: [velordp.cloud/tools/port-checker](https://velordp.cloud/tools/port-checker).

## Example output

```text
$ bash port-check.sh 22 80 443
VeloRDP open port checker - https://velordp.cloud/tools/port-checker
Your IP: 203.0.113.7 (we only test the address you connect from)

PORT      STATE       SERVICE  WHAT IT MEANS
22/tcp    open        SSH      reachable from the internet (24 ms)
80/tcp    closed      HTTP     your address answered, but nothing is listening
443/tcp   filtered    HTTPS    no answer in 3 s: a firewall or your router drops it

What to check:
  closed: Start the service, and make sure it listens on all addresses
  (0.0.0.0 or ::), not only on 127.0.0.1. A firewall rule that rejects the
  port also looks like this.
  filtered: Allow the port in your firewall (for example: sudo ufw allow
  443/tcp). At home, forward the port on your router to the right device. If
  your provider uses CGNAT, incoming connections cannot reach you at all.
```

```text
$ bash port-check.sh --self-test
Listening TCP ports on this machine (from ss; nothing was sent anywhere)

PORT    ADDRESS                      REACHABLE FROM      PROCESS
22      0.0.0.0                      all addresses       sshd
53      127.0.0.53                   this machine only   systemd-resolve
5432    127.0.0.1                    this machine only   postgres
8080    0.0.0.0                      all addresses       node

Ports on "all addresses" or a public address can be reached from the internet,
unless a firewall blocks them. Test them from outside:  port-check.sh --listening
```

## Open, closed, filtered: what they mean

| State | What happened | What to check |
| --- | --- | --- |
| **open** | The connection succeeded. A program listens and the internet can reach it. | Nothing, unless you did not expect it to be public. |
| **closed** | Your address answered with a reset: nothing accepted the connection. | Is the service running? Does it listen on `0.0.0.0` / `::`, not `127.0.0.1`? A firewall `REJECT` rule also looks like this. |
| **filtered** | No answer within 3 seconds. | Firewall (`ufw`, `firewalld`, `iptables`, a cloud security group), router port forwarding, or CGNAT. |
| **unreachable** | The network said your address cannot be reached. | Is the machine online? Does your provider route incoming traffic to it? |

Opening a port on Linux:

```bash
# Ubuntu / Debian (ufw)
sudo ufw allow 443/tcp
# AlmaLinux / Rocky / Fedora (firewalld)
sudo firewall-cmd --permanent --add-port=443/tcp && sudo firewall-cmd --reload
# What listens, and on which address
sudo ss -tlnp
```

## Options

```text
port-check.sh [options] PORT [PORT...]     test up to 5 TCP ports (22 80 443, or 22,80,443)
port-check.sh --listening                  test the ports this machine listens on publicly
port-check.sh --self-test                  list listening TCP ports on this machine (no network)

  -p, --ports LIST   ports to test, comma separated
  -l, --listening    test the ports this machine listens on (all or public addresses, up to 5)
  -s, --self-test    list listening TCP ports with ss (or netstat / lsof); sends nothing anywhere
  -6, --ipv6         test this machine's IPv6 address instead of IPv4
  -j, --json         print the checker's JSON answer
  -q, --quiet        print nothing; use the exit code
  -h, --help         show this help
  -V, --version      show the version
```

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | every tested port is open |
| 1 | at least one port is closed, filtered or unreachable |
| 2 | usage error (not a port, more than 5 ports) |
| 3 | the checker could not be reached, or could not test this machine |

So it works in scripts and monitoring:

```bash
bash port-check.sh -q 443 || echo "443 is not reachable from the internet"
```

## How it works, and what it will not do

- The script calls `GET https://velordp.cloud/api/tools/port-check?ports=22,443&format=text`.
- The checker opens one TCP connection to each port **of the address the request came from**, waits at most 3 seconds, and closes it without sending anything.
- It **never tests any other address**. There is no parameter for a target, so it cannot be used to scan someone else's machine. Private addresses, Cloudflare addresses and the checker's own shared address are refused.
- Up to 5 ports per check and a few checks per minute per address.
- Nothing about the result is stored.
- TCP only. A UDP service usually stays silent when it gets a packet it does not expect, so from outside an open UDP port looks the same as a filtered one.
- IPv4 by default (`curl -4`). `--ipv6` asks for an IPv6 test; the hosted checker answers clearly when it cannot test IPv6.

### Use your own checker

Set `PORT_CHECK_API` to another server that answers the same way:

```bash
PORT_CHECK_API=https://checker.example.com/api/port-check bash port-check.sh 22
```

The contract: `GET ?ports=22,443&format=text` returns lines that start with `<port>/tcp` followed by the state (`open`, `closed`, `filtered`, `unreachable` or `error`); `format=json` returns `{"ok":true,"ip":"...","results":[{"port":22,"state":"open",...}]}`.

## Requirements

- bash 3.2 or newer (Linux, macOS, WSL)
- curl or wget for the remote check
- `ss` (iproute2), `netstat` or `lsof` for `--self-test` and `--listening`

## FAQ

**Can I check a port on another IP?**
No. That would make it a port scanner for other people's machines. It checks the machine it runs on.

**The port is open on my firewall but shows closed.**
The service is probably listening on `127.0.0.1` only, or not running. Run `--self-test` and look at the ADDRESS column.

**Everything shows filtered at home.**
Your router needs a port-forwarding rule to the right device. If your provider uses CGNAT (common on mobile and fibre lines), incoming connections cannot reach you at all; you need a public IPv4 from your provider, a tunnel, or a server.

## Contributing

Bug reports and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT. See [LICENSE](LICENSE).
