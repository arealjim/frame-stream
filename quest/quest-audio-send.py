#!/usr/bin/env python3
"""Send raw sound to the OXRSys runtime, which passes it on to a Quest.

Reads 48 kHz stereo 32-bit float samples (little-endian, interleaved) on stdin and sends them to the runtime's sound
input, UDP 127.0.0.1:9949, as OXRSys AudioPacketHeader packets. It never sends off this Mac: the runtime does that, to
the connected headset only, and only with headset_audio = true. quest-sound.sh runs it on the Mac's own sound.
"""
import socket
import struct
import sys
import time

RATE, CHANNELS, FLOAT32 = 48000, 2, 1
FRAMES = 144                       # 3 ms: 32 + 1152 bytes, one unfragmented Wi-Fi datagram
HEADER = struct.Struct("<qIIIIHHI")  # AudioPacketHeader: time ns, index, frames, bytes, rate, channels, format, reserved


def main():
    dest = ("127.0.0.1", 9949)
    size = FRAMES * CHANNELS * 4
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    index = 0
    while True:
        pcm = sys.stdin.buffer.read(size)
        pcm = pcm[:len(pcm) - len(pcm) % (CHANNELS * 4)]
        if not pcm:
            return
        head = HEADER.pack(time.monotonic_ns(), index, len(pcm) // (CHANNELS * 4), len(pcm), RATE, CHANNELS, FLOAT32, 0)
        try:
            sock.sendto(head + pcm, dest)
        except OSError:
            pass                   # no runtime yet, or it is restarting: keep going, the sound is live
        index = (index + 1) & 0xFFFFFFFF


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
