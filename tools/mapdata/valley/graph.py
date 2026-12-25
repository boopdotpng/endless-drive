"""Small graph helper."""
import heapq
import numpy as np

def within(nb, a, b, R):
    """For each pair (a[k], b[k]): is b within R metres of a along the graph?"""
    out = np.zeros(len(a), bool); cache = {}
    for k, (i, j) in enumerate(zip(a.tolist(), b.tolist())):
        if i not in cache:
            dist = {i: 0.0}; q = [(0.0, i)]
            while q:
                e, v = heapq.heappop(q)
                if e > dist[v]: continue
                for u, l in nb[v].items():
                    f = e + l
                    if f < R and f < dist.get(u, 1e9): dist[u] = f; heapq.heappush(q, (f, u))
            cache[i] = dist
        out[k] = j in cache[i]
    return out
