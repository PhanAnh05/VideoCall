# /// script
# requires-python = ">=3.11"
# dependencies = ["aiortc==1.17.2", "websockets==17.4"]
# ///
"""Synthetic mesh only, no camera or microphone. Optionally force one TURN path."""
import argparse
import asyncio
import json
import logging
import secrets
import sys
from contextlib import AsyncExitStack
from itertools import combinations
from aiortc import RTCPeerConnection, RTCSessionDescription
from websockets.asyncio.client import connect
from verify_call import (Tone, Pattern, require, session, fetch_ice, ice_config,
                         verify_audio, verify_video, route, CheckFailed)


async def test(size, lan, relay):
    headers = {}
    entries = []
    if lan:
        require(not relay, "Use WSS for the relay test")
        url = "ws://127.0.0.1:8080/ws/signaling"
    else:
        host, headers = session()
        url = f"wss://{host}/ws/signaling"
        if relay:
            entries = await asyncio.to_thread(fetch_ice, host, headers)
    group = secrets.token_hex(16)
    names = [f"QC-{group[:6]}-{i}" for i in range(size)]
    ws = []
    pcs, tracks = {}, {}

    async def send(i, kind, **payload):
        await ws[i].send(json.dumps({"type": kind, "groupId": group, **payload}))

    async def receive(i, kind, source=None):
        while True:
            msg = json.loads(await asyncio.wait_for(ws[i].recv(), 12))
            if msg["type"] == "ONLINE_USERS":
                continue
            require(msg["type"] == kind, "Unexpected signaling event")
            if kind != "JOIN_OK":
                require(msg.get("groupId") == group, "Unexpected group")
            if source is not None:
                require(msg.get("from") == names[source], "Wrong source")
            return msg

    async with AsyncExitStack() as stack:
        for i, name in enumerate(names):
            ws.append(await stack.enter_async_context(connect(
                url, additional_headers=headers, proxy=None, close_timeout=2)))
            await send(i, "JOIN", **{"from": name, "groupCapable": True})
            await receive(i, "JOIN_OK", i)
        await send(0, "GROUP_CREATE", users=names[1:])
        await receive(0, "GROUP_STATE")
        for i in range(1, size):
            await receive(i, "GROUP_INVITE", 0)
            await send(i, "GROUP_ACCEPT")
            for j in range(i + 1):
                state = await receive(j, "GROUP_STATE")
                require(state["users"] == names[:i+1], "Unexpected members")
        print("PASS invitations and membership", size, "LAN" if lan else "WSS", flush=True)
        for a, b in combinations(range(size), 2):
            retry = int(relay and (a, b) == (0, 1))
            if retry:
                await send(a, "GROUP_RETRY", to=names[b], attempt=1)
                await receive(b, "GROUP_RETRY", a)
            for i, j in [(a,b), (b,a)]:
                cfg = ice_config(entries, "single" if retry and i == a else "direct")
                pc = pcs[i,j] = RTCPeerConnection(cfg)
                stack.push_async_callback(pc.close)
                tracks[i,j] = {}
                pc.on("track", lambda t, edge=(i,j): tracks[edge].update({t.kind: t}))
                pc.addTrack(Pattern(i))
                pc.addTrack(Tone(i))
            for i, j, kind in [(a,b,"offer"), (b,a,"answer")]:
                pc = pcs[i,j]
                desc = await (pc.createOffer() if i == a else pc.createAnswer())
                await pc.setLocalDescription(desc)
                event = "GROUP_" + kind.upper()
                await send(i, event, to=names[j], sdp=pc.localDescription.sdp, attempt=retry)
                msg = await receive(j, event, i)
                require(msg.get("attempt") == retry, "Wrong connection generation")
                await pcs[j,i].setRemoteDescription(RTCSessionDescription(msg["sdp"], kind))
        async def check(i,j):
            t = tracks[i,j]
            audio, video = await asyncio.gather(verify_audio(t["audio"], j), verify_video(t["video"], j))
            path = await route(pcs[i,j], "single" if relay and {i,j} == {0,1} else "direct")
            print(f"PASS {j} -> {i} {audio}, {video}, {path}", flush=True)
        await asyncio.wait_for(asyncio.gather(*(check(i,j) for i,j in pcs)), 35)
        for i in range(size - 1):
            await send(i, "GROUP_LEAVE")
            for j in range(i+1, size):
                await receive(j, "GROUP_END" if i == size-2 else "GROUP_STATE")
        print("PASS all", len(pcs), "directions and exits (synthetic laptop clients only)")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--size", choices=[3,4], type=int, default=4)
    parser.add_argument("--lan", action="store_true")
    parser.add_argument("--relay", action="store_true")
    args = parser.parse_args()
    logging.disable(logging.CRITICAL)
    try:
        asyncio.run(asyncio.wait_for(test(args.size, args.lan, args.relay), 100))
    except CheckFailed as exc:
        print(exc)
        sys.exit(1)
    except Exception as exc:
        print("Check incomplete:", type(exc).__name__)
        sys.exit(1)
