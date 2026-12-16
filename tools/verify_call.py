# /// script
# requires-python = ">=3.11"
# dependencies = ["aiortc==1.17.2", "websockets==17.4"]
# ///
"""Two synthetic peers on this laptop. Never reports a real phone test."""
import argparse
import asyncio
import json
import logging
import math
import re
import secrets
import sys
from array import array
from contextlib import AsyncExitStack
from http.client import HTTPSConnection
from pathlib import Path
from urllib.parse import urlparse

from aiortc import (
    AudioStreamTrack, RTCBundlePolicy, RTCConfiguration, RTCIceServer,
    RTCIceTransportPolicy, RTCPeerConnection, RTCSessionDescription, VideoStreamTrack,
)
from websockets.asyncio.client import connect


class CheckFailed(Exception):
    """Only use constant, non-sensitive messages here."""


def require(condition, reason):
    if not condition:
        raise CheckFailed(reason)


def session():
    path = Path(__file__).resolve().parents[1] / ".run" / "KetNoi.txt"
    lines = path.read_text(encoding="utf-8-sig").splitlines()
    url = lines[0].split()[-1]
    code = lines[1].split()[-1]
    require(re.fullmatch(r"https://[a-z0-9-]+\.trycloudflare\.com", url)
            and re.fullmatch(r"[A-Za-z0-9_-]{16,128}", code), "Invalid session file")
    return urlparse(url).hostname, {"Authorization": "Bearer " + code}


def fetch_ice(host, headers):
    # Do not follow redirects or log the response body, headers, URLs or SDP.
    client = HTTPSConnection(host, timeout=12)
    try:
        client.request("GET", "/api/ice", headers=headers)
        response = client.getresponse()
        require(response.status == 200, "ICE request failed. Check session or TURN settings.")
        return json.loads(response.read(65536))["iceServers"]
    finally:
        client.close()


def ice_config(entries, mode):
    servers = []
    for entry in entries:
        urls = entry["urls"]
        for url in ([urls] if isinstance(urls, str) else urls):
            if mode == "direct" and url.startswith("stun:"):
                servers.append(RTCIceServer(url))
            elif (mode != "direct" and url.startswith(("turn:", "turns:"))
                  and entry.get("username") and entry.get("credential")):
                if mode == "tls" and not url.startswith("turns:"):
                    continue
                servers.append(RTCIceServer(url, entry["username"], entry["credential"]))
    if mode != "direct":
        require(servers, "SKIP: no matching TURN credentials. Relay NOT verified.")
        # aiortc uses the first TURN URL. Prefer TLS on port 443 for restricted networks.
        if mode == "tls":
            servers.sort(key=lambda s: ":443" not in s.urls)
    return RTCConfiguration(
        iceServers=servers, bundlePolicy=RTCBundlePolicy.MAX_BUNDLE,
        iceTransportPolicy=(RTCIceTransportPolicy.ALL if mode == "direct"
                            else RTCIceTransportPolicy.RELAY),
    )


class Tone(AudioStreamTrack):
    def __init__(self, source):
        super().__init__()
        self.frequency = (400, 800, 1200, 1600)[source]

    async def recv(self):
        f = await super().recv()
        phase = math.tau * self.frequency / f.sample_rate
        samples = array("h", (int(9000 * math.sin((f.pts + i) * phase))
                              for i in range(f.samples)))
        f.planes[0].update(samples.tobytes())
        return f


