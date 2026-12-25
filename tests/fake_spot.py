"""A stand-in for spot's socket: 120 bpm levels and a made-up song. Usage: fake_spot.py SOCK SECONDS"""
import math, os, socket, sys, threading, time
path, secs = sys.argv[1], float(sys.argv[2])
if os.path.exists(path): os.unlink(path)
srv = socket.socket(socket.AF_UNIX); srv.bind(path); srv.listen(8)
def serve(c):
    try:
        line = c.makefile().readline().strip().split("\t")
        if line == ["launcher", "levels"]:
            c.sendall(b"0\n"); n = 0
            while True:
                t = n * 0.05; kick = math.exp(-(n % 10) * 0.35); n += 1
                b = [int(99 * min(1, (kick if i < 4 else 0.35 + 0.3 * math.sin(t * 2 + i)))) for i in range(16)]
                c.sendall(("\t".join(map(str, b + [int(99 * kick)])) + "\n").encode()); time.sleep(0.05)
        elif line == ["launcher", "status"]:
            c.sendall("0\n1\tTest Song\tNobody\tspotify:track:test\t\t1000\t200000\t\toff\t\n".encode())
        else:
            print("COMMAND", line, flush=True); c.sendall(b"0\nok\n")
    except OSError: pass
    finally: c.close()
threading.Timer(secs, lambda: os._exit(0)).start()
while True: threading.Thread(target=serve, args=(srv.accept()[0],), daemon=True).start()
