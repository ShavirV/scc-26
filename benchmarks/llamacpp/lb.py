#!/usr/bin/env python3
"""Minimal TCP load balancer for llama-server (Test 3).

It forwards bytes in both directions without looking at them, so every request reaches a server unchanged (the rule for
anything placed in front of llama-server). Each new client connection goes to the backend with the fewest open
connections. With the scoring script keeping 32 requests in flight, that spreads them evenly over the servers.

    lb.py --listen 0.0.0.0:8080 compute1:8081 compute2:8081 head:8081

HAProxy or nginx do the same job and are fine to use instead; this exists so that nothing has to be installed.
"""
import argparse
import asyncio
import contextlib
import sys


async def pipe(reader, writer):
    try:
        while True:
            data = await reader.read(65536)
            if not data:
                break
            writer.write(data)
            await writer.drain()
    except (ConnectionError, asyncio.CancelledError, OSError):
        pass
    finally:
        with contextlib.suppress(OSError):
            writer.close()


class Balancer:
    def __init__(self, backends):
        self.backends = backends
        self.open = dict.fromkeys(backends, 0)
        self.total = dict.fromkeys(backends, 0)

    async def handle(self, creader, cwriter):
        order = sorted(self.backends, key=lambda b: (self.open[b], self.total[b]))
        for be in order:                    # a dead backend is skipped; the scoring run fails on any failed request anyway
            host, port = be.rsplit(":", 1)
            try:
                breader, bwriter = await asyncio.open_connection(host, int(port))
            except OSError as exc:
                print(f"backend {be} unreachable: {exc}", file=sys.stderr, flush=True)
                continue
            self.open[be] += 1
            self.total[be] += 1
            try:
                await asyncio.gather(pipe(creader, bwriter), pipe(breader, cwriter))
            finally:
                self.open[be] -= 1
            return
        cwriter.close()

    async def report(self):
        while True:
            await asyncio.sleep(30)
            print("connections " + " ".join(f"{b}={self.open[b]}/{self.total[b]}" for b in self.backends), flush=True)


async def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--listen", default="0.0.0.0:8080")
    ap.add_argument("backends", nargs="+", help="host:port of each llama-server")
    a = ap.parse_args()
    host, port = a.listen.rsplit(":", 1)
    lb = Balancer(a.backends)
    server = await asyncio.start_server(lb.handle, host, int(port), backlog=256)
    print(f"listening on {a.listen}, backends: {' '.join(a.backends)}", flush=True)
    asyncio.get_running_loop().create_task(lb.report())
    async with server:
        await server.serve_forever()


if __name__ == "__main__":
    with contextlib.suppress(KeyboardInterrupt):
        asyncio.run(main())