class Pattern(VideoStreamTrack):
    def __init__(self, source):
        super().__init__()
        self.base = (32, 155, 70, 110)[source]
        self.index = 0

    async def recv(self):
        f = await super().recv()
        value = self.base + (self.index // 5 % 2) * 55
        self.index += 1
        for i, plane in enumerate(f.planes):
            plane.update(bytes([128 if i else value]) * plane.buffer_size)
        return f


async def verify_audio(track, source):
    expected = (400, 800, 1200, 1600)[source]
    good = 0
    for _ in range(40):
        f = await track.recv()
        require(f.format.name in ("s16", "s16p"), "Unexpected audio format")
        stride = 1 if f.format.is_planar else len(f.layout.channels)
        samples = memoryview(f.planes[0]).cast("h")[:f.samples * stride:stride]
        crossings = sum(a <= 0 < b for a, b in zip(samples, samples[1:]))
        hz = crossings * f.sample_rate / f.samples
        if max(samples) > 500 and abs(hz - expected) <= 80:
            good += 1
    require(good >= 30, "Missing or incorrect remote tone")
    return f"{expected}Hz {good}/40"


async def verify_video(track, source):
    base = (32, 155, 70, 110)[source]
    levels = set()
    for _ in range(24):
        f = await track.recv()
        plane = f.planes[0]
        level = memoryview(plane)[(f.height // 2) * plane.line_size + f.width // 2]
        require(min(abs(level - base), abs(level - base - 55)) < 15,
                "Video from unexpected source")
        levels.add(level > base + 25)
    require(len(levels) == 2, "Remote image did not change")
    return "24 changing video frames"


async def route(pc, mode):
    stats = await pc.getStats()
    pairs = [stats[s.selectedCandidatePairId] for s in stats.values()
             if s.type == "transport" and s.selectedCandidatePairId]
    require(pc.connectionState == "connected" and pairs, "No selected ICE pair")
    paths = set()
    for pair in pairs:
        kinds = [stats[x].candidateType for x in (pair.localCandidateId, pair.remoteCandidateId)]
        require(pair.state == "succeeded" and pair.bytesSent > 0 and pair.bytesReceived > 0,
                "ICE pair has no verified bidirectional traffic")
        if mode == "direct":
            require("relay" not in kinds, "Unexpected relay")
        elif mode == "single":
            require("relay" in kinds, "No TURN relay on selected ICE path")
        else:
            require(kinds == ["relay", "relay"], "Selected ICE pair is not relay/relay")
        paths.add("/".join(kinds))
    return ", ".join(sorted(paths))


async def main(mode, lan):
    if lan:
        require(mode == "direct", "LAN check supports direct mode only")
        ws_url, headers = "ws://127.0.0.1:8080/ws/signaling", {}
        configs = [ice_config([], mode) for _ in range(2)]
    else:
        host, headers = session()
        ws_url = f"wss://{host}/ws/signaling"
        configs = [ice_config(await asyncio.to_thread(fetch_ice, host, headers),
                              "direct" if mode == "single" and i == 1 else mode)
                   for i in range(2)]
    print("ICE configuration ready. Test:", "LAN" if lan else "WSS", mode)
    token = secrets.token_hex(5)
    names = [f"Check-{token}-{i}" for i in range(2)]
    sockets, pcs = [], []
    tracks = [{}, {}]

    async def exchange(i, kind, **payload):
        dest = i if kind == "JOIN" else 1-i
        await sockets[i].send(json.dumps({
            "type": kind, "from": names[i], "to": names[dest], **payload,
        }))
        expected = "JOIN_OK" if kind == "JOIN" else kind
        while True:
            msg = json.loads(await asyncio.wait_for(sockets[dest].recv(), 10))
            require(msg["type"] != "ERROR", "Server rejected signaling")
            if msg["type"] == expected and msg.get("from") == names[i]:
                return msg

    async with AsyncExitStack() as stack:
        for i in range(2):
            ws = await stack.enter_async_context(connect(
                ws_url, additional_headers=headers, proxy=None, close_timeout=2))
            sockets.append(ws)
            await exchange(i, "JOIN")
            pc = RTCPeerConnection(configs[i])
            stack.push_async_callback(pc.close)
            pc.on("track", lambda t, index=i: tracks[index].update({t.kind: t}))
            pc.addTrack(Pattern(i))
            pc.addTrack(Tone(i))
            pcs.append(pc)
        await exchange(0, "CALL_REQUEST")
        await exchange(1, "CALL_ACCEPT")
        print("PASS signaling: both joined, request and accept received")
        for i, kind in enumerate(("OFFER", "ANSWER")):
            pc = pcs[i]
            desc = await (pc.createOffer() if not i else pc.createAnswer())
            await pc.setLocalDescription(desc)
            sdp = pc.localDescription.sdp
            if mode != "direct" and not (mode == "single" and i == 1):
                types = re.findall(r"^a=candidate:.*? typ (\w+)", sdp, re.M)
                require(types and set(types) == {"relay"}, "TURN allocation failed or non-relay ICE")
            print("Peer", i, "ICE types", sorted(set(re.findall(
                r"^a=candidate:.*? typ (\w+)", sdp, re.M))), flush=True)
            msg = await exchange(i, kind, sdp=sdp)
            await pcs[1-i].setRemoteDescription(RTCSessionDescription(msg["sdp"], kind.lower()))
        require(all(set(t) == {"audio", "video"} for t in tracks), "A media track is missing")
        print("PASS signaling: offer and answer received")
        results = await asyncio.wait_for(asyncio.gather(*(
            fn(t[kind], 1-i) for i, t in enumerate(tracks)
            for kind, fn in (("audio", verify_audio), ("video", verify_video))
        )), 30)
        for i, pc in enumerate(pcs):
            path = await route(pc, mode)
            print(f"PASS {1-i} -> {i}: {results[2*i]}, {results[2*i+1]}, ICE {path}")
        await exchange(0, "END_CALL")
        print("PASS synthetic laptop test only. Physical Wi-Fi / mobile call still unverified.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--mode", choices=["direct", "relay", "tls", "single"], default="direct")
    parser.add_argument("--lan", action="store_true")
    args = parser.parse_args()
    logging.disable(logging.CRITICAL)
    try:
        asyncio.run(asyncio.wait_for(main(args.mode, args.lan), 85))
    except CheckFailed as exc:
        print(exc)
        sys.exit(2 if str(exc).startswith("SKIP") else 1)
    except Exception as exc:
        print("Check incomplete:", type(exc).__name__)
        sys.exit(1)
