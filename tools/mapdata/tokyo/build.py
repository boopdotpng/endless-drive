"""Bakes Tokyo through the shared build_city.py, with the expressway, tunnels and street dressing of this folder on top.
Usage: tools/.venv/bin/python tools/mapdata/tokyo/build.py [net] [streets] [rail] [express] [geo]     (run heights.py first)
net: terrain, water, networks. streets: street levels (shared solver). express: expressway and railway profiles. geo: meshes, lanes -> data/tokyo/."""
import pickle, sys
from common import *
import build_city as bc
bc.RAW = RAW

def stage_net(): import ground; ground.stage_net(bc)
def stage_streets(): import streets; streets.solve(bc)
def stage_rail(): import express; express.solve_rail(bc)
def stage_express(): import express; express.solve(bc)
def stage_geo(): import bake; bake.run(bc)

if __name__ == "__main__":
    for s in sys.argv[1:] or ["net", "streets", "rail", "express", "geo"]: globals()["stage_" + s](); log("done", s)
